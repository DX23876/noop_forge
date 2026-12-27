import Foundation
import GRDB

// FoodPlanStore.swift — food planned for a day and not eaten yet (2026-12-27). A table of its own, so nothing that
// reads the food log (the day's energy, the score, Health, the journal) can take a plan for a meal.

/// One planned food with its own copy of the values, as a logged entry has.
public struct FoodPlanItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var day: String
    /// `FoodLog.MealKind` raw value.
    public var meal: String
    public var foodId: String?
    public var name: String
    public var brand: String?
    public var grams: Double
    public var portionLabel: String?
    public var per100g: FoodNutrientValues
    public var estimatedKeys: [String]
    public var createdAt: Int

    public init(id: String, day: String, meal: String, foodId: String?, name: String, brand: String? = nil, grams: Double,
                portionLabel: String? = nil, per100g: FoodNutrientValues, estimatedKeys: [String] = [], createdAt: Int) {
        self.id = id; self.day = day; self.meal = meal; self.foodId = foodId; self.name = name; self.brand = brand
        self.grams = grams; self.portionLabel = portionLabel; self.per100g = per100g
        self.estimatedKeys = estimatedKeys; self.createdAt = createdAt
    }
}

extension WhoopStore {
    static func createFoodPlanTable(_ db: Database) throws {
        try db.create(table: "foodPlan") { t in
            t.column("id", .text).notNull().primaryKey()
            t.column("day", .text).notNull()
            t.column("meal", .text).notNull()
            t.column("foodId", .text)
            t.column("name", .text).notNull()
            t.column("brand", .text)
            t.column("grams", .double).notNull()
            t.column("portionLabel", .text)
            t.column("per100g", .text).notNull()
            t.column("estimatedKeys", .text)
            t.column("createdAt", .integer).notNull()
        }
        try db.create(index: "idx_foodPlan_day", on: "foodPlan", columns: ["day"])
    }

    /// Stores planned foods, new or changed, all or none. False when one of them is no real food.
    @discardableResult
    public func saveFoodPlan(_ items: [FoodPlanItem]) async throws -> Bool {
        guard !items.isEmpty, items.allSatisfy({ item in
            !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && item.day.count == 10
                && item.grams.isFinite && item.grams > 0 && item.grams <= 10_000
                && item.per100g.values.allSatisfy { $0.isFinite && $0 >= 0 && $0 < 1_000_000 }
        }) else { return false }
        try syncWrite { db in
            for i in items {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO foodPlan
                      (id, day, meal, foodId, name, brand, grams, portionLabel, per100g, estimatedKeys, createdAt)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [i.id, i.day, i.meal, i.foodId, i.name, i.brand, i.grams, i.portionLabel,
                                     Self.encodeNutrients(i.per100g), Self.encodeKeys(i.estimatedKeys), i.createdAt])
            }
        }
        return true
    }

    /// What is planned for days in [from, to], in the order it was planned.
    public func foodPlan(from: String, to: String) async throws -> [FoodPlanItem] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM foodPlan WHERE day >= ? AND day <= ? ORDER BY day, createdAt, rowid",
                             arguments: [from, to]).compactMap(Self.decodePlan)
        }
    }

    /// Removes planned foods and answers the ones it removed, in one step: of two taps on "Eaten" only the first gets
    /// the foods, so nothing is logged twice.
    @discardableResult
    public func takeFoodPlan(ids: [String]) async throws -> [FoodPlanItem] {
        guard !ids.isEmpty else { return [] }
        return try syncWrite { db in
            let marks = Array(repeating: "?", count: ids.count).joined(separator: ",")
            let found = try Row.fetchAll(db, sql: "SELECT * FROM foodPlan WHERE id IN (\(marks)) ORDER BY createdAt, rowid",
                                         arguments: StatementArguments(ids)).compactMap(Self.decodePlan)
            try db.execute(sql: "DELETE FROM foodPlan WHERE id IN (\(marks))", arguments: StatementArguments(ids))
            return found
        }
    }

    /// Forgets plans for days before `day`.
    public func deleteFoodPlan(before day: String) async throws {
        try syncWrite { db in try db.execute(sql: "DELETE FROM foodPlan WHERE day < ?", arguments: [day]) }
    }

    private static func decodePlan(_ row: Row) -> FoodPlanItem? {
        guard let per100g = decodeNutrients(row["per100g"]) else { return nil }
        return FoodPlanItem(id: row["id"], day: row["day"], meal: row["meal"], foodId: row["foodId"], name: row["name"],
                            brand: row["brand"], grams: row["grams"], portionLabel: row["portionLabel"], per100g: per100g,
                            estimatedKeys: decodeKeys(row["estimatedKeys"]), createdAt: row["createdAt"])
    }
}
