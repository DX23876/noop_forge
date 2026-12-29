import Foundation
import GRDB

// MARK: - What the wearer planned for a day (migration v145)
//
// `dayPlan` is one plan: a title, a time on the clock, once or on weekdays. `dayPlanTick` says what became of it on one
// day. A day is known by its key and a time by its minute on the clock, so a trip or a clock change moves nothing. Which
// days a plan falls on and when it reminds is StrandCore's `DayPlan`.
//
// Analysis migration required: no. The rows are the wearer's own input and no analysis reads them.

public struct DayPlanRow: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public var title: String
    /// The day it is for, or the first one of a plan that repeats (yyyy-MM-dd).
    public var startDay: String
    /// The last day of a plan that repeats, included; nil while it goes on.
    public var endDay: String?
    /// Minutes after midnight.
    public var minute: Int
    public var durationMin: Int?
    /// 1 Sunday to 7 Saturday, ascending; empty: once.
    public var weekdays: [Int]
    /// Minutes before its time; nil: no reminder.
    public var remindBefore: Int?
    public var createdTs: Int

    public init(id: String = UUID().uuidString, title: String, startDay: String, endDay: String? = nil, minute: Int, durationMin: Int? = nil,
                weekdays: [Int] = [], remindBefore: Int? = nil, createdTs: Int) {
        self.id = id
        self.title = title
        self.startDay = startDay
        self.endDay = endDay
        self.minute = minute
        self.durationMin = durationMin
        self.weekdays = weekdays
        self.remindBefore = remindBefore
        self.createdTs = createdTs
    }
}

/// What became of a plan on one day. No row: open.
public struct DayPlanTick: Equatable, Codable, Sendable {
    public var planId: String
    public var day: String
    /// `DayPlan.State.rawValue`: done, or removed for this day only.
    public var state: String
    public var ts: Int

    public init(planId: String, day: String, state: String, ts: Int) {
        self.planId = planId
        self.day = day
        self.state = state
        self.ts = ts
    }
}

enum DayPlanSchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE dayPlan (
              id TEXT NOT NULL PRIMARY KEY,
              title TEXT NOT NULL,
              startDay TEXT NOT NULL,
              endDay TEXT,
              minute INTEGER NOT NULL,
              durationMin INTEGER,
              weekdays TEXT NOT NULL DEFAULT '',
              remindBefore INTEGER,
              createdTs INTEGER NOT NULL
            )
            """)
        try db.execute(sql: """
            CREATE TABLE dayPlanTick (
              planId TEXT NOT NULL REFERENCES dayPlan(id) ON DELETE CASCADE,
              day TEXT NOT NULL,
              state TEXT NOT NULL,
              ts INTEGER NOT NULL,
              PRIMARY KEY (planId, day)
            )
            """)
        try db.execute(sql: "CREATE INDEX idx_dayPlanTick_day ON dayPlanTick(day)")
    }
}

extension WhoopStore {
    /// Every plan that can fall on a day in [from, to], in the order it was entered.
    public func dayPlans(from: String, to: String) async throws -> [DayPlanRow] {
        try syncRead { db in
            try Row.fetchAll(db, sql: """
                SELECT * FROM dayPlan WHERE startDay <= ? AND ((weekdays = '' AND startDay >= ?) OR (weekdays <> '' AND (endDay IS NULL OR endDay >= ?)))
                ORDER BY createdTs, id
                """, arguments: [to, from, from]).map(Self.dayPlan)
        }
    }

    public func dayPlan(id: String) async throws -> DayPlanRow? {
        try syncRead { db in try Row.fetchOne(db, sql: "SELECT * FROM dayPlan WHERE id = ?", arguments: [id]).map(Self.dayPlan) }
    }

    public func dayPlanTicks(from: String, to: String) async throws -> [DayPlanTick] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM dayPlanTick WHERE day >= ? AND day <= ? ORDER BY day, planId", arguments: [from, to])
                .map { DayPlanTick(planId: $0["planId"], day: $0["day"], state: $0["state"], ts: $0["ts"]) }
        }
    }

    /// Writes plans, new or changed, in one step. `movingTicks`: the ticks of one plan from a day on go to another, for a
    /// series that is changed from that day on.
    public func saveDayPlans(_ plans: [DayPlanRow], movingTicks move: (from: String, to: String, day: String)? = nil) async throws {
        try syncWrite { db in
            for p in plans {
                try db.execute(sql: """
                    INSERT INTO dayPlan (id, title, startDay, endDay, minute, durationMin, weekdays, remindBefore, createdTs)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET title = excluded.title, startDay = excluded.startDay, endDay = excluded.endDay,
                      minute = excluded.minute, durationMin = excluded.durationMin, weekdays = excluded.weekdays,
                      remindBefore = excluded.remindBefore, createdTs = excluded.createdTs
                    """, arguments: [p.id, p.title, p.startDay, p.endDay, p.minute, p.durationMin, p.weekdays.map(String.init).joined(separator: ","),
                                     p.remindBefore, p.createdTs])
            }
            if let move {
                try db.execute(sql: "UPDATE OR REPLACE dayPlanTick SET planId = ? WHERE planId = ? AND day >= ?", arguments: [move.to, move.from, move.day])
            }
        }
    }

    /// Sets what became of a plan on one day; nil opens it again.
    public func setDayPlanTick(planId: String, day: String, state: String?, at ts: Int) async throws {
        try syncWrite { db in
            guard let state else {
                try db.execute(sql: "DELETE FROM dayPlanTick WHERE planId = ? AND day = ?", arguments: [planId, day])
                return
            }
            try db.execute(sql: "INSERT OR REPLACE INTO dayPlanTick (planId, day, state, ts) VALUES (?, ?, ?, ?)", arguments: [planId, day, state, ts])
        }
    }

    /// Removes a plan with what became of it. True when it was there.
    @discardableResult
    public func deleteDayPlan(id: String) async throws -> Bool {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM dayPlanTick WHERE planId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM dayPlan WHERE id = ?", arguments: [id])
            return db.changesCount > 0
        }
    }

    private static func dayPlan(_ row: Row) -> DayPlanRow {
        DayPlanRow(id: row["id"], title: row["title"], startDay: row["startDay"], endDay: row["endDay"], minute: row["minute"],
                   durationMin: row["durationMin"], weekdays: (row["weekdays"] as String).split(separator: ",").compactMap { Int($0) },
                   remindBefore: row["remindBefore"], createdTs: row["createdTs"])
    }
}
