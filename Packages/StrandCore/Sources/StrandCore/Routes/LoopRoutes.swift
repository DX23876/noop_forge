// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandTraining
import WhoopStore

// LoopRoutes.swift: up to three loops from a start point, out of a region on the phone (`RouteRegions`).
//
// The start is used for this answer and written nowhere. A loop is a proposal and is not stored; what the wearer then records is an ordinary route. A loop that
// leaves the app begins where the wearer is, so its line goes through `WayBook.shared` as every other one, and `RouteCredits.line` goes with it.
//
// Analysis migration required: no. Computed when shown.

public enum LoopRoutes {
    /// What is asked for: today's session, or the wearer's own choice with a length or a time.
    public enum Ask: Sendable {
        case session(StudioSession)
        case kind(SessionWay.Kind, PlannedDay.Family, meters: Double?, seconds: Double?)
        case own(LoopWish.Sport, meters: Double?, seconds: Double?, LoopWish.Ground, LoopWish.Hills)

        var family: PlannedDay.Family {
            switch self {
            case .session(let s): return s.family
            case .kind(_, let f, _, _): return f
            case .own(let s, _, _, _, _): return s == .running ? .running : .cycling
            }
        }
        func way(easy: Double?) -> SessionWay? {
            switch self {
            case .session(let s): return SessionWay(s, easyMetersPerSecond: easy)
            case .kind(let k, let f, let m, let t): return SessionWay(k, f, meters: m, seconds: t, easyMetersPerSecond: easy)
            case .own(_, let m, let t, _, _): return SessionWay(.easy, family, meters: m, seconds: t, easyMetersPerSecond: easy)
            }
        }
        func wish(_ way: SessionWay) -> LoopWish? {
            guard case .own(let sport, _, _, let ground, let hills) = self else { return LoopWish(way) }
            return way.meters.map { LoopWish(sport, meters: $0, ground: ground, hills: hills) }
        }
    }

    public enum Missing: String, Codable, CaseIterable, Sendable {
        /// Today needs no way.
        case noSession
        /// A time without a known pace.
        case noPace
        /// Outside `LoopWish.range`.
        case length
        /// No region on the phone holds the start.
        case noRegion
        /// The region that would hold it cannot be read.
        case broken
        /// No way for this sport near the start.
        case noWays
        /// Ways, but no loop worth showing.
        case noLoop
        /// The same, and the region ends close by.
        case regionEnds
    }

    /// What the ground mostly is.
    public enum Ground: String, Codable, CaseIterable, Sendable { case firm, soft, mixed, unknown }
    public enum Note: String, Codable, CaseIterable, Sendable {
        /// The flattest found, and still not flat; or hills were asked for and there are none.
        case notFlatter, notHillier
        case mainRoad, steps
        case startAway
    }

    public struct Suggestion: Codable, Equatable, Sendable {
        public var meters: Double
        /// What the loop really climbs, always shown.
        public var climbM: Double
        /// At the wearer's own pace for this session; nil when it is not known.
        public var seconds: Double?
        public var ground: Ground
        public var firmShare: Double, softShare: Double, mainRoadShare: Double
        /// The share that is run or ridden a second time.
        public var twiceShare: Double
        public var notes: [Note]
        public var line: [RouteFix]
    }

    public struct Result: Codable, Equatable, Sendable {
        public var wish: LoopWish?
        public var loops: [Suggestion] = []
        public var missing: Missing?
        /// How long loops can be, metres, with `length`.
        public var shortestM: Double?, longestM: Double?
        /// The region that was used and the day of its map data.
        public var region: String?, date: String?
        public init(wish: LoopWish? = nil, missing: Missing? = nil) { self.wish = wish; self.missing = missing }
    }

    /// Assumptions: the seconds a search may take, and the metres to the first way that are not worth a word.
    static let patience = 6.0, awayM = 80.0, farM = 400.0

    public static func read(_ ask: Ask, from start: RouteFix, folder: URL, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Result {
        // Whether the session needs a way at all does not hang on the pace.
        guard let any = ask.way(easy: 1), any.meters != nil else { return Result(missing: .noSession) }
        let easy = try await RouteSuggestions.past(ask.family, store: store, now: now, timeZone: timeZone).easy
        guard let way = ask.way(easy: easy), let wish = ask.wish(way) else { return Result(missing: .noPace) }
        // The search takes up to seconds: never on the thread that draws.
        return await Task.detached(priority: .userInitiated) {
            var out = find(wish, from: start, folder: folder, metersPerSecond: way.seconds.flatMap { s in way.meters.map { $0 / s } })
            // An easy or long day may go uphill, but the gentlest way comes first. Who chose for themselves gets the best loop first.
            if case .own = ask {} else if wish.hills == .any { out.loops.sort { $0.climbM / $0.meters < $1.climbM / $1.meters } }
            return out
        }.value
    }

    static func find(_ wish: LoopWish, from start: RouteFix, folder: URL, metersPerSecond: Double?) -> Result {
        var out = Result(wish: wish)
        let range = LoopWish.range(wish.sport)
        guard range.contains(wish.meters) else { out.missing = .length; out.shortestM = range.lowerBound; out.longestM = range.upperBound; return out }
        var (files, problem) = RouteRegions.holding(start, folder: folder)
        guard !files.isEmpty else { out.missing = problem == nil ? .noRegion : .broken; return out }
        let from = WayPoint(start.lat, start.lon), until = Date().addingTimeInterval(patience)
        // Regions overlap at their edges: the next one may know what the first does not.
        for file in files {
            let region: WayRegion
            do { region = try file.region(around: from, reach: wish.reach) } catch { problem = RouteRegions.refusal(error); continue }
            let finder = LoopFinder(region, sport: wish.sport)
            guard let near = finder.nearest(from), near.meters <= farM else { if out.missing == nil { out.missing = .noWays }; continue }
            let loops = finder.loops(from: from, wish, until: until)
            guard !loops.isEmpty else { out.missing = file.box.room(start) < wish.reach / 2 ? .regionEnds : .noLoop; continue }
            out.missing = nil; out.region = file.id; out.date = file.date
            out.loops = loops.map { l in
                var notes: [Note] = []
                if wish.hills == .flat, l.climbPerKm > OwnRoutes.unevenPerKm { notes.append(.notFlatter) }
                if wish.hills == .hilly, l.climbPerKm < OwnRoutes.hillsPerKm { notes.append(.notHillier) }
                if l.bigRoad >= 0.1 { notes.append(.mainRoad) }
                if wish.sport == .cycling, finder.hasSteps(l) { notes.append(.steps) }
                if near.meters > awayM { notes.append(.startAway) }
                let ground: Ground = l.firm >= 0.75 ? .firm : (l.soft >= 0.6 ? .soft : (l.firm + l.soft >= 0.7 ? .mixed : .unknown))
                return Suggestion(meters: l.meters, climbM: l.climb, seconds: metersPerSecond.map { l.meters / $0 }, ground: ground, firmShare: l.firm, softShare: l.soft,
                                  mainRoadShare: l.bigRoad, twiceShare: l.twice, notes: notes, line: finder.line(l).map(\.fix))
            }
            return out
        }
        if out.missing == nil { out.missing = .broken }
        return out
    }
}

/// The words around the loops.
public enum LoopText {
    public static let title = CatalogPhrase("loops.title", "New loops from here")
    public static let method = CatalogPhrase("loops.method", "Worked out on your phone from open map data. Where you are stays on the phone.")
    /// Always beside the loops.
    public static let care = CatalogPhrase("loops.care", "Map data can be wrong or out of date. Look out for yourself, and keep to signs and closures.")
    public static let climb = CatalogPhrase("loops.climb", "Climb")

    public static func ground(_ g: LoopRoutes.Ground) -> CatalogPhrase {
        switch g {
        case .firm: return CatalogPhrase("loops.ground.firm", "Mostly paved")
        case .soft: return CatalogPhrase("loops.ground.soft", "Mostly paths and gravel")
        case .mixed: return CatalogPhrase("loops.ground.mixed", "Paved and unpaved")
        case .unknown: return CatalogPhrase("loops.ground.unknown", "Ground partly unknown")
        }
    }

    public static func note(_ n: LoopRoutes.Note) -> CatalogPhrase {
        switch n {
        case .notFlatter: return CatalogPhrase("loops.note.notFlatter", "It does not get much flatter here.")
        case .notHillier: return CatalogPhrase("loops.note.notHillier", "It does not get much hillier here.")
        case .mainRoad: return CatalogPhrase("loops.note.mainRoad", "Partly along a main road.")
        case .steps: return CatalogPhrase("loops.note.steps", "There are steps on the way.")
        case .startAway: return CatalogPhrase("loops.note.startAway", "Starts at the nearest way, a little away from you.")
        }
    }

    public static func missing(_ m: LoopRoutes.Missing, _ sport: LoopWish.Sport) -> CatalogPhrase {
        switch m {
        case .noSession: return CatalogPhrase("ownRoutes.missing.noSession", "Today's plan has no run or ride that needs a route.")
        case .noPace: return CatalogPhrase("loops.missing.noPace", "Your pace is not known yet. Choose a distance instead of a time.")
        case .length:
            let r = LoopWish.range(sport)
            return CatalogPhrase("loops.missing.length", "Loops can be %lld to %lld km long for this sport.", [.int(Int(r.lowerBound / 1_000)), .int(Int(r.upperBound / 1_000))])
        case .noRegion: return CatalogPhrase("loops.missing.noRegion", "There is no map data for this place on your phone yet.")
        case .broken: return CatalogPhrase("loops.missing.broken", "The map data for this place cannot be read. Load the region again.")
        case .noWays: return CatalogPhrase("loops.missing.noWays", "The map data has no way for this sport close to you.")
        case .noLoop: return CatalogPhrase("loops.missing.noLoop", "No good loop of this length was found here. Try another distance or another start.")
        case .regionEnds: return CatalogPhrase("loops.missing.regionEnds", "The map data ends close by. Load the region next to it, or start somewhere else.")
        }
    }

    // The choices of the page.
    public static func choice(_ g: LoopWish.Ground) -> CatalogPhrase {
        switch g {
        case .any: return CatalogPhrase("loops.choice.anyGround", "Any ground")
        case .firm: return CatalogPhrase("loops.choice.firm", "Paved")
        case .soft: return CatalogPhrase("loops.choice.soft", "Paths and gravel")
        }
    }
    public static func choice(_ h: LoopWish.Hills) -> CatalogPhrase {
        switch h {
        case .any: return CatalogPhrase("loops.choice.anyHills", "Flat or hilly")
        case .flat: return CatalogPhrase("loops.choice.flat", "As flat as possible")
        case .hilly: return CatalogPhrase("loops.choice.hilly", "Hilly")
        }
    }
}
