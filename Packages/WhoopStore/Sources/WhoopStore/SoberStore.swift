import Foundation
import GRDB

// MARK: - Sober counter (migration v134)
//
// Three tables. `soberHabit` is one thing the wearer stops or cuts down, `soberStretch` the times they counted
// without it, `soberEntry` what they logged on the way (an urge, a use in "less instead of none", a relapse). The
// store keeps rows only: what may start, what a relapse does and what is shown are StrandCore's `SoberCounter`.
//
// Analysis migration required: no. The rows are the wearer's own input; no score, baseline or body age reads them.

/// One habit the wearer stops or cuts down.
public struct SoberHabit: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    /// `SoberKind.rawValue` (alcohol, nicotine, cannabis, caffeine, sugar, custom).
    public var kind: String
    /// The wearer's own word for a custom habit.
    public var customName: String?
    /// `SoberGoal.rawValue` (none, less).
    public var goal: String
    /// What it cost and how long it took in a usual week before, if the wearer entered it.
    public var moneyPerWeek: Double?
    /// ISO 4217 code of `moneyPerWeek`.
    public var currency: String?
    public var minutesPerWeek: Double?
    /// "Less instead of none": the usual amount in a week before, and the most the wearer wants in a week now.
    public var usualPerWeek: Double?
    public var limitPerWeek: Double?
    public var createdTs: Int
    /// When the wearer ended the counter; nil while it counts or is paused.
    public var endedTs: Int?

    public init(id: String = UUID().uuidString, kind: String, customName: String? = nil, goal: String = "none",
                moneyPerWeek: Double? = nil, currency: String? = nil, minutesPerWeek: Double? = nil,
                usualPerWeek: Double? = nil, limitPerWeek: Double? = nil, createdTs: Int, endedTs: Int? = nil) {
        self.id = id
        self.kind = kind
        self.customName = customName
        self.goal = goal
        self.moneyPerWeek = moneyPerWeek
        self.currency = currency
        self.minutesPerWeek = minutesPerWeek
        self.usualPerWeek = usualPerWeek
        self.limitPerWeek = limitPerWeek
        self.createdTs = createdTs
        self.endedTs = endedTs
    }
}

/// One time counted without the habit (or, with the goal "less", counted at all). The open one has no `endTs`.
public struct SoberStretch: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public var habitId: String
    public var startTs: Int
    public var endTs: Int?
    /// `SoberStretchEnd.rawValue` (relapse, pause, end); nil while it runs.
    public var endedBy: String?

    public init(id: String = UUID().uuidString, habitId: String, startTs: Int, endTs: Int? = nil,
                endedBy: String? = nil) {
        self.id = id
        self.habitId = habitId
        self.startTs = startTs
        self.endTs = endTs
        self.endedBy = endedBy
    }
}

/// One thing logged for a habit.
public struct SoberEntry: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public var habitId: String
    /// `SoberEntryKind.rawValue` (urge, use, relapse).
    public var kind: String
    public var ts: Int
    /// Seconds from UTC where the wearer was, so the hour stays the hour on their clock after a trip.
    public var tzOffsetSeconds: Int
    /// How strong an urge was, 1 to 5.
    public var strength: Int?
    /// How much, for a use.
    public var amount: Double?
    /// A known id (`SoberTrigger`, `SoberHelp`) or the wearer's own words.
    public var trigger: String?
    public var helped: String?
    public var note: String?

    public init(id: String = UUID().uuidString, habitId: String, kind: String, ts: Int, tzOffsetSeconds: Int,
                strength: Int? = nil, amount: Double? = nil, trigger: String? = nil, helped: String? = nil,
                note: String? = nil) {
        self.id = id
        self.habitId = habitId
        self.kind = kind
        self.ts = ts
        self.tzOffsetSeconds = tzOffsetSeconds
        self.strength = strength
        self.amount = amount
        self.trigger = trigger
        self.helped = helped
        self.note = note
    }
}

enum SoberSchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE soberHabit (
              id TEXT NOT NULL PRIMARY KEY,
              kind TEXT NOT NULL,
              customName TEXT,
              goal TEXT NOT NULL,
              moneyPerWeek REAL,
              currency TEXT,
              minutesPerWeek REAL,
              usualPerWeek REAL,
              limitPerWeek REAL,
              createdTs INTEGER NOT NULL,
              endedTs INTEGER
            )
            """)
        try db.execute(sql: """
            CREATE TABLE soberStretch (
              id TEXT NOT NULL PRIMARY KEY,
              habitId TEXT NOT NULL REFERENCES soberHabit(id) ON DELETE CASCADE,
              startTs INTEGER NOT NULL,
              endTs INTEGER,
              endedBy TEXT
            )
            """)
        try db.execute(sql: "CREATE INDEX idx_soberStretch_habit ON soberStretch(habitId, startTs)")
        try db.execute(sql: """
            CREATE TABLE soberEntry (
              id TEXT NOT NULL PRIMARY KEY,
              habitId TEXT NOT NULL REFERENCES soberHabit(id) ON DELETE CASCADE,
              kind TEXT NOT NULL,
              ts INTEGER NOT NULL,
              tzOffsetSeconds INTEGER NOT NULL,
              strength INTEGER,
              amount REAL,
              triggerName TEXT,
              helped TEXT,
              note TEXT
            )
            """)
        try db.execute(sql: "CREATE INDEX idx_soberEntry_habit ON soberEntry(habitId, ts)")
    }
}

extension WhoopStore {

    /// Every habit, oldest first, ended ones included.
    public func soberHabits() async throws -> [SoberHabit] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM soberHabit ORDER BY createdTs, id").map(Self.soberHabit)
        }
    }

    public func soberHabit(id: String) async throws -> SoberHabit? {
        try syncRead { db in
            try Row.fetchOne(db, sql: "SELECT * FROM soberHabit WHERE id = ?", arguments: [id]).map(Self.soberHabit)
        }
    }

    /// The stretches of a habit, oldest first.
    public func soberStretches(habitId: String) async throws -> [SoberStretch] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM soberStretch WHERE habitId = ? ORDER BY startTs, id",
                             arguments: [habitId]).map(Self.soberStretch)
        }
    }

    /// Everything logged for a habit, oldest first.
    public func soberEntries(habitId: String) async throws -> [SoberEntry] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM soberEntry WHERE habitId = ? ORDER BY ts, id",
                             arguments: [habitId]).map(Self.soberEntry)
        }
    }

    /// Writes one change of a habit in one step: the habit, the stretches and entries that changed, and the ones that
    /// went. A relapse closes one stretch, opens the next and logs an entry; a crash between them must not happen.
    public func saveSober(habit: SoberHabit, stretches: [SoberStretch] = [], entries: [SoberEntry] = [],
                          removingStretches: [String] = [], removingEntries: [String] = []) async throws {
        try syncWrite { db in
            // An update in place: replacing the row would delete the old one first and cascade to its history.
            try db.execute(sql: """
                INSERT INTO soberHabit (id, kind, customName, goal, moneyPerWeek, currency, minutesPerWeek,
                                        usualPerWeek, limitPerWeek, createdTs, endedTs)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET kind = excluded.kind, customName = excluded.customName,
                  goal = excluded.goal, moneyPerWeek = excluded.moneyPerWeek, currency = excluded.currency,
                  minutesPerWeek = excluded.minutesPerWeek, usualPerWeek = excluded.usualPerWeek,
                  limitPerWeek = excluded.limitPerWeek, createdTs = excluded.createdTs, endedTs = excluded.endedTs
                """, arguments: [habit.id, habit.kind, habit.customName, habit.goal, habit.moneyPerWeek,
                                 habit.currency, habit.minutesPerWeek, habit.usualPerWeek, habit.limitPerWeek,
                                 habit.createdTs, habit.endedTs])
            for id in removingStretches { try db.execute(sql: "DELETE FROM soberStretch WHERE id = ?", arguments: [id]) }
            for id in removingEntries { try db.execute(sql: "DELETE FROM soberEntry WHERE id = ?", arguments: [id]) }
            for s in stretches {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO soberStretch (id, habitId, startTs, endTs, endedBy) VALUES (?, ?, ?, ?, ?)
                    """, arguments: [s.id, s.habitId, s.startTs, s.endTs, s.endedBy])
            }
            for e in entries {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO soberEntry (id, habitId, kind, ts, tzOffsetSeconds, strength, amount,
                                                       triggerName, helped, note)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [e.id, e.habitId, e.kind, e.ts, e.tzOffsetSeconds, e.strength, e.amount,
                                     e.trigger, e.helped, e.note])
            }
        }
    }

    /// Removes a habit with everything logged for it. True when it was there.
    @discardableResult
    public func deleteSoberHabit(id: String) async throws -> Bool {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM soberEntry WHERE habitId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM soberStretch WHERE habitId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM soberHabit WHERE id = ?", arguments: [id])
            return db.changesCount > 0
        }
    }

    static func soberHabit(_ row: Row) -> SoberHabit {
        SoberHabit(id: row["id"], kind: row["kind"], customName: row["customName"], goal: row["goal"],
                   moneyPerWeek: row["moneyPerWeek"], currency: row["currency"], minutesPerWeek: row["minutesPerWeek"],
                   usualPerWeek: row["usualPerWeek"], limitPerWeek: row["limitPerWeek"], createdTs: row["createdTs"],
                   endedTs: row["endedTs"])
    }

    static func soberStretch(_ row: Row) -> SoberStretch {
        SoberStretch(id: row["id"], habitId: row["habitId"], startTs: row["startTs"], endTs: row["endTs"],
                     endedBy: row["endedBy"])
    }

    static func soberEntry(_ row: Row) -> SoberEntry {
        SoberEntry(id: row["id"], habitId: row["habitId"], kind: row["kind"], ts: row["ts"],
                   tzOffsetSeconds: row["tzOffsetSeconds"], strength: row["strength"], amount: row["amount"],
                   trigger: row["triggerName"], helped: row["helped"], note: row["note"])
    }
}
