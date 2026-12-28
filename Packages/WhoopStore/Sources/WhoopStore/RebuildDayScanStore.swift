import Foundation
import GRDB

/// Days a running rebuild has already derived, kept until its daily step is done.
///
/// The daily step derives every day first and stores the scores in one go at the end, because a day's Charge needs
/// the nights before it. Closing the app in between lost every derived day: a history of 1,370 days began again at
/// the first one. These rows hold each day's derived result as the pass itself holds it, so a resumed pass goes on
/// from them and everything after the day loop runs on the same values as without the interruption.
///
/// Not scores: no screen reads them, and they are deleted once the step is recorded as done.
public struct RebuildDayScanRow: Equatable, Sendable {
    public let day: String
    /// The recipe the rebuild runs for. A day derived for another recipe is never used.
    public let recipe: Int
    /// The pass's own encoding of the derived day together with what it was derived from.
    public let payload: Data

    public init(day: String, recipe: Int, payload: Data) {
        self.day = day
        self.recipe = recipe
        self.payload = payload
    }
}

extension WhoopStore {
    static func createRebuildDayScanTable(_ db: Database) throws {
        try db.create(table: "rebuildDayScan") { t in
            t.column("deviceId", .text).notNull()
            t.column("day", .text).notNull()
            t.column("recipe", .integer).notNull()
            t.column("payload", .blob).notNull()
            t.primaryKey(["deviceId", "day"])
        }
    }

    /// The days already derived for `recipe`, without their payload: a long history is read one day at a time.
    public nonisolated func rebuildDayScanDays(deviceId: String, recipe: Int) async throws -> Set<String> {
        try await asyncRead { db in
            try Set(String.fetchAll(db, sql: "SELECT day FROM rebuildDayScan WHERE deviceId = ? AND recipe = ?",
                                    arguments: [deviceId, recipe]))
        }
    }

    public nonisolated func rebuildDayScan(deviceId: String, recipe: Int, day: String) async throws -> Data? {
        try await asyncRead { db in
            try Data.fetchOne(db, sql: """
                SELECT payload FROM rebuildDayScan WHERE deviceId = ? AND day = ? AND recipe = ?
                """, arguments: [deviceId, day, recipe])
        }
    }

    public func saveRebuildDayScans(_ rows: [RebuildDayScanRow], deviceId: String) async throws {
        guard !rows.isEmpty else { return }
        try syncWrite { db in
            let stmt = try db.cachedStatement(sql: """
                INSERT INTO rebuildDayScan (deviceId, day, recipe, payload) VALUES (?, ?, ?, ?)
                ON CONFLICT(deviceId, day) DO UPDATE SET recipe = excluded.recipe, payload = excluded.payload
                """)
            for row in rows { try stmt.execute(arguments: [deviceId, row.day, row.recipe, row.payload]) }
        }
    }

    /// Every kept day of every recipe: the daily step is done, or what the days were derived from is about to change.
    public func clearRebuildDayScans() async throws {
        try syncWrite { db in try db.execute(sql: "DELETE FROM rebuildDayScan") }
    }
}
