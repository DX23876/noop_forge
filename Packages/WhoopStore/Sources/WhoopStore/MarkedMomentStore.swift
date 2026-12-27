import Foundation
import GRDB

// MARK: - Marked moments (rows of the `event` table)
//
// A moment the wearer marked with a double tap, Siri or a shortcut. No table of its own: the `event` table already
// keeps app-level events by device, second and kind, is part of every backup and is never pruned. The rows stand
// under an owner of their own (`markedMomentOwner`), so deleting a strap's data leaves them and the self-hosted
// push, which pages a strap's events, never sends a note.
//
// Analysis migration required: no. The rows are the wearer's own input and nothing is derived from them.

/// One marked moment: the second it was marked and the wearer's note, if any.
public struct MarkedMoment: Equatable, Codable, Sendable, Identifiable {
    /// Unix seconds. Two marks within one second are one moment.
    public let ts: Int
    public var note: String?
    public var id: Int { ts }

    public init(ts: Int, note: String? = nil) {
        self.ts = ts
        self.note = note
    }
}

extension WhoopStore {
    /// The owner the moments stand under in place of a strap's id.
    public static let markedMomentOwner = "noop-moments"
    /// Their event kind.
    public static let markedMomentKind = "MARKED_MOMENT"

    /// Moments marked from `from` through `to` (unix seconds), newest first.
    public func markedMoments(from: Int, to: Int, limit: Int = 500) async throws -> [MarkedMoment] {
        try syncRead { db in
            try Row.fetchAll(db, sql: """
                SELECT ts, payloadJSON FROM event WHERE deviceId = ? AND kind = ? AND ts >= ? AND ts <= ?
                ORDER BY ts DESC LIMIT ?
                """, arguments: [Self.markedMomentOwner, Self.markedMomentKind, from, to, limit])
                .map { MarkedMoment(ts: $0["ts"], note: Self.markedMomentNote($0["payloadJSON"])) }
        }
    }

    /// Adds the moments at `timestamps`; one that is there already keeps its note. How many were new.
    @discardableResult
    public func addMarkedMoments(at timestamps: [Int]) async throws -> Int {
        guard !timestamps.isEmpty else { return 0 }
        return try syncWrite { db in
            var added = 0
            for ts in timestamps {
                try db.execute(sql: """
                    INSERT INTO event (deviceId, ts, kind, payloadJSON) VALUES (?, ?, ?, '{}')
                    ON CONFLICT(deviceId, ts, kind) DO NOTHING
                    """, arguments: [Self.markedMomentOwner, ts, Self.markedMomentKind])
                added += db.changesCount
            }
            return added
        }
    }

    /// Writes the note of the moment at `ts`; nil clears it. False when there is no such moment.
    @discardableResult
    public func setMarkedMomentNote(ts: Int, note: String?) async throws -> Bool {
        let payload = try Self.markedMomentPayload(note)
        return try syncWrite { db in
            try db.execute(sql: "UPDATE event SET payloadJSON = ? WHERE deviceId = ? AND ts = ? AND kind = ?",
                           arguments: [payload, Self.markedMomentOwner, ts, Self.markedMomentKind])
            return db.changesCount > 0
        }
    }

    /// Removes the moment at `ts`. True when a row went.
    @discardableResult
    public func deleteMarkedMoment(ts: Int) async throws -> Bool {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM event WHERE deviceId = ? AND ts = ? AND kind = ?",
                           arguments: [Self.markedMomentOwner, ts, Self.markedMomentKind])
            return db.changesCount > 0
        }
    }

    /// Removes every moment with its note.
    public func deleteAllMarkedMoments() async throws {
        try syncWrite { db in
            try db.execute(sql: "DELETE FROM event WHERE deviceId = ? AND kind = ?",
                           arguments: [Self.markedMomentOwner, Self.markedMomentKind])
        }
    }

    private struct MomentPayload: Codable { var note: String? }

    static func markedMomentPayload(_ note: String?) throws -> String {
        String(decoding: try JSONEncoder().encode(MomentPayload(note: note)), as: UTF8.self)
    }

    static func markedMomentNote(_ payload: String) -> String? {
        (try? JSONDecoder().decode(MomentPayload.self, from: Data(payload.utf8)))?.note
    }
}
