// i18n: data (catalogue phrases)
import Foundation
import StrandTraining
import WhoopStore

// WayPace.swift: how a way goes at the wearer's own pace, for every kind of way the app shows, and its words for both phones.
//
// Analysis migration required: no. Computed when shown.

/// How a page names a way: `session:<device|start|sport>`, `course:<id>`, `plan:<id>`, `line:<polyline>`.
public enum WayRef: Equatable, Sendable {
    case session(WorkoutKey), course(String), plan(String), line([RouteFix])

    public init?(_ id: String) {
        let parts = id.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, !parts[1].isEmpty else { return nil }
        switch parts[0] {
        case "session":
            let p = parts[1].split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            guard p.count == 3, let start = Int(p[1]) else { return nil }
            self = .session(WorkoutKey(deviceId: p[0], startTs: start, sport: p[2]))
        case "course": self = .course(parts[1])
        case "plan": self = .plan(parts[1])
        case "line":
            guard let line = RouteMatch.decode(parts[1]), line.count >= 2 else { return nil }
            self = .line(line)
        default: return nil
        }
    }
}

public enum WayPace {
    /// The runner's own hills cost some reading and change slowly: once a day is enough.
    private actor Hills {
        static let shared = Hills()
        private var known: (store: ObjectIdentifier, day: Int, gradient: PersonalGradient)?
        func read(_ store: WhoopStore, now: Int) async -> PersonalGradient {
            let id = ObjectIdentifier(store), day = now / 86_400
            if let known, known.store == id, known.day == day { return known.gradient }
            let gradient = await RaceWork.ownGradient(store, now: now)
            known = (id, day, gradient)
            return gradient
        }
    }

    /// With a speed that is known already.
    public static func pacer(_ family: PlannedDay.Family, metersPerSecond: Double, store: WhoopStore, now: Int) async -> RoutePacer {
        RoutePacer(metersPerSecond: metersPerSecond, gradient: family == .running ? await Hills.shared.read(store, now: now) : .everyday)
    }

    /// nil until a session with a route is there in this sport.
    public static func pacer(_ family: PlannedDay.Family, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> RoutePacer? {
        guard let speed = try await RouteSuggestions.easySpeed(family, store: store, now: now, timeZone: timeZone) else { return nil }
        return await pacer(family, metersPerSecond: speed, store: store, now: now)
    }

    /// A way with its places and how it goes.
    public struct Read: Sendable {
        public var pacing: RoutePacing
        public var profile: [CoursePoint]
        public var family: PlannedDay.Family
    }

    /// nil for a line without anything known about it, and for a way that is gone. `family` is the sport it is meant for, where the way itself
    /// does not say.
    public static func pacing(_ way: WayRef, family: PlannedDay.Family? = nil, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> RoutePacing? {
        try await read(way, family: family, store: store, now: now, timeZone: timeZone)?.pacing
    }

    public static func read(_ way: WayRef, family: PlannedDay.Family? = nil, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Read? {
        switch way {
        case .line: return nil
        case .plan(let id):
            guard let r = try await PlannedRouteBook.route(id, store: store) else { return nil }
            let pace = try await pacer(r.plan.family, store: store, now: now, timeZone: timeZone)
            return r.plan.pacing(pace).map { Read(pacing: $0, profile: r.plan.profile, family: r.plan.family) }
        case .course(let id):
            guard let course = await RaceLibrary.course(id, store: store)?.route else { return nil }
            let family = family ?? .running
            let pace = try await pacer(family, store: store, now: now, timeZone: timeZone)
            let places = course.samples.map { CoursePoint(lat: $0.lat, lon: $0.lon, elevationM: course.hasElevation ? $0.elevationM : nil) }
            return Read(pacing: RoutePacing(course, meters: course.lengthM, pacer: pace, family: family), profile: places, family: family)
        case .session(let key):
            let family = SessionMeasures.family(sport: key.sport)
            guard let (track, profile) = await recorded(key, store: store) else { return nil }
            let pace = try await pacer(family, store: store, now: now, timeZone: timeZone)
            return RoutePacing(profile, meters: track.meters, pacer: pace, family: family).map { Read(pacing: $0, profile: profile, family: family) }
        }
    }

    /// A recorded way with the heights measured on it. They may count from the start instead of from the sea; only differences are read.
    static func recorded(_ key: WorkoutKey, store: WhoopStore) async -> (RouteTrack, [CoursePoint])? {
        let keys = await RunningBook.copies(of: key, store: store)
        var track: RouteTrack?
        for k in keys where track == nil { track = (try? await store.routeDigest(k)).flatMap(RouteDigests.packed) }
        guard let track, track.fixes.count >= 2 else { return nil }
        guard track.isTimed else { return (track, track.fixes.map { CoursePoint(lat: $0.lat, lon: $0.lon) }) }
        var grid: SecondGrid?
        for k in keys where grid == nil { grid = ((try? await store.sessionSeries(for: k, kinds: [.altitude])) ?? []).max { $0.grid.measuredSeconds < $1.grid.measuredSeconds }?.grid }
        let points = zip(track.fixes, track.times).map { f, t in
            CoursePoint(lat: f.lat, lon: f.lon, elevationM: grid.flatMap { g in [0, -1, 1, -2, 2].lazy.compactMap { g.value(at: Int(t.rounded()) + $0) }.first })
        }
        return (track, points)
    }
}

public enum WayPaceText {
    public static let title = CatalogPhrase("wayPace.title", "Height and pace")
    public static let all = CatalogPhrase("wayPace.all", "Every section")
    /// Beside a way whose heights are not known.
    public static let noHeights = CatalogPhrase("wayPace.noHeights", "The heights of this route are not known, so hills are not in the time.")
    public static let method = CatalogPhrase("wayPace.method", "Even effort at your usual pace: slower uphill, a little faster downhill. Breaks are not counted.")
    public static let walk = CatalogPhrase("wayPace.walk", "Steep enough to walk")
    public static let steepness = CatalogPhrase("wayPace.steepness", "The stronger the colour, the steeper it goes up: from 3, 6 and 10 %.")

    public static func kind(_ k: CourseSection.Kind) -> CatalogPhrase {
        switch k {
        case .climb: return CatalogPhrase("wayPace.climb", "Climb")
        case .descent: return CatalogPhrase("wayPace.descent", "Descent")
        case .rolling: return CatalogPhrase("wayPace.rolling", "Flat or rolling")
        }
    }

    /// "4 %, at most 9 %", for a climb and a descent. Whole percent: the heights are not better than that.
    public static func slope(_ s: RoutePacing.Section) -> CatalogPhrase? {
        guard s.kind != .rolling else { return nil }
        let mean = Int((abs(s.gradient) * 100).rounded()), most = Int((abs(s.steepest) * 100).rounded())
        return most > mean ? CatalogPhrase("wayPace.slope.most", "%lld %%, at most %lld %%", [.int(mean), .int(most)]) : CatalogPhrase("wayPace.slope", "%lld %%", [.int(mean)])
    }

    /// The climbs in one sentence.
    public static func climbs(_ p: RoutePacing) -> CatalogPhrase? {
        guard p.reliefM != nil else { return nil }
        switch p.climbs.count {
        case 0: return CatalogPhrase("wayPace.climbs.none", "No climb worth the name.")
        case 1: return CatalogPhrase("wayPace.climbs.one", "One climb.")
        case let n: return CatalogPhrase("wayPace.climbs", "%lld climbs.", [.int(n)])
        }
    }
}
