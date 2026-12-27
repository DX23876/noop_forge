import Foundation
import GRDB

// MARK: - Medals and quests (migration v137)
//
// `medal` keeps only what cannot be worked out again: the day a medal was given for, what it was given for and
// whether it was shown. Its title and numbers are computed from the training data at every read (StrandCore's
// `Medals`), and a medal whose training is gone is taken out again. `quest` keeps the wearer's answer to a suggestion for
// one week with the numbers it had, so an accepted target does not move.
//
// Analysis migration required: no. Nothing reads these rows but the medal and quest rules themselves.

/// One awarded medal.
public struct MedalRow: Equatable, Codable, Sendable, Identifiable {
    /// `Medals.Medal.id`, stable across releases.
    public let id: String
    /// `Medals.Group.rawValue`.
    public var groupName: String
    /// The day it is dated to (yyyy-MM-dd), and what earned it: a workout, a goal or a week.
    public var earnedDay: String
    public var evidenceId: String
    public var awardedTs: Int
    /// Nil while it still waits to be shown as new.
    public var seenTs: Int?

    public init(id: String, groupName: String, earnedDay: String, evidenceId: String, awardedTs: Int, seenTs: Int? = nil) {
        self.id = id
        self.groupName = groupName
        self.earnedDay = earnedDay
        self.evidenceId = evidenceId
        self.awardedTs = awardedTs
        self.seenTs = seenTs
    }
}

/// The wearer's answer to one suggestion of one week.
public struct QuestRow: Equatable, Codable, Sendable {
    /// First day of the week, yyyy-MM-dd.
    public var weekStart: String
    /// `Quests.Kind.rawValue`.
    public var kind: String
    /// The sport for a distance.
    public var subject: String?
    public var usual: Double
    public var target: Double
    /// `Quests.Choice.rawValue` (accepted, dismissed).
    public var choice: String
    public var decidedTs: Int

    public init(weekStart: String, kind: String, subject: String? = nil, usual: Double, target: Double, choice: String,
                decidedTs: Int) {
        self.weekStart = weekStart
        self.kind = kind
        self.subject = subject
        self.usual = usual
        self.target = target
        self.choice = choice
        self.decidedTs = decidedTs
    }
}

enum MedalSchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE medal (
              id TEXT NOT NULL PRIMARY KEY,
              groupName TEXT NOT NULL,
              earnedDay TEXT NOT NULL,
              evidenceId TEXT NOT NULL,
              awardedTs INTEGER NOT NULL,
              seenTs INTEGER
            )
            """)
        try db.execute(sql: """
            CREATE TABLE quest (
              weekStart TEXT NOT NULL,
              kind TEXT NOT NULL,
              subject TEXT,
              usual REAL NOT NULL,
              target REAL NOT NULL,
              choice TEXT NOT NULL,
              decidedTs INTEGER NOT NULL,
              PRIMARY KEY (weekStart, kind)
            )
            """)
    }
}

extension WhoopStore {

    /// Every awarded medal, newest first.
    public func medals() async throws -> [MedalRow] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM medal ORDER BY earnedDay DESC, id").map {
                MedalRow(id: $0["id"], groupName: $0["groupName"], earnedDay: $0["earnedDay"], evidenceId: $0["evidenceId"],
                         awardedTs: $0["awardedTs"], seenTs: $0["seenTs"])
            }
        }
    }

    /// Writes what changed since the last look in one step: new or re-dated medals, and those whose training is gone.
    public func saveMedals(_ rows: [MedalRow], removing ids: [String] = []) async throws {
        guard !rows.isEmpty || !ids.isEmpty else { return }
        try syncWrite { db in
            for id in ids { try db.execute(sql: "DELETE FROM medal WHERE id = ?", arguments: [id]) }
            for m in rows {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO medal (id, groupName, earnedDay, evidenceId, awardedTs, seenTs) VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [m.id, m.groupName, m.earnedDay, m.evidenceId, m.awardedTs, m.seenTs])
            }
        }
    }

    /// Marks medals as shown; one already shown keeps its time.
    public func markMedalsSeen(_ ids: [String], at ts: Int) async throws {
        try syncWrite { db in
            for id in ids {
                try db.execute(sql: "UPDATE medal SET seenTs = ? WHERE id = ? AND seenTs IS NULL", arguments: [ts, id])
            }
        }
    }

    /// The answers of one week.
    public func quests(weekStart: String) async throws -> [QuestRow] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM quest WHERE weekStart = ? ORDER BY kind", arguments: [weekStart]).map {
                QuestRow(weekStart: $0["weekStart"], kind: $0["kind"], subject: $0["subject"], usual: $0["usual"],
                         target: $0["target"], choice: $0["choice"], decidedTs: $0["decidedTs"])
            }
        }
    }

    public func saveQuest(_ q: QuestRow) async throws {
        try syncWrite { db in
            try db.execute(sql: """
                INSERT OR REPLACE INTO quest (weekStart, kind, subject, usual, target, choice, decidedTs) VALUES (?, ?, ?, ?, ?, ?, ?)
                """, arguments: [q.weekStart, q.kind, q.subject, q.usual, q.target, q.choice, q.decidedTs])
        }
    }

    /// Takes the answer back; the suggestion stands again.
    public func deleteQuest(weekStart: String, kind: String) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM quest WHERE weekStart = ? AND kind = ?", arguments: [weekStart, kind])
        }
    }
}
