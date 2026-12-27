import Foundation
import GRDB

// MARK: - Cleaned routes and their best times (migration v138)
//
// A DERIVED table: every row is worked out from a workout's route and can be worked out again. It exists for speed only
// (best times, stretches and the map read every route at once), and because the timed points of a recording lie in the
// phone's own files, not in this database. The rules live in StrandCore (`RouteDigests`); the store keeps the rows.
//
// Analysis migration required: no. No score reads it. A recipe rebuild marks the rows as due (`RebuildStep.routeDigests`).

public struct RouteDigestRow: Equatable, Sendable {
    public var key: WorkoutKey
    /// `RouteDigests.Source.rawValue`: what the times came from.
    public var source: String
    /// The version of the rules that made it; 0 = due again.
    public var version: Int
    /// The phone was asked for the timed points of this workout and answered.
    public var pointsAsked: Bool
    /// JSON of the cleaned way.
    public var track: String
    /// JSON of the best times inside it.
    public var marks: String
    public var updatedTs: Int

    public init(key: WorkoutKey, source: String, version: Int, pointsAsked: Bool, track: String, marks: String, updatedTs: Int) {
        self.key = key; self.source = source; self.version = version; self.pointsAsked = pointsAsked
        self.track = track; self.marks = marks; self.updatedTs = updatedTs
    }
}

enum RouteDigestSchema {
    static func create(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE routeDigest (
              deviceId TEXT NOT NULL,
              startTs INTEGER NOT NULL,
              sport TEXT NOT NULL,
              source TEXT NOT NULL,
              version INTEGER NOT NULL,
              pointsAsked INTEGER NOT NULL,
              track TEXT NOT NULL,
              marks TEXT NOT NULL,
              updatedTs INTEGER NOT NULL,
              PRIMARY KEY (deviceId, startTs, sport)
            )
            """)
    }
}

extension WhoopStore {
    /// Every row; without `tracks` the ways are left empty, which is all the best times need.
    public func routeDigests(tracks: Bool, from: Int = 0) async throws -> [RouteDigestRow] {
        try syncRead { db in
            try Row.fetchAll(db, sql: """
                SELECT deviceId, startTs, sport, source, version, pointsAsked, \(tracks ? "track" : "'' AS track"), marks, updatedTs
                FROM routeDigest WHERE startTs >= ? ORDER BY startTs DESC, deviceId, sport
                """, arguments: [from]).map(Self.routeDigest)
        }
    }

    public func routeDigest(_ key: WorkoutKey) async throws -> RouteDigestRow? {
        try syncRead { db in
            try Row.fetchOne(db, sql: "SELECT * FROM routeDigest WHERE deviceId = ? AND startTs = ? AND sport = ?",
                             arguments: [key.deviceId, key.startTs, key.sport]).map(Self.routeDigest)
        }
    }

    private static func routeDigest(_ r: Row) -> RouteDigestRow {
        RouteDigestRow(key: WorkoutKey(deviceId: r["deviceId"], startTs: r["startTs"], sport: r["sport"]), source: r["source"],
                       version: r["version"], pointsAsked: r["pointsAsked"], track: r["track"], marks: r["marks"],
                       updatedTs: r["updatedTs"])
    }

    public func saveRouteDigests(_ rows: [RouteDigestRow]) async throws {
        guard !rows.isEmpty else { return }
        try syncWrite { db in
            for r in rows {
                try db.execute(sql: """
                    INSERT OR REPLACE INTO routeDigest (deviceId, startTs, sport, source, version, pointsAsked, track, marks, updatedTs)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """, arguments: [r.key.deviceId, r.key.startTs, r.key.sport, r.source, r.version, r.pointsAsked, r.track, r.marks, r.updatedTs])
            }
        }
    }

    /// Notes that the phone has no timed points for a workout. What is stored stays and counts as current.
    public func markRoutePointsAsked(_ key: WorkoutKey, version: Int) async throws {
        try syncWrite { db in
            try db.execute(sql: "UPDATE routeDigest SET pointsAsked = 1, version = ? WHERE deviceId = ? AND startTs = ? AND sport = ?",
                           arguments: [version, key.deviceId, key.startTs, key.sport])
        }
    }

    /// Makes every row due again without losing it: the points of a restored phone may be gone, and then the old row is
    /// all there is.
    public func markRouteDigestsDue() async throws {
        try syncWrite { db in try db.execute(sql: "UPDATE routeDigest SET version = 0, pointsAsked = 0") }
    }

    /// Follows a workout whose sport was corrected, and removes the rows of deleted ones.
    public func pruneRouteDigests() async throws {
        try syncWrite { db in
            try db.execute(sql: """
                UPDATE OR IGNORE routeDigest SET version = 0, pointsAsked = 0, sport = (SELECT w.sport FROM workout w
                    WHERE w.deviceId = routeDigest.deviceId AND w.startTs = routeDigest.startTs ORDER BY w.sport LIMIT 1)
                WHERE NOT EXISTS (SELECT 1 FROM workout w WHERE w.deviceId = routeDigest.deviceId
                    AND w.startTs = routeDigest.startTs AND w.sport = routeDigest.sport)
                AND EXISTS (SELECT 1 FROM workout w WHERE w.deviceId = routeDigest.deviceId AND w.startTs = routeDigest.startTs)
                """)
            try db.execute(sql: """
                DELETE FROM routeDigest WHERE NOT EXISTS (SELECT 1 FROM workout w WHERE w.deviceId = routeDigest.deviceId
                    AND w.startTs = routeDigest.startTs AND w.sport = routeDigest.sport)
                """)
        }
    }
}
