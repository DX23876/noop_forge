import Foundation
import GRDB
import StrandTraining
import WhoopStore

// RouteDigests.swift: keeps `routeDigest` (v138) up to date. Every workout with a route has one row with its cleaned way
// and the best times inside it. A row is worked out from the best source there is:
//
//   points  the timed positions of a recording. They lie in files on the phone, so the phone hands them over:
//           `due` names the workouts, `put` takes the points (none: there are none).
//   speed   the stored line laid along the measured speed (a file, Health).
//   line    the line alone: enough for the map, no times.
//
// The table is derived and can be rebuilt at any time. `rebuild` never deletes a row whose points may be gone: it marks
// them as due, and the old row serves until a better one replaces it.
//
// Analysis migration required: no.

public enum RouteDigests {
    /// Raise it when the rules of `RouteTrack` or `BestTimes` change: every row is then due again without a recipe.
    public static let version = 1

    public enum Source: String, Codable, CaseIterable, Sendable {
        case points, speed, line
        var rank: Int { switch self { case .points: return 0; case .speed: return 1; case .line: return 2 } }
    }

    /// The cleaned way in few characters: the line as a polyline, times in tenths of a second from the first.
    struct Packed: Codable {
        var line: String
        var from: Double?
        var steps: [Int]
        var breaks: [Int]

        init(_ t: RouteTrack) {
            line = RouteMatch.encode(t.fixes)
            let tenths = t.times.map { Int(($0 * 10).rounded()) }
            from = tenths.first.map { Double($0) / 10 }
            steps = zip(tenths, tenths.dropFirst()).map { $1 - $0 }
            breaks = t.breaks
        }
        var track: RouteTrack? {
            guard let fixes = RouteMatch.decode(line), fixes.count >= 2 else { return nil }
            var tenths = Int(((from ?? 0) * 10).rounded())
            var times: [Double] = from == nil ? [] : [Double(tenths) / 10]
            if from != nil { for s in steps { tenths += s; times.append(Double(tenths) / 10) } }
            return RouteTrack(fixes: fixes, times: times, breaks: breaks)
        }
    }

    static func row(_ key: WorkoutKey, _ source: Source, _ track: RouteTrack, asked: Bool, now: Int) -> RouteDigestRow? {
        func json(_ v: some Encodable) -> String? { (try? JSONEncoder().encode(v)).map { String(decoding: $0, as: UTF8.self) } }
        guard let t = json(Packed(track)), let m = json(BestTimes.marks(track, family: SessionMeasures.family(sport: key.sport))) else { return nil }
        return RouteDigestRow(key: key, source: source.rawValue, version: version, pointsAsked: asked, track: t, marks: m, updatedTs: now)
    }

    private static func packed(_ r: RouteDigestRow) -> RouteTrack? {
        (try? JSONDecoder().decode(Packed.self, from: Data(r.track.utf8)))?.track
    }

    /// The stored way is rounded, so times read from it again can move by a second. With the same distances in reach the
    /// old ones stay.
    private static func sameDistances(_ a: RouteDigestRow, _ b: RouteDigestRow) -> Bool {
        func marks(_ r: RouteDigestRow) -> [BestTimes.Mark] { (try? JSONDecoder().decode([BestTimes.Mark].self, from: Data(r.marks.utf8))) ?? [] }
        let x = marks(a), y = marks(b)
        return x.map(\.distanceM) == y.map(\.distanceM) && zip(x, y).allSatisfy { abs($0.seconds - $1.seconds) <= 2 }
    }

    // MARK: Filling

    /// Works out the rows the store can fill itself, at most `limit` at a time, and returns how many are left. `files`
    /// are the iPhone's route lines by "start|sport"; Android keeps its lines in the store.
    @discardableResult
    public static func refresh(store: WhoopStore, files: [String: String] = [:], limit: Int = 200, now: Int) async throws -> Int {
        try await store.pruneRouteDigests()
        try await store.pruneWorkoutSpans()
        // A shortened workout has its cut row already, and the lines here are those of the whole way.
        let shortened = Set(try await store.raceRecordIds(.workoutSpan))
        let keys = try await store.registryWriter.read { db in
            try Row.fetchAll(db, sql: "SELECT deviceId, startTs, sport FROM workout ORDER BY startTs DESC")
                .map { WorkoutKey(deviceId: $0["deviceId"], startTs: $0["startTs"], sport: $0["sport"]) }
        }
        let lines = try await store.workoutRoutePolylines(from: 0, to: Int(Int32.max) * 2)
        var known: [WorkoutKey: RouteDigestRow] = [:]
        for r in try await store.routeDigests(tracks: false) { known[r.key] = r }
        var todo: [(WorkoutKey, String)] = []
        for key in keys {
            guard let line = lines[key] ?? files["\(key.startTs)|\(key.sport)"], !line.isEmpty else { continue }
            if let r = known[key], r.version == version || r.source == Source.points.rawValue { continue }
            if shortened.contains(WhoopStore.spanId(deviceId: key.deviceId, startTs: key.startTs)) { continue }
            todo.append((key, line))
        }
        var rows: [RouteDigestRow] = []
        for (key, polyline) in todo.prefix(max(1, limit)) {
            let line = RouteMatch.decode(polyline) ?? []
            let speed = ((try? await store.sessionSeries(for: key)) ?? []).filter { $0.kind == .speed }
                .max { $0.grid.measuredSeconds < $1.grid.measuredSeconds }
            let asked = known[key]?.pointsAsked ?? false
            if let speed, let t = RouteTrack(line: line, speed: speed.grid) {
                if let r = row(key, .speed, t, asked: asked, now: now) { rows.append(r) }
            } else if let t = RouteTrack(line: line) {
                if let r = row(key, .line, t, asked: asked, now: now) { rows.append(r) }
            } else {
                // A line nothing can be read from gets an empty row, or it would be tried at every refresh.
                rows.append(RouteDigestRow(key: key, source: Source.line.rawValue, version: version, pointsAsked: asked, track: "", marks: "[]", updatedTs: now))
            }
        }
        try await store.saveRouteDigests(rows)
        return max(0, todo.count - rows.count)
    }

    /// The workouts whose timed points the phone should hand over, the newest first.
    public static func due(store: WhoopStore, limit: Int = 50) async throws -> [WorkoutKey] {
        Array(try await store.routeDigests(tracks: false).filter { !$0.pointsAsked || $0.version != version }.map(\.key).prefix(max(1, limit)))
    }

    /// Takes the timed points of one workout. Too few or unusable ones leave the row as it was. False for a workout the
    /// store does not hold.
    @discardableResult
    public static func put(_ points: [TimedFix], for key: WorkoutKey, store: WhoopStore, now: Int) async throws -> Bool {
        let exists = try await store.registryWriter.read { db in
            try Bool.fetchOne(db, sql: "SELECT 1 FROM workout WHERE deviceId = ? AND startTs = ? AND sport = ?",
                              arguments: [key.deviceId, key.startTs, key.sport]) ?? false
        }
        guard exists else { return false }
        // The phone hands over the whole recording; of a shortened workout only its part counts.
        let span = try await SessionSpan.inForce(key, store: store)
        let points = span.map { s in points.filter { $0.ts >= Double(s.lowerBound) && $0.ts <= Double(s.upperBound) } } ?? points
        if let t = RouteTrack(points, family: SessionMeasures.family(sport: key.sport)), let r = row(key, .points, t, asked: true, now: now) {
            try await store.saveRouteDigests([r])
        } else if let old = try await store.routeDigest(key), old.version != version, old.source == Source.points.rawValue, let kept = packed(old),
                  let r = row(key, .points, kept.reread(as: SessionMeasures.family(sport: key.sport)), asked: true, now: now), !sameDistances(r, old) {
            // The points are gone but their way is stored. The marks were read under older rules or, after a corrected
            // sport, as another sport: a ride of 5 km in nine minutes must not stand among the runs.
            try await store.saveRouteDigests([r])
        } else {
            try await store.markRoutePointsAsked(key, version: version)
        }
        return true
    }

    /// The rebuild step of a recipe.
    static func rebuild(store: WhoopStore, now: Int) async throws {
        try await store.markRouteDigestsDue()
        while try await refresh(store: store, now: now) > 0 {}
    }

    // MARK: Reading

    /// One physical session with its way; two copies of one ride are one session, under the row the list shows.
    public struct Session: Sendable {
        public var key: WorkoutKey
        public var keys: [WorkoutKey]
        public var day: String
        public var startTs: Int
        public var family: PlannedDay.Family
        public var source: Source
        /// nil when only the marks were asked for.
        public var track: RouteTrack?
        public var marks: [BestTimes.Mark]
        /// Time without pauses, as the workout page shows it.
        public var seconds: Double?
        /// "device|start|sport", stable as long as the workout is.
        public var id: String { RouteDigests.id(key) }
    }

    public static func id(_ key: WorkoutKey) -> String { "\(key.deviceId)|\(key.startTs)|\(key.sport)" }

    /// The sessions with a route starting at `from` or later, newest first.
    public static func sessions(store: WhoopStore, tracks: Bool, families: Set<PlannedDay.Family>? = nil, from start: Int = 0,
                                timeZone: TimeZone) async throws -> [Session] {
        let digests = try await store.routeDigests(tracks: tracks, from: start)
        guard let from = digests.map(\.key.startTs).min(), let to = digests.map(\.key.startTs).max() else { return [] }
        let byKey = Dictionary(digests.map { ($0.key, $0) }) { a, _ in a }
        var out: [Session] = []
        for group in SessionMeasures.group(await SessionMeasures.rows(store: store, from: from - 86_400, to: to + 86_400)) {
            let family = SessionMeasures.family(group[0].row)
            if let families, !families.contains(family) { continue }
            let found = group.compactMap { byKey[$0.key] }.compactMap { r in Source(rawValue: r.source).map { (r, $0) } }
            guard let (digest, source) = found.min(by: { $0.1.rank < $1.1.rank }) else { continue }
            let track = tracks ? packed(digest) : nil
            if tracks, track == nil { continue }
            // The marks belong to the sport they were read as; a copy under another name of the same sport shares it.
            let marks = (try? JSONDecoder().decode([BestTimes.Mark].self, from: Data(digest.marks.utf8))) ?? []
            out.append(Session(key: group[0].key, keys: group.map(\.key), day: WallClock.reading(group[0].row.startTs, timeZone: timeZone).day,
                               startTs: group[0].row.startTs, family: family, source: source, track: track, marks: marks,
                               seconds: group[0].row.durationS ?? Double(group[0].row.endTs - group[0].row.startTs)))
        }
        return out.sorted { $0.startTs > $1.startTs }
    }
}
