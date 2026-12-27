import Foundation
import GRDB

// MARK: - Meal plan (migration v136)
//
// `mealPlanItem` is one planned meal: which dish, how many portions and when. What a dish is made of stays where it is
// (the recipes of the app, the wearer's pots, kept meals and favourites), so a changed pot changes the plan with it.
// Once eaten, `entryIds` names the entries the food log got, and only those entries say that it was eaten: deleted
// there, the meal is open again. `mealPlanExclusion` holds what the wearer does not eat, `mealPlanTick` what is ticked
// on the shopping list.
//
// Analysis migration required: no. No score reads these rows; a meal counts once it is in the food log.

public struct MealPlanRow: Equatable, Sendable, Identifiable {
    public var id: String
    /// The logical day it is for, yyyy-MM-dd.
    public var day: String
    /// `FoodLog.MealKind.rawValue`.
    public var slot: String
    /// `MealPlanner.Source.rawValue`, and the recipe, pot, kept meal or food it names.
    public var source: String
    public var sourceId: String
    /// The name when it was planned, for a dish that is gone by now.
    public var name: String
    public var servings: Double
    public var plannedTs: Int
    public var entryIds: [String]
    public var createdTs: Int
    public var updatedTs: Int

    public init(id: String, day: String, slot: String, source: String, sourceId: String, name: String, servings: Double,
                plannedTs: Int, entryIds: [String] = [], createdTs: Int, updatedTs: Int) {
        self.id = id; self.day = day; self.slot = slot; self.source = source; self.sourceId = sourceId; self.name = name
        self.servings = servings; self.plannedTs = plannedTs; self.entryIds = entryIds; self.createdTs = createdTs
        self.updatedTs = updatedTs
    }
}

/// Something bought or already in the house: `grams` of it, for lists up to `throughDay`.
public struct MealPlanTick: Equatable, Sendable {
    public var foodId: String
    public var grams: Double
    public var throughDay: String
    public var tickedTs: Int
    public init(foodId: String, grams: Double, throughDay: String, tickedTs: Int) {
        self.foodId = foodId; self.grams = grams; self.throughDay = throughDay; self.tickedTs = tickedTs
    }
}

enum MealPlanSchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE mealPlanItem (
              id TEXT NOT NULL PRIMARY KEY,
              day TEXT NOT NULL,
              slot TEXT NOT NULL,
              source TEXT NOT NULL,
              sourceId TEXT NOT NULL,
              name TEXT NOT NULL,
              servings REAL NOT NULL,
              plannedTs INTEGER NOT NULL,
              entryIds TEXT NOT NULL DEFAULT '',
              createdTs INTEGER NOT NULL,
              updatedTs INTEGER NOT NULL
            )
            """)
        try db.execute(sql: "CREATE INDEX mealPlanItem_day ON mealPlanItem(day)")
        try db.execute(sql: """
            CREATE TABLE mealPlanExclusion (
              kind TEXT NOT NULL,
              value TEXT NOT NULL,
              createdTs INTEGER NOT NULL,
              PRIMARY KEY (kind, value)
            )
            """)
        try db.execute(sql: """
            CREATE TABLE mealPlanTick (
              foodId TEXT NOT NULL PRIMARY KEY,
              grams REAL NOT NULL,
              throughDay TEXT NOT NULL,
              tickedTs INTEGER NOT NULL
            )
            """)
    }
}

extension WhoopStore {
    public func mealPlan(from: String, to: String) async throws -> [MealPlanRow] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM mealPlanItem WHERE day >= ? AND day <= ? ORDER BY day, plannedTs, id",
                             arguments: [from, to]).map(Self.mealPlanRow)
        }
    }

    public func mealPlanItem(id: String) async throws -> MealPlanRow? {
        try syncRead { db in try Row.fetchOne(db, sql: "SELECT * FROM mealPlanItem WHERE id = ?", arguments: [id]).map(Self.mealPlanRow) }
    }

    private static func mealPlanRow(_ r: Row) -> MealPlanRow {
        let ids: String = r["entryIds"]
        return MealPlanRow(id: r["id"], day: r["day"], slot: r["slot"], source: r["source"], sourceId: r["sourceId"], name: r["name"],
                           servings: r["servings"], plannedTs: r["plannedTs"], entryIds: ids.split(separator: "\n").map(String.init),
                           createdTs: r["createdTs"], updatedTs: r["updatedTs"])
    }

    /// Writes and removes in one step, so a plan made again is never half the old one.
    public func saveMealPlan(_ rows: [MealPlanRow], removing ids: [String] = []) async throws {
        guard !rows.isEmpty || !ids.isEmpty else { return }
        try syncWrite { db in
            for id in ids { try db.execute(sql: "DELETE FROM mealPlanItem WHERE id = ?", arguments: [id]) }
            for r in rows {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO mealPlanItem (id, day, slot, source, sourceId, name, servings, plannedTs, entryIds, createdTs, updatedTs)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [r.id, r.day, r.slot, r.source, r.sourceId, r.name, r.servings, r.plannedTs,
                                     r.entryIds.joined(separator: "\n"), r.createdTs, r.updatedTs])
            }
        }
    }

    /// Plans of days before `day` are over: they go, and with them what was ticked for them.
    public func pruneMealPlan(before day: String) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM mealPlanItem WHERE day < ?", arguments: [day])
            try db.execute(sql: "DELETE FROM mealPlanTick WHERE throughDay < ?", arguments: [day])
        }
    }

    public func mealPlanExclusions() async throws -> [(kind: String, value: String)] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT kind, value FROM mealPlanExclusion ORDER BY kind, value").map { ($0["kind"], $0["value"]) }
        }
    }

    /// Replaces the whole list.
    public func setMealPlanExclusions(_ list: [(kind: String, value: String)], at ts: Int) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM mealPlanExclusion")
            for e in list {
                try db.execute(sql: "INSERT OR REPLACE INTO mealPlanExclusion (kind, value, createdTs) VALUES (?, ?, ?)", arguments: [e.kind, e.value, ts])
            }
        }
    }

    public func mealPlanTicks() async throws -> [MealPlanTick] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM mealPlanTick ORDER BY foodId").map {
                MealPlanTick(foodId: $0["foodId"], grams: $0["grams"], throughDay: $0["throughDay"], tickedTs: $0["tickedTs"])
            }
        }
    }

    public func setMealPlanTick(_ tick: MealPlanTick) async throws {
        try syncWrite { db in
            try db.execute(sql: "INSERT OR REPLACE INTO mealPlanTick (foodId, grams, throughDay, tickedTs) VALUES (?, ?, ?, ?)",
                           arguments: [tick.foodId, tick.grams, tick.throughDay, tick.tickedTs])
        }
    }

    public func removeMealPlanTick(foodId: String) async throws {
        try syncWrite { db in try db.execute(sql: "DELETE FROM mealPlanTick WHERE foodId = ?", arguments: [foodId]) }
    }
}
