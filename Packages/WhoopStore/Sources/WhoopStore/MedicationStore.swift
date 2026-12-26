import Foundation
import GRDB

// MARK: - Medications (migration v135)
//
// Two tables: `medication` is one line of the wearer's own list with its plan, `medicationDose` the answer to one
// planned dose. A dose is known by its day and its time on the clock, not by a moment in UTC, so a trip or a clock
// change neither doubles nor loses one. What is planned when, and what is due next, is StrandCore's `MedicationPlan`.
//
// Analysis migration required: no. The rows are the wearer's own input and no analysis reads them.

/// One medication on the wearer's list.
public struct Medication: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public var name: String
    /// The wearer's own note. The app gives none of its own.
    public var note: String?
    /// Times of day as minutes after midnight, ascending.
    public var times: [Int]
    /// 1 Sunday to 7 Saturday, ascending.
    public var weekdays: [Int]
    /// First and last day (included), yyyy-MM-dd; no end while it goes on.
    public var startDay: String
    public var endDay: String?
    /// The day the current times and weekdays apply from. Days before it show only what was answered.
    public var planSince: String
    /// And the minute of that day: a time that had passed when the plan was entered was never asked for.
    public var planSinceMinute: Int
    public var remind: Bool
    public var createdTs: Int

    public init(id: String = UUID().uuidString, name: String, note: String? = nil, times: [Int], weekdays: [Int],
                startDay: String, endDay: String? = nil, planSince: String? = nil, planSinceMinute: Int = 0,
                remind: Bool = true, createdTs: Int) {
        self.id = id
        self.name = name
        self.note = note
        self.times = times
        self.weekdays = weekdays
        self.startDay = startDay
        self.endDay = endDay
        self.planSince = planSince ?? startDay
        self.planSinceMinute = planSinceMinute
        self.remind = remind
        self.createdTs = createdTs
    }
}

/// The answer to one planned dose. No row means it is open. On the day a plan was changed a row can also be a mark of
/// `MedicationPlan`, which answers nothing.
public struct MedicationDose: Equatable, Codable, Sendable {
    public var medicationId: String
    public var day: String
    /// The planned time, minutes after midnight on that day's clock.
    public var minute: Int
    /// `MedicationPlan.Answer.rawValue` (taken, skipped), or one of `MedicationPlan`'s marks.
    public var state: String
    /// When it was answered.
    public var answeredTs: Int

    public init(medicationId: String, day: String, minute: Int, state: String, answeredTs: Int) {
        self.medicationId = medicationId
        self.day = day
        self.minute = minute
        self.state = state
        self.answeredTs = answeredTs
    }
}

enum MedicationSchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE medication (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              note TEXT,
              times TEXT NOT NULL,
              weekdays TEXT NOT NULL,
              startDay TEXT NOT NULL,
              endDay TEXT,
              planSince TEXT NOT NULL,
              planSinceMinute INTEGER NOT NULL DEFAULT 0,
              remind INTEGER NOT NULL DEFAULT 1,
              createdTs INTEGER NOT NULL
            )
            """)
        try db.execute(sql: """
            CREATE TABLE medicationDose (
              medicationId TEXT NOT NULL REFERENCES medication(id) ON DELETE CASCADE,
              day TEXT NOT NULL,
              minute INTEGER NOT NULL,
              state TEXT NOT NULL,
              answeredTs INTEGER NOT NULL,
              PRIMARY KEY (medicationId, day, minute)
            )
            """)
        try db.execute(sql: "CREATE INDEX idx_medicationDose_day ON medicationDose(day)")
    }
}

extension WhoopStore {

    /// The whole list, in the order it was entered.
    public func medications() async throws -> [Medication] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM medication ORDER BY createdTs, id").map(Self.medication)
        }
    }

    public func medication(id: String) async throws -> Medication? {
        try syncRead { db in
            try Row.fetchOne(db, sql: "SELECT * FROM medication WHERE id = ?", arguments: [id]).map(Self.medication)
        }
    }

    /// Writes a medication; an existing one is updated in place and keeps its answers. `doses`: rows of the day the plan was
    /// changed on, written in the same step.
    public func saveMedication(_ m: Medication, doses: [MedicationDose] = []) async throws {
        try syncWrite { db in
            try db.execute(sql: """
                INSERT INTO medication (id, name, note, times, weekdays, startDay, endDay, planSince, planSinceMinute,
                                        remind, createdTs)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET name = excluded.name, note = excluded.note, times = excluded.times,
                  weekdays = excluded.weekdays, startDay = excluded.startDay, endDay = excluded.endDay,
                  planSince = excluded.planSince, planSinceMinute = excluded.planSinceMinute, remind = excluded.remind, createdTs = excluded.createdTs
                """, arguments: [m.id, m.name, m.note, Self.joined(m.times), Self.joined(m.weekdays), m.startDay, m.endDay,
                                 m.planSince, m.planSinceMinute, m.remind ? 1 : 0, m.createdTs])
            try Self.write(doses, db)
        }
    }

    /// Removes a medication with every answer. True when it was there.
    @discardableResult
    public func deleteMedication(id: String) async throws -> Bool {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM medicationDose WHERE medicationId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM medication WHERE id = ?", arguments: [id])
            return db.changesCount > 0
        }
    }

    /// The answers of the days `from` through `to`, by day, time and medication.
    public func medicationDoses(from: String, to: String) async throws -> [MedicationDose] {
        try syncRead { db in
            try Row.fetchAll(db, sql: """
                SELECT * FROM medicationDose WHERE day >= ? AND day <= ? ORDER BY day, minute, medicationId
                """, arguments: [from, to]).map(Self.medicationDose)
        }
    }

    /// Writes the answers to several planned doses in one step (one reminder can stand for more than one).
    public func saveMedicationDoses(_ doses: [MedicationDose]) async throws {
        try syncWrite { db in try Self.write(doses, db) }
    }

    private static func write(_ doses: [MedicationDose], _ db: Database) throws {
        for d in doses {
            try db.execute(sql: """
                INSERT OR REPLACE INTO medicationDose (medicationId, day, minute, state, answeredTs) VALUES (?, ?, ?, ?, ?)
                """, arguments: [d.medicationId, d.day, d.minute, d.state, d.answeredTs])
        }
    }

    /// Opens a dose again.
    public func deleteMedicationDose(medicationId: String, day: String, minute: Int) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM medicationDose WHERE medicationId = ? AND day = ? AND minute = ?",
                           arguments: [medicationId, day, minute])
        }
    }

    /// Lists are stored as "480,1200", so an export and a query can read them.
    private static func joined(_ list: [Int]) -> String { list.map(String.init).joined(separator: ",") }

    static func medication(_ row: Row) -> Medication {
        func list(_ column: String) -> [Int] { (row[column] as String).split(separator: ",").compactMap { Int($0) } }
        return Medication(id: row["id"], name: row["name"], note: row["note"], times: list("times"), weekdays: list("weekdays"),
                          startDay: row["startDay"], endDay: row["endDay"], planSince: row["planSince"],
                          planSinceMinute: row["planSinceMinute"], remind: (row["remind"] as Int?) == 1, createdTs: row["createdTs"])
    }

    static func medicationDose(_ row: Row) -> MedicationDose {
        MedicationDose(medicationId: row["medicationId"], day: row["day"], minute: row["minute"], state: row["state"],
                       answeredTs: row["answeredTs"])
    }
}
