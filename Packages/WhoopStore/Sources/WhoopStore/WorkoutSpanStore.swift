import Foundation
import GRDB

// MARK: - A workout with everything that hangs on it, as one copy
//
// Shortening a workout moves its start, and the start is part of the key of every table that says something about it. So
// the change is one transaction over all of them: copies of the rows as they were (`WorkoutCopy`) go into a document, the
// shortened rows take their place, and bringing the workout back writes the copies again, byte for byte.
//
// The strap's own readings are in other tables and are never touched.
//
// Analysis migration required: no.

/// One stored value, as plain JSON where JSON has it.
public enum StoredCell: Equatable, Sendable {
    case null, int(Int64), double(Double), text(String), blob(Data)
}

extension StoredCell: Codable {
    private struct Blob: Codable { var blob: Data }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Int64.self) { self = .int(v) }
        else if let v = try? c.decode(Double.self) { self = .double(v) }
        else if let v = try? c.decode(String.self) { self = .text(v) }
        else { self = .blob(try c.decode(Blob.self).blob) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .int(let v): try c.encode(v)
        case .double(let v): try c.encode(v)
        case .text(let v): try c.encode(v)
        case .blob(let v): try c.encode(Blob(blob: v))
        }
    }

    init(_ value: DatabaseValue) {
        switch value.storage {
        case .null: self = .null
        case .int64(let v): self = .int(v)
        case .double(let v): self = .double(v)
        case .string(let v): self = .text(v)
        case .blob(let v): self = .blob(v)
        }
    }

    var databaseValue: DatabaseValue {
        switch self {
        case .null: return .null
        case .int(let v): return v.databaseValue
        case .double(let v): return v.databaseValue
        case .text(let v): return v.databaseValue
        case .blob(let v): return v.databaseValue
        }
    }

    public var int: Int? {
        switch self { case .int(let v): return Int(v); case .double(let v): return Int(exactly: v); default: return nil }
    }
    public var double: Double? {
        switch self { case .int(let v): return Double(v); case .double(let v): return v; default: return nil }
    }
    public var text: String? { if case .text(let v) = self { return v } else { return nil } }
    public var blob: Data? { if case .blob(let v) = self { return v } else { return nil } }

    public init(_ v: Int?) { self = v.map { .int(Int64($0)) } ?? .null }
    public init(_ v: Double?) { self = v.map { .double($0) } ?? .null }
    public init(_ v: String?) { self = v.map { .text($0) } ?? .null }
}

public struct WorkoutCopy: Codable, Equatable, Sendable {
    public typealias Cells = [String: StoredCell]
    public var deviceId: String
    public var startTs: Int
    public var sport: String
    /// Table name to its rows. The columns are the ones the table had when the copy was made.
    public var tables: [String: [Cells]]

    public init(key: WorkoutKey, tables: [String: [Cells]]) {
        deviceId = key.deviceId; startTs = key.startTs; sport = key.sport; self.tables = tables
    }

    public var key: WorkoutKey { WorkoutKey(deviceId: deviceId, startTs: startTs, sport: sport) }

    /// The same rows under another key.
    public func moved(to key: WorkoutKey) -> WorkoutCopy {
        WorkoutCopy(key: key, tables: tables.mapValues { rows in
            rows.map { row in
                row.merging(["deviceId": .text(key.deviceId), "startTs": .int(Int64(key.startTs)), "sport": .text(key.sport)]) { $1 }
            }
        })
    }

    /// The tables a copy holds, the workout first: the others refuse a row without it.
    static let all = ["workout", "workoutRecording", "workoutElevation", "workoutLap", "sessionSeries", "sessionPoolLength",
                      "routeDigest", "workoutEnergySource", "workoutHeartRateFill"]
}

/// Everything one change to the span of a session writes.
public struct WorkoutSpanWrite: Sendable {
    public var remove: [WorkoutKey] = []
    public var insert: [WorkoutCopy] = []
    /// Imports kept away while their session is shortened, and imports let in again.
    public var hide: [WorkoutKey] = []
    public var show: [WorkoutKey] = []
    /// A strength session logged here: its new start and end.
    public var native: (id: UUID, startTs: Int, endTs: Int)?
    public var link: [TrainingSessionLinkRow] = []
    public var unlink: [String] = []
    /// Sessions whose stored load is worked out again.
    public var forgetLoads: [String] = []
    public var loads: [WorkoutCopy.Cells] = []
    public var record: RaceRecord?
    public var dropRecord: String?
    /// The wearer's answers about two sessions ("keep apart", "one session") hang on a key with the start: what was said of the
    /// first key holds for the second as well.
    public var carryDecisions: [(from: String, to: String)] = []
    /// The answer whether it was hot, which hangs on the start too.
    public var carryHeat: [(from: WorkoutKey, to: WorkoutKey)] = []
    public init() {}
}

extension WhoopStore {
    /// A workout with all its rows. nil when it is not stored.
    public func workoutCopy(_ key: WorkoutKey) async throws -> WorkoutCopy? {
        try syncRead { db in
            var tables: [String: [WorkoutCopy.Cells]] = [:]
            for table in WorkoutCopy.all {
                let rows = try Row.fetchAll(db, sql: "SELECT * FROM \(table) WHERE deviceId = ? AND startTs = ? AND sport = ?",
                                            arguments: [key.deviceId, key.startTs, key.sport])
                if !rows.isEmpty { tables[table] = rows.map(Self.cells) }
            }
            return tables["workout"] == nil ? nil : WorkoutCopy(key: key, tables: tables)
        }
    }

    /// The stored loads of sessions, as they are.
    public func trainingSessionLoadCells(_ sessionIds: [String]) async throws -> [WorkoutCopy.Cells] {
        try syncRead { db in
            try sessionIds.flatMap { id in
                try Row.fetchAll(db, sql: "SELECT * FROM trainingSessionLoad WHERE sessionId = ?", arguments: [id]).map(Self.cells)
            }
        }
    }

    private static func cells(_ row: Row) -> WorkoutCopy.Cells {
        Dictionary(uniqueKeysWithValues: row.map { ($0.0, StoredCell($0.1)) })
    }

    /// Writes the change, all of it or nothing.
    public func writeWorkoutSpan(_ w: WorkoutSpanWrite) async throws {
        try syncWrite { db in
            for key in w.remove {
                for table in WorkoutCopy.all.reversed() {
                    try db.execute(sql: "DELETE FROM \(table) WHERE deviceId = ? AND startTs = ? AND sport = ?",
                                   arguments: [key.deviceId, key.startTs, key.sport])
                }
            }
            for key in w.show {
                try db.execute(sql: "DELETE FROM removedImport WHERE deviceId = ? AND startTs = ?", arguments: [key.deviceId, key.startTs])
            }
            for copy in w.insert {
                for table in WorkoutCopy.all { for row in copy.tables[table] ?? [] { try Self.insert(row, into: table, db) } }
            }
            for key in w.hide {
                try db.execute(sql: "INSERT OR IGNORE INTO removedImport (deviceId, startTs) VALUES (?, ?)", arguments: [key.deviceId, key.startTs])
            }
            if let n = w.native {
                try db.execute(sql: "UPDATE trainingWorkoutNative SET startedAtTs = ?, endedAtTs = ? WHERE id = ?",
                               arguments: [n.startTs, n.endTs, n.id.uuidString])
            }
            for key in w.unlink { try db.execute(sql: "DELETE FROM trainingSessionLink WHERE componentKey = ?", arguments: [key]) }
            for l in w.link {
                try db.execute(sql: "INSERT OR REPLACE INTO trainingSessionLink (componentKey, sessionId, origin, updatedAtTs) VALUES (?, ?, ?, ?)",
                               arguments: [l.componentKey, l.sessionId, l.origin, l.updatedAtTs])
            }
            for (from, to) in w.carryDecisions where from != to {
                for r in try Row.fetchAll(db, sql: "SELECT * FROM trainingSessionPairDecision WHERE leftKey = ? OR rightKey = ?", arguments: [from, from]) {
                    let left: String = r["leftKey"], right: String = r["rightKey"], other = left == from ? right : left
                    // One answer for a pair, whichever way round it was stored.
                    guard other != to, try Row.fetchOne(db, sql: "SELECT 1 FROM trainingSessionPairDecision WHERE (leftKey = ? AND rightKey = ?) OR (leftKey = ? AND rightKey = ?)",
                                                        arguments: [other, to, to, other]) == nil else { continue }
                    try db.execute(sql: "INSERT INTO trainingSessionPairDecision (leftKey, rightKey, decision, updatedAtTs) VALUES (?, ?, ?, ?)",
                                   arguments: [min(other, to), max(other, to), r["decision"] as String, r["updatedAtTs"] as Int])
                }
            }
            for (from, to) in w.carryHeat where from.startTs != to.startTs || from.deviceId != to.deviceId {
                let prefix = "\(from.deviceId)|\(from.startTs)|"
                guard let r = try Row.fetchOne(db, sql: "SELECT json, updatedAt FROM raceRecord WHERE kind = ? AND substr(id, 1, length(?)) = ? ORDER BY updatedAt DESC",
                                               arguments: [RaceRecordKind.heatAnswer.rawValue, prefix, prefix]) else { continue }
                try db.execute(sql: "INSERT OR REPLACE INTO raceRecord (kind, id, json, updatedAt) VALUES (?, ?, ?, ?)",
                               arguments: [RaceRecordKind.heatAnswer.rawValue, "\(to.deviceId)|\(to.startTs)|\(to.sport)", r["json"] as String, r["updatedAt"] as Int])
            }
            for id in w.forgetLoads { try db.execute(sql: "DELETE FROM trainingSessionLoad WHERE sessionId = ?", arguments: [id]) }
            for row in w.loads { try Self.insert(row, into: "trainingSessionLoad", db) }
            if let id = w.dropRecord {
                try db.execute(sql: "DELETE FROM raceRecord WHERE kind = ? AND id = ?", arguments: [RaceRecordKind.workoutSpan.rawValue, id])
            }
            if let r = w.record {
                try db.execute(sql: "INSERT OR REPLACE INTO raceRecord (kind, id, json, updatedAt) VALUES (?, ?, ?, ?)",
                               arguments: [RaceRecordKind.workoutSpan.rawValue, r.id, r.json, r.updatedAt])
            }
        }
    }

    /// Writes a copied row. A column the table no longer has is left out, a new one keeps its default.
    private static func insert(_ row: WorkoutCopy.Cells, into table: String, _ db: Database) throws {
        let known = Set(try db.columns(in: table).map(\.name))
        let names = row.keys.filter(known.contains).sorted()
        try db.execute(sql: """
            INSERT OR REPLACE INTO \(table) (\(names.joined(separator: ", "))) VALUES (\(databaseQuestionMarks(count: names.count)))
            """, arguments: StatementArguments(names.map { row[$0]!.databaseValue }))
    }

    /// Removes the originals of workouts that were deleted since, so that nothing outlives its workout; the answers about
    /// their end as well.
    public func pruneWorkoutSpans() async throws {
        try syncWrite { db in
            for kind in [RaceRecordKind.workoutSpan.rawValue, RaceRecordKind.stopAnswer.rawValue] {
                for id in try String.fetchAll(db, sql: "SELECT id FROM raceRecord WHERE kind = ?", arguments: [kind]) {
                    guard try !Self.spanOwnerExists(id, db) else { continue }
                    try db.execute(sql: "DELETE FROM raceRecord WHERE kind = ? AND id = ?", arguments: [kind, id])
                }
            }
        }
    }

    /// The id of the document that belongs to a workout. Without the sport, which the wearer may correct later.
    public static func spanId(deviceId: String, startTs: Int) -> String { "row|\(startTs)|\(deviceId)" }
    public static func spanId(native id: UUID) -> String { "native|\(id.uuidString)" }

    private static func spanOwnerExists(_ id: String, _ db: Database) throws -> Bool {
        let parts = id.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        if parts.first == "native", parts.count == 2 {
            return try Int.fetchOne(db, sql: "SELECT 1 FROM trainingWorkoutNative WHERE id = ?", arguments: [parts[1]]) != nil
        }
        guard parts.count == 3, let start = Int(parts[1]) else { return false }
        return try Int.fetchOne(db, sql: "SELECT 1 FROM workout WHERE deviceId = ? AND startTs = ?", arguments: [parts[2], start]) != nil
    }
}
