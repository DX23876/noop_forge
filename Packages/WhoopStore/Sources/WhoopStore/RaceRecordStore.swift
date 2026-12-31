import Foundation
import GRDB

// MARK: - Races: courses, shoes, sweat tests and weather (migration v131)
//
// One JSON document per row. The types live in StrandCore (`RaceLibrary`); the store only keeps them apart by kind.
// Everything but the weather is the wearer's input and part of a backup; weather is fetched again when it is old.
//
// Analysis migration required: no.

public enum RaceRecordKind: String, CaseIterable, Sendable {
    /// A course read from a GPX file (`StoredCourse`).
    case course
    case shoe
    /// Which pair one run was in, the id being the run's start time.
    case shoeUse
    case sweatTest
    /// The last answers of the weather service for one race or for the usual training place.
    case weather
    /// The weather of past workouts, fetched after a yes of its own (`PastWeather` in StrandCore): one row, deleted by a no.
    case pastWeather
    /// A stretch the wearer named (`RouteStretch`).
    case stretch
    /// A place whose surroundings no picture or file shows (`PrivacyPlace`).
    case privacyPlace
    /// The middle of a hidden circle whose place was deleted or moved (`HiddenMiddle`), so the same door never gets a second.
    case formerPrivacyMiddle
    /// The wearer's test week for strength (`StrengthTestWeek`), one at a time.
    case strengthTest
    /// The wearer's answer whether an indoor session was hot, the id being `RouteDigests.id` of the workout; it is
    /// found by device and start, so it outlives a corrected sport.
    case heatAnswer
    /// What a workout was before the wearer shortened it (`SessionSpan` in StrandCore), the id naming the workout as it
    /// stands now. No table of its own: it is the wearer's input, belongs in a backup and is read one at a time.
    case workoutSpan
    /// "The end is right as it is", said by the wearer about one workout (`StopCheck` in StrandCore).
    case stopAnswer
    /// A time the wearer did not train and why (`PlanPauseBook` in StrandCore).
    case planPause
    /// The journal entry a medication of the list writes its ticks to, the id being the medication's (`MedicationJournal` in StrandCore).
    case medicationLink
    /// Yes or no to an offer the app makes by itself, the id naming the offer (`OfferAnswers` in StrandCore).
    case offerAnswer
    /// A place where many sessions begin or end and that the wearer called no private one (`ShareBook` in StrandCore).
    case noPrivatePlace
    /// What the Training Load scale remembers (`LoadBook` in StrandCore): one row.
    case loadBook
    /// A way the wearer set on the map or brought from a file (`PlannedRoute` in StrandCore).
    case plannedRoute
    /// Whether files of a workout leave out the private places (`RouteFiles` in StrandCore): one row, and none means they do.
    case filePrivacy
    /// One movement check, the id being its day (`MovementBook` in StrandCore).
    case movementCheck
    /// The weekdays the wearer keeps for ready programmes (`MovementBook` in StrandCore): one row.
    case movementWeek
    /// One call of the record day and what became of it (`RecordCall` in StrandTraining), the id being its day.
    case recordCall
    /// The quick counter's movement, amounts and targets (`RepCounterSettings`): one row.
    case repCounter
    /// A way the wearer marked as a favourite (`RouteShelf` in StrandCore), the id naming the way as pages do.
    case favouriteRoute
}

public struct RaceRecord: Equatable, Sendable {
    public let id: String
    public let json: String
    public let updatedAt: Int

    public init(id: String, json: String, updatedAt: Int) {
        self.id = id; self.json = json; self.updatedAt = updatedAt
    }
}

extension WhoopStore {

    public func raceRecord(_ kind: RaceRecordKind, id: String) async throws -> RaceRecord? {
        try syncRead { db in
            try Row.fetchOne(db, sql: "SELECT id, json, updatedAt FROM raceRecord WHERE kind = ? AND id = ?",
                             arguments: [kind.rawValue, id]).map(Self.raceRecord)
        }
    }

    /// Every document of a kind, the oldest first.
    public func raceRecords(_ kind: RaceRecordKind) async throws -> [RaceRecord] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT id, json, updatedAt FROM raceRecord WHERE kind = ? ORDER BY updatedAt, id",
                             arguments: [kind.rawValue]).map(Self.raceRecord)
        }
    }

    /// The ids of a kind, without reading the documents.
    public func raceRecordIds(_ kind: RaceRecordKind) async throws -> [String] {
        try syncRead { db in
            try String.fetchAll(db, sql: "SELECT id FROM raceRecord WHERE kind = ? ORDER BY id", arguments: [kind.rawValue])
        }
    }

    public func upsertRaceRecord(_ kind: RaceRecordKind, _ record: RaceRecord) async throws {
        try syncWrite { db in
            try db.execute(sql: "INSERT OR REPLACE INTO raceRecord (kind, id, json, updatedAt) VALUES (?, ?, ?, ?)",
                           arguments: [kind.rawValue, record.id, record.json, record.updatedAt])
        }
    }

    /// Changes a document as it is stored at this moment: read and written in one transaction, so nothing written in between is
    /// lost. `change` answers the new document, or nil to leave it. nil when there is no such document; none is made.
    @discardableResult
    public func updateRaceRecord(_ kind: RaceRecordKind, id: String, now: Int, _ change: @Sendable (String) throws -> String?) async throws -> RaceRecord? {
        try syncWrite { db -> RaceRecord? in
            guard let row = try Row.fetchOne(db, sql: "SELECT id, json, updatedAt FROM raceRecord WHERE kind = ? AND id = ?",
                                             arguments: [kind.rawValue, id]) else { return nil }
            let old = Self.raceRecord(row)
            guard let json = try change(old.json) else { return old }
            try db.execute(sql: "UPDATE raceRecord SET json = ?, updatedAt = ? WHERE kind = ? AND id = ?",
                           arguments: [json, now, kind.rawValue, id])
            return RaceRecord(id: id, json: json, updatedAt: now)
        }
    }

    public func deleteRaceRecord(_ kind: RaceRecordKind, id: String) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM raceRecord WHERE kind = ? AND id = ?", arguments: [kind.rawValue, id])
        }
    }

    public func deleteRaceRecords(_ kind: RaceRecordKind) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM raceRecord WHERE kind = ?", arguments: [kind.rawValue])
        }
    }

    private static func raceRecord(_ row: Row) -> RaceRecord {
        RaceRecord(id: row["id"], json: row["json"], updatedAt: row["updatedAt"])
    }
}
