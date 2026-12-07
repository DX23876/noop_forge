import Foundation
import GRDB

// JournalEventStore.swift — the journal as entries (migration v98, journal plan 2026-12-07).
//
// The store keeps rows only. What a behaviour id means (its category, unit, feeling scale) is StrandCore's
// `JournalBehaviourCatalog`; how events and the old `journal` table fold into one answer per day is
// StrandCore's reader. Nothing here interprets a behaviour.

/// One journal event: something done, taken or felt, for one behaviour on one day.
public struct JournalEvent: Equatable, Codable, Sendable, Identifiable {
    /// Where an answer came from, so a prefilled answer is never mistaken for one the wearer gave.
    public enum Origin: String, Codable, Sendable {
        /// Entered fresh.
        case new
        /// Taken over from yesterday and confirmed.
        case yesterday
        /// Prefilled from measured data and confirmed.
        case data
        /// Entered by a one-tap stack.
        case stack
        /// A prefill the wearer changed.
        case edited
    }

    /// Well-known `source` values. Any other string is allowed, for sources added later.
    public enum Source {
        public static let manual = "manual"
        public static let whoopImport = "whoop-import"
        public static let appleHealth = "apple-health"
        public static let healthConnect = "health-connect"
        public static let foodLog = "food-log"
        public static let workouts = "workouts"
        public static let breathe = "noop-breathe"
        public static let strap = "strap"
        /// The one-time adoption of the older journal stores (caffeine log, dose rows, mood).
        public static let adopted = "adopted"
    }

    public let id: String
    public var behaviourId: String
    /// The journal day the event belongs to (YYYY-MM-DD).
    public var day: String
    /// When it happened (unix seconds), nil when only the day is known.
    public var ts: Int?
    /// When it ended, for something with a duration.
    public var endTs: Int?
    public var amount: Double?
    /// `JournalUnit` raw value from StrandCore.
    public var unit: String?
    /// 1...5 for a feeling scale.
    public var scale: Int?
    /// Yes or no. A logged amount is always yes; an explicit "no" is a row with `answer == false`.
    public var answer: Bool
    public var source: String
    /// The source's own id (a HealthKit sample UUID), so a re-read updates instead of duplicating.
    public var externalId: String?
    public var prefillOrigin: Origin?
    public var note: String?
    public var createdTs: Int
    public var updatedTs: Int

    public init(id: String = UUID().uuidString, behaviourId: String, day: String, ts: Int? = nil, endTs: Int? = nil,
                amount: Double? = nil, unit: String? = nil, scale: Int? = nil, answer: Bool = true,
                source: String = Source.manual, externalId: String? = nil, prefillOrigin: Origin? = nil,
                note: String? = nil, createdTs: Int, updatedTs: Int) {
        self.id = id
        self.behaviourId = behaviourId
        self.day = day
        self.ts = ts
        self.endTs = endTs
        self.amount = amount
        self.unit = unit
        self.scale = scale
        self.answer = answer
        self.source = source
        self.externalId = externalId
        self.prefillOrigin = prefillOrigin
        self.note = note
        self.createdTs = createdTs
        self.updatedTs = updatedTs
    }
}

/// The wearer's settings for one behaviour. A catalogue behaviour without a row has the catalogue defaults
/// (not asked); an own behaviour always has a row, marked `custom`, carrying its whole definition.
public struct JournalBehaviourSetting: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public var custom: Bool
    /// The wearer's own name. Required for an own behaviour; for a catalogue one it replaces the shown name.
    public var nameOverride: String?
    /// `JournalBehaviourCategory` raw value; nil keeps the catalogue's.
    public var category: String?
    /// For an own behaviour: `JournalCaptures` raw value as JSON, its unit and amount shortcuts.
    public var capturesJSON: String?
    public var unit: String?
    public var presetsJSON: String?
    /// `JournalAskWhen` raw value; nil keeps the default.
    public var askWhen: String?
    /// Asked in the journal.
    public var active: Bool
    /// `JournalSection` raw value; nil keeps the catalogue's.
    public var section: String?
    public var sortIndex: Int?
    /// Hidden everywhere; its history stays.
    public var archived: Bool
    /// nil follows the category's default.
    public var coachPrivate: Bool?
    /// "I always record this through Apple Health": a day with no measured value counts as no.
    public var autoMissingIsNo: Bool
    public var updatedTs: Int

    public init(id: String, custom: Bool = false, nameOverride: String? = nil, category: String? = nil,
                capturesJSON: String? = nil, unit: String? = nil, presetsJSON: String? = nil, askWhen: String? = nil,
                active: Bool = true, section: String? = nil, sortIndex: Int? = nil, archived: Bool = false,
                coachPrivate: Bool? = nil, autoMissingIsNo: Bool = false, updatedTs: Int) {
        self.id = id
        self.custom = custom
        self.nameOverride = nameOverride
        self.category = category
        self.capturesJSON = capturesJSON
        self.unit = unit
        self.presetsJSON = presetsJSON
        self.askWhen = askWhen
        self.active = active
        self.section = section
        self.sortIndex = sortIndex
        self.archived = archived
        self.coachPrivate = coachPrivate
        self.autoMissingIsNo = autoMissingIsNo
        self.updatedTs = updatedTs
    }
}

/// The wearer's (or the coach's, once confirmed) decision for one question wording.
public struct JournalWordingDecision: Equatable, Codable, Sendable {
    public enum Origin: String, Codable, Sendable {
        case user
        case coach
        /// Carried over from the aliases the old journal kept in preferences.
        case adopted
    }

    /// The wording as `JournalRead.normalize` keys it.
    public let wordingNorm: String
    /// The wording as first seen.
    public var wording: String
    /// The behaviour it stands for; nil means "ignore this wording".
    public var behaviourId: String?
    /// `JournalQualifier` raw value for a yes/no question folded into a feeling scale.
    public var qualifier: String?
    public var origin: Origin
    public var decidedTs: Int

    public init(wordingNorm: String, wording: String, behaviourId: String?, qualifier: String? = nil,
                origin: Origin, decidedTs: Int) {
        self.wordingNorm = wordingNorm
        self.wording = wording
        self.behaviourId = behaviourId
        self.qualifier = qualifier
        self.origin = origin
        self.decidedTs = decidedTs
    }
}

/// A one-tap group of behaviours ("Morning": creatine 5 g, magnesium 300 mg).
public struct JournalStack: Equatable, Codable, Sendable, Identifiable {
    public struct Item: Equatable, Codable, Sendable {
        public var behaviourId: String
        public var amount: Double?
        public var unit: String?

        public init(behaviourId: String, amount: Double? = nil, unit: String? = nil) {
            self.behaviourId = behaviourId
            self.amount = amount
            self.unit = unit
        }
    }

    public let id: String
    public var name: String
    public var items: [Item]
    public var sortIndex: Int
    public var updatedTs: Int

    public init(id: String = UUID().uuidString, name: String, items: [Item], sortIndex: Int = 0, updatedTs: Int) {
        self.id = id
        self.name = name
        self.items = items
        self.sortIndex = sortIndex
        self.updatedTs = updatedTs
    }
}

extension WhoopStore {

    // MARK: - Events

    /// Events from `from` through `to` (inclusive day keys), oldest first, optionally for one behaviour.
    public func journalEvents(from: String, to: String, behaviourId: String? = nil) async throws -> [JournalEvent] {
        try syncRead { db in
            var sql = "SELECT * FROM journalEvent WHERE day >= ? AND day <= ?"
            var arguments: [DatabaseValueConvertible] = [from, to]
            if let behaviourId {
                sql += " AND behaviourId = ?"
                arguments.append(behaviourId)
            }
            sql += " ORDER BY day, COALESCE(ts, 0), createdTs, id"
            return try Row.fetchAll(db, sql: sql, arguments: StatementArguments(arguments)).map(Self.journalEvent)
        }
    }

    /// Writes events. A row with the same id is replaced; a row whose `(source, externalId)` is already stored
    /// under another id updates that row and keeps its id and creation time, so a source read twice never
    /// duplicates.
    public func upsertJournalEvents(_ events: [JournalEvent]) async throws {
        guard !events.isEmpty else { return }
        try syncWrite { db in
            for event in events { try Self.writeJournalEvent(event, in: db) }
        }
    }

    public func deleteJournalEvents(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        try syncWrite { db in
            for id in ids { try db.execute(sql: "DELETE FROM journalEvent WHERE id = ?", arguments: [id]) }
        }
    }

    /// Replaces one source's events within a day range in one transaction: the range is cleared for that
    /// source, then `events` are written. Callers pass the result of a SUCCESSFUL read only: a source that
    /// could not be read must not call this, because an empty array clears the range (the `collectCaffeine`
    /// rule: nil is a read failure, never "nothing there"). Every event must carry `source`.
    public func replaceJournalEvents(_ events: [JournalEvent], source: String, from: String, to: String) async throws {
        precondition(events.allSatisfy { $0.source == source }, "replaceJournalEvents: event from another source")
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM journalEvent WHERE source = ? AND day >= ? AND day <= ?",
                           arguments: [source, from, to])
            for event in events { try Self.writeJournalEvent(event, in: db) }
        }
    }

    static func writeJournalEvent(_ e: JournalEvent, in db: Database) throws {
        var id = e.id
        var created = e.createdTs
        if let external = e.externalId,
           let row = try Row.fetchOne(db, sql: "SELECT id, createdTs FROM journalEvent WHERE source = ? AND externalId = ?",
                                      arguments: [e.source, external]) {
            id = row["id"]
            created = row["createdTs"]
            if id != e.id { try db.execute(sql: "DELETE FROM journalEvent WHERE id = ?", arguments: [e.id]) }
        }
        try db.execute(sql: """
            INSERT OR REPLACE INTO journalEvent
              (id, behaviourId, day, ts, endTs, amount, unit, scale, answer, source, externalId, prefillOrigin, note,
               createdTs, updatedTs)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [id, e.behaviourId, e.day, e.ts, e.endTs, e.amount, e.unit, e.scale, e.answer ? 1 : 0,
                             e.source, e.externalId, e.prefillOrigin?.rawValue, e.note, created, e.updatedTs])
    }

    static func journalEvent(_ row: Row) -> JournalEvent {
        let origin: String? = row["prefillOrigin"]
        return JournalEvent(id: row["id"], behaviourId: row["behaviourId"], day: row["day"], ts: row["ts"],
                            endTs: row["endTs"], amount: row["amount"], unit: row["unit"], scale: row["scale"],
                            answer: (row["answer"] as Int) != 0, source: row["source"], externalId: row["externalId"],
                            prefillOrigin: origin.flatMap(JournalEvent.Origin.init(rawValue:)), note: row["note"],
                            createdTs: row["createdTs"], updatedTs: row["updatedTs"])
    }

    // MARK: - Behaviour settings

    public func journalBehaviourSettings() async throws -> [JournalBehaviourSetting] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM journalBehaviour ORDER BY COALESCE(sortIndex, 1000000), id")
                .map(Self.journalBehaviourSetting)
        }
    }

    public func upsertJournalBehaviourSettings(_ settings: [JournalBehaviourSetting]) async throws {
        guard !settings.isEmpty else { return }
        try syncWrite { db in
            for s in settings {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO journalBehaviour
                      (id, custom, nameOverride, category, capturesJSON, unit, presetsJSON, askWhen, active, section,
                       sortIndex, archived, coachPrivate, autoMissingIsNo, updatedTs)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [s.id, s.custom ? 1 : 0, s.nameOverride, s.category, s.capturesJSON, s.unit,
                                     s.presetsJSON, s.askWhen, s.active ? 1 : 0, s.section, s.sortIndex,
                                     s.archived ? 1 : 0, s.coachPrivate.map { $0 ? 1 : 0 },
                                     s.autoMissingIsNo ? 1 : 0, s.updatedTs])
            }
        }
    }

    static func journalBehaviourSetting(_ row: Row) -> JournalBehaviourSetting {
        let coachPrivate: Int? = row["coachPrivate"]
        return JournalBehaviourSetting(
            id: row["id"], custom: (row["custom"] as Int) != 0, nameOverride: row["nameOverride"],
            category: row["category"], capturesJSON: row["capturesJSON"], unit: row["unit"],
            presetsJSON: row["presetsJSON"], askWhen: row["askWhen"], active: (row["active"] as Int) != 0,
            section: row["section"], sortIndex: row["sortIndex"], archived: (row["archived"] as Int) != 0,
            coachPrivate: coachPrivate.map { $0 != 0 }, autoMissingIsNo: (row["autoMissingIsNo"] as Int) != 0,
            updatedTs: row["updatedTs"])
    }

    // MARK: - Wording decisions

    public func journalWordingDecisions() async throws -> [JournalWordingDecision] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM journalWording ORDER BY wordingNorm").compactMap { row in
                guard let origin = JournalWordingDecision.Origin(rawValue: row["origin"]) else { return nil }
                return JournalWordingDecision(wordingNorm: row["wordingNorm"], wording: row["wording"],
                                              behaviourId: row["behaviourId"], qualifier: row["qualifier"],
                                              origin: origin, decidedTs: row["decidedTs"])
            }
        }
    }

    /// Writes decisions, replacing an earlier one for the same wording.
    public func upsertJournalWordingDecisions(_ decisions: [JournalWordingDecision]) async throws {
        guard !decisions.isEmpty else { return }
        try syncWrite { db in
            for d in decisions {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO journalWording (wordingNorm, wording, behaviourId, qualifier, origin, decidedTs)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [d.wordingNorm, d.wording, d.behaviourId, d.qualifier, d.origin.rawValue,
                                     d.decidedTs])
            }
        }
    }

    /// Writes only decisions for wordings not decided yet; returns how many it wrote. The adoption of the old
    /// aliases uses it, so running it again never overrides a decision taken since.
    @discardableResult
    public func insertMissingJournalWordingDecisions(_ decisions: [JournalWordingDecision]) async throws -> Int {
        guard !decisions.isEmpty else { return 0 }
        return try syncWrite { db in
            var written = 0
            for d in decisions {
                try db.execute(sql: """
                    INSERT OR IGNORE INTO journalWording (wordingNorm, wording, behaviourId, qualifier, origin, decidedTs)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [d.wordingNorm, d.wording, d.behaviourId, d.qualifier, d.origin.rawValue,
                                     d.decidedTs])
                written += db.changesCount
            }
            return written
        }
    }

    public func deleteJournalWordingDecision(wordingNorm: String) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM journalWording WHERE wordingNorm = ?", arguments: [wordingNorm])
        }
    }

    // MARK: - Stacks

    public func journalStacks() async throws -> [JournalStack] {
        try syncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM journalStack ORDER BY sortIndex, name").compactMap { row in
                let json: String = row["itemsJSON"]
                guard let items = try? JSONDecoder().decode([JournalStack.Item].self, from: Data(json.utf8)) else {
                    return nil
                }
                return JournalStack(id: row["id"], name: row["name"], items: items, sortIndex: row["sortIndex"],
                                    updatedTs: row["updatedTs"])
            }
        }
    }

    public func upsertJournalStack(_ stack: JournalStack) async throws {
        let items = String(decoding: try JSONEncoder().encode(stack.items), as: UTF8.self)
        try syncWrite { db in
            try db.execute(sql: """
                INSERT OR REPLACE INTO journalStack (id, name, itemsJSON, sortIndex, updatedTs) VALUES (?, ?, ?, ?, ?)
                """, arguments: [stack.id, stack.name, items, stack.sortIndex, stack.updatedTs])
        }
    }

    public func deleteJournalStack(id: String) async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM journalStack WHERE id = ?", arguments: [id])
        }
    }
}
