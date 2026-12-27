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
    public struct SessionBest: Codable, Equatable, Sendable { public var mark: BestTimes.Mark; public var place: Int? }

    public static func bests(in key: WorkoutKey, store: WhoopStore, timeZone: TimeZone) async throws -> [SessionBest] {
        let family = SessionMeasures.family(sport: key.sport)
        let all = try await RouteDigests.sessions(store: store, tracks: false, families: [family], timeZone: timeZone)
        guard let own = all.first(where: { $0.keys.contains(key) }) else { return [] }
        let boards = BestTimes.boards(all.map(entry), family: family)
        return own.marks.map { m in
            var shown = m
            shown.seconds = m.seconds.rounded()
            return SessionBest(mark: shown, place: boards.first { $0.distanceM == m.distanceM }?.places.first { $0.sessionId == own.id }?.place)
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
