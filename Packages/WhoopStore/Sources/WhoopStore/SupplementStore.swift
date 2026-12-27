import Foundation
import GRDB

// SupplementStore.swift — the wearer's supplements and what they took of them (2026-12-27). Kept apart from
// `foodLogEntry`, since a capsule is no meal: it has no energy, starts no logged day and earns no nutrition score.
// Only the nutrient report adds the two up, and says which part came from where (`FoodSupplements` in StrandCore).

/// One product as its label states it: the nutrients of one dose.
public struct Supplement: Equatable, Sendable, Codable, Identifiable {
    public var id: String
    public var name: String
    /// What one dose is ("2 capsules"), as the wearer words it.
    public var doseLabel: String?
    public var perDose: FoodNutrientValues
    public var createdAt: Int
    public var updatedAt: Int

    public init(id: String, name: String, doseLabel: String? = nil, perDose: FoodNutrientValues, createdAt: Int, updatedAt: Int) {
        self.id = id; self.name = name; self.doseLabel = doseLabel; self.perDose = perDose
        self.createdAt = createdAt; self.updatedAt = updatedAt
    }
}

/// One time a supplement was taken, with its own copy of the name and the nutrients, so a changed or deleted product
/// never rewrites the days before.
public struct SupplementIntake: Equatable, Sendable, Codable, Identifiable {
    public var id: String
    public var supplementId: String
    public var name: String
    public var day: String
    public var takenAt: Int
    public var doses: Double
    /// The nutrients of all doses together.
    public var totals: FoodNutrientValues

    public init(id: String, supplementId: String, name: String, day: String, takenAt: Int, doses: Double, totals: FoodNutrientValues) {
        self.id = id; self.supplementId = supplementId; self.name = name; self.day = day; self.takenAt = takenAt
        self.doses = doses; self.totals = totals
    }
}

extension WhoopStore {
    static func createSupplementTables(_ db: Database) throws {
        try db.create(table: "supplement") { t in
            t.column("id", .text).notNull().primaryKey()
            t.column("name", .text).notNull()
            t.column("doseLabel", .text)
            t.column("perDose", .text).notNull()
            t.column("createdAt", .integer).notNull()
            t.column("updatedAt", .integer).notNull()
        }
        try db.create(table: "supplementIntake") { t in
            t.column("id", .text).notNull().primaryKey()
            t.column("supplementId", .text).notNull()
            t.column("name", .text).notNull()
            t.column("day", .text).notNull()
            t.column("takenAt", .integer).notNull()
            t.column("doses", .double).notNull()
            t.column("totals", .text).notNull()
        }
        try db.create(index: "idx_supplementIntake_day", on: "supplementIntake", columns: ["day"])
    }

    private static func isValid(name: String, _ nutrients: FoodNutrientValues) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !nutrients.isEmpty
            && nutrients.values.allSatisfy { $0.isFinite && $0 > 0 && $0 < 1_000_000 }
    }

    /// Stores a product, new or changed. False, and nothing written, without a name or without one real amount.
    @discardableResult
    public func saveSupplement(_ s: Supplement) async throws -> Bool {
        guard Self.isValid(name: s.name, s.perDose) else { return false }
        try syncWrite { db in
            try db.execute(sql: """
                INSERT OR REPLACE INTO supplement (id, name, doseLabel, perDose, createdAt, updatedAt) VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [s.id, s.name, s.doseLabel, Self.encodeNutrients(s.perDose), s.createdAt, s.updatedAt])
        }
        return true
    }

    /// The products in the order they were added.
    public func supplements() async throws -> [Supplement] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM supplement ORDER BY createdAt, id").compactMap { row in
                Self.decodeNutrients(row["perDose"]).map {
                    Supplement(id: row["id"], name: row["name"], doseLabel: row["doseLabel"], perDose: $0,
                               createdAt: row["createdAt"], updatedAt: row["updatedAt"])
                }
            }
        }
    }

    /// Removes the product. What was taken of it stays.
    @discardableResult
    public func deleteSupplement(id: String) async throws -> Bool {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM supplement WHERE id = ?", arguments: [id])
            return db.changesCount > 0
        }
    }

    /// `onlyFirst` keeps it only while nothing was taken of the product that day, checked in the same step: a second
    /// quick tap on a box adds no second dose. False when nothing was written.
    @discardableResult
    public func saveSupplementIntake(_ i: SupplementIntake, onlyFirst: Bool = false) async throws -> Bool {
        guard Self.isValid(name: i.name, i.totals), i.day.count == 10, i.doses.isFinite, i.doses > 0, i.doses <= 100 else { return false }
        return try syncWrite { db in
            if onlyFirst, try Int.fetchOne(db, sql: "SELECT 1 FROM supplementIntake WHERE supplementId = ? AND day = ? LIMIT 1",
                                           arguments: [i.supplementId, i.day]) != nil { return false }
            try db.execute(sql: """
                INSERT OR REPLACE INTO supplementIntake (id, supplementId, name, day, takenAt, doses, totals) VALUES (?, ?, ?, ?, ?, ?, ?)
                """, arguments: [i.id, i.supplementId, i.name, i.day, i.takenAt, i.doses, Self.encodeNutrients(i.totals)])
            return true
        }
    }

    /// What was taken on days in [from, to], in the order it was taken.
    public func supplementIntakes(from: String, to: String) async throws -> [SupplementIntake] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM supplementIntake WHERE day >= ? AND day <= ? ORDER BY takenAt, id",
                             arguments: [from, to]).compactMap { row in
                Self.decodeNutrients(row["totals"]).map {
                    SupplementIntake(id: row["id"], supplementId: row["supplementId"], name: row["name"], day: row["day"],
                                     takenAt: row["takenAt"], doses: row["doses"], totals: $0)
                }
            }
        }
    }

    /// Takes back single intakes, by id. Answers how many were there.
    @discardableResult
    public func deleteSupplementIntakes(ids: [String]) async throws -> Int {
        guard !ids.isEmpty else { return 0 }
        return try syncWrite { db in
            try ids.reduce(0) { count, id in
                try db.execute(sql: "DELETE FROM supplementIntake WHERE id = ?", arguments: [id])
                return count + db.changesCount
            }
        }
    }

    /// Takes back everything taken of one product on one day. Answers the ids it removed, so the same can go from Health.
    @discardableResult
    public func deleteSupplementIntakes(supplementId: String, day: String) async throws -> [String] {
        try syncWrite { db in
            let ids = try String.fetchAll(db, sql: "SELECT id FROM supplementIntake WHERE supplementId = ? AND day = ? ORDER BY takenAt, id",
                                          arguments: [supplementId, day])
            try db.execute(sql: "DELETE FROM supplementIntake WHERE supplementId = ? AND day = ?", arguments: [supplementId, day])
            return ids
        }
    }
}
