import Foundation
import GRDB

// MARK: - Taps of the quick counter (migration v146)
//
// `quickSet` is one tap: "20 push-ups" in between. The id is the tap's own token, so a tap that arrives twice (a double
// tap, a widget that delivers again) stays one row. What the taps count for is StrandTraining's `RepCounter`; the targets
// and the calls of the record day are documents in `raceRecord`.
//
// Analysis migration required: no. The rows are the wearer's own input; the muscle pictures read them as they are drawn and no stored value
// depends on them.

public struct QuickSetRow: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    /// The day it counts for (yyyy-MM-dd), as the wearer's phone named it when they tapped.
    public var day: String
    public var ts: Int
    /// `RepMove.rawValue`.
    public var move: String
    public var reps: Int

    public init(id: String, day: String, ts: Int, move: String, reps: Int) {
        self.id = id; self.day = day; self.ts = ts; self.move = move; self.reps = reps
    }
}

enum QuickSetSchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE quickSet (
              id TEXT NOT NULL PRIMARY KEY,
              day TEXT NOT NULL,
              ts INTEGER NOT NULL,
              move TEXT NOT NULL,
              reps INTEGER NOT NULL
            )
            """)
        try db.execute(sql: "CREATE INDEX idx_quickSet_day ON quickSet(day)")
    }
}

extension WhoopStore {
    /// The taps of the days in [from, to], the oldest first; of the same second, in the order they were tapped.
    public func quickSets(from: String, to: String) async throws -> [QuickSetRow] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM quickSet WHERE day >= ? AND day <= ? ORDER BY ts, rowid", arguments: [from, to]).map(Self.quickSet)
        }
    }

    /// The newest tap of a day.
    public func lastQuickSet(day: String) async throws -> QuickSetRow? {
        try syncRead { db in
            try Row.fetchOne(db, sql: "SELECT * FROM quickSet WHERE day = ? ORDER BY ts DESC, rowid DESC LIMIT 1", arguments: [day]).map(Self.quickSet)
        }
    }

    /// Writes a tap. False when this very tap was there already.
    @discardableResult
    public func addQuickSet(_ s: QuickSetRow) async throws -> Bool {
        try syncWrite { db in
            try db.execute(sql: "INSERT OR IGNORE INTO quickSet (id, day, ts, move, reps) VALUES (?, ?, ?, ?, ?)",
                           arguments: [s.id, s.day, s.ts, s.move, s.reps])
            return db.changesCount > 0
        }
    }

    @discardableResult
    public func deleteQuickSet(id: String) async throws -> Bool {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM quickSet WHERE id = ?", arguments: [id])
            return db.changesCount > 0
        }
    }

    private static func quickSet(_ row: Row) -> QuickSetRow {
        QuickSetRow(id: row["id"], day: row["day"], ts: row["ts"], move: row["move"], reps: row["reps"])
    }
}
