import Foundation
import StrandTraining
import WhoopStore

// RouteBook.swift: what the pages for best times and stretches read, for both phones.
//
// Analysis migration required: no. Computed when shown; a named stretch is the wearer's input.

public enum RouteBook {

    // MARK: Best times

    public struct Bests: Codable, Equatable, Sendable {
        public var family: PlannedDay.Family
        public var boards: [BestTimes.Board]
        /// Sessions of this sport with a route but without times (an older recording): they are on the map only.
        public var withoutTimes: Int
    }

    public static func bests(_ family: PlannedDay.Family, store: WhoopStore, timeZone: TimeZone) async throws -> Bests {
        let all = try await RouteDigests.sessions(store: store, tracks: false, families: [family], timeZone: timeZone)
        return Bests(family: family, boards: BestTimes.boards(all.map(entry), family: family), withoutTimes: all.filter { $0.source == .line }.count)
    }

    static func entry(_ s: RouteDigests.Session) -> BestTimes.Entry {
        .init(id: s.id, day: s.day, startTs: s.startTs, family: s.family, marks: s.marks)
    }

    /// The best times inside one session, each with the place it holds today (nil from the fourth on).
    public struct SessionBest: Codable, Equatable, Sendable {
        public var mark: BestTimes.Mark
        public var place: Int?
        /// Sessions with a time over this distance, this one included.
        public var sessions: Int
    }

    /// The one best time a workout's page names: the highest place, then the longest distance. None while there is nothing to compare with.
    public static func headline(_ bests: [SessionBest]) -> SessionBest? {
        bests.filter { $0.place != nil && $0.sessions > 1 }.min { ($0.place ?? 9, -$0.mark.distanceM) < ($1.place ?? 9, -$1.mark.distanceM) }
    }

    public static func bests(in key: WorkoutKey, store: WhoopStore, timeZone: TimeZone) async throws -> [SessionBest] {
        let family = SessionMeasures.family(sport: key.sport)
        let all = try await RouteDigests.sessions(store: store, tracks: false, families: [family], timeZone: timeZone)
        guard let own = all.first(where: { $0.keys.contains(key) }) else { return [] }
        let boards = BestTimes.boards(all.map(entry), family: family)
        return own.marks.map { m in
            var shown = m
            shown.seconds = m.seconds.rounded()
            let board = boards.first { $0.distanceM == m.distanceM }
            return SessionBest(mark: shown, place: board?.places.first { $0.sessionId == own.id }?.place, sessions: board?.sessions ?? 0)
        }
    }

    // MARK: Stretches

    public struct Stretches: Codable, Equatable, Sendable {
        /// The wearer's, the newest first, also those without a pass yet.
        public var named: [StretchHistory]
        /// Found in their routes and not named.
        public var found: [StretchHistory]
    }

    public static func named(store: WhoopStore) async throws -> [RouteStretch] {
        try await store.raceRecords(.stretch).compactMap(RaceLibrary.read).reversed()
    }

    public static func stretches(_ family: PlannedDay.Family, store: WhoopStore, timeZone: TimeZone) async throws -> Stretches {
        let all = try await RouteDigests.sessions(store: store, tracks: true, families: [family], timeZone: timeZone).filter { $0.track?.isTimed == true }
        let own = try await named(store: store).filter { $0.family == family }
        let found = RouteStretch.find(all.compactMap(\.track), family: family, known: own)
        func history(_ s: RouteStretch) -> StretchHistory {
            StretchHistory(s, passes: all.flatMap { x in (x.track.map(s.passes) ?? []).map { (sessionId: x.id, day: x.day, pass: $0) } })
        }
        return Stretches(named: own.map(history), found: found.map(history))
    }

    public enum StretchRefusal: String, Error, Codable, CaseIterable, Sendable {
        case noName
        /// Shorter than `RouteStretch.minMeters` or longer than any stretch.
        case length
        /// The session has no route, or the found stretch is not there any more.
        case noRoute
    }

    /// Names a stretch the app found; also renames one of the wearer's.
    public static func name(_ stretch: RouteStretch, _ name: String, store: WhoopStore, now: Int) async throws -> RouteStretch {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !clean.isEmpty else { throw StretchRefusal.noName }
        var s = stretch
        s.name = clean
        if s.id.hasPrefix("found-") { s.id = UUID().uuidString }
        try await RaceLibrary.write(.stretch, id: s.id, s, store: store, now: now)
        return s
    }

    /// The way of a session with the metres along it, to choose a part of; nil when it has no times and so can hold no stretch.
    public struct Way: Codable, Equatable, Sendable {
        public struct Point: Codable, Equatable, Sendable { public var lat: Double; public var lon: Double; public var m: Double }
        public var meters: Double
        public var points: [Point]
        /// The points between two distances, for the map under the choice.
        public func part(from: Double, to: Double) -> [Point] { points.filter { $0.m >= from && $0.m <= to } }
    }

    public static func way(_ key: WorkoutKey, store: WhoopStore, timeZone: TimeZone) async throws -> Way? {
        let family = SessionMeasures.family(sport: key.sport)
        guard BestTimes.distances(family).isEmpty == false,
              let t = try await RouteDigests.sessions(store: store, tracks: true, families: [family], from: key.startTs - 3_600, timeZone: timeZone)
                .first(where: { $0.keys.contains(key) })?.track, t.isTimed, t.meters >= RouteStretch.minMeters else { return nil }
        // Every point of a long ride is more than a small map can draw.
        let step = max(1, t.fixes.count / 400)
        let points = zip(t.fixes, t.along).enumerated().filter { $0.offset % step == 0 || $0.offset == t.fixes.count - 1 }
        return Way(meters: t.meters, points: points.map { Way.Point(lat: $0.element.0.lat, lon: $0.element.0.lon, m: $0.element.1) })
    }

    /// Makes a stretch out of a part of a session, by metres from its start.
    public static func mark(_ name: String, in key: WorkoutKey, fromM: Double, toM: Double, store: WhoopStore, timeZone: TimeZone, now: Int) async throws -> RouteStretch {
        let family = SessionMeasures.family(sport: key.sport)
        guard let track = try await RouteDigests.sessions(store: store, tracks: true, families: [family], timeZone: timeZone)
            .first(where: { $0.keys.contains(key) })?.track else { throw StretchRefusal.noRoute }
        guard fromM.isFinite, toM.isFinite, let s = RouteStretch(id: UUID().uuidString, family: family, line: track.part(from: max(0, fromM), to: min(track.meters, toM))) else {
            throw StretchRefusal.length
        }
        return try await Self.name(s, name, store: store, now: now)
    }

    public static func forget(_ id: String, store: WhoopStore) async throws { try await store.deleteRaceRecord(.stretch, id: id) }
}
