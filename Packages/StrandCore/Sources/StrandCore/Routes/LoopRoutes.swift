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
        /// The time was up before anything good was found. Not a word about the area.
        case notFinished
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
        case mainRoad, steps, closedAtTimes
        case startAway
        /// Only with `Search.looser`: it would not have been shown without. `repeats` when a part comes twice or right beside itself.
        case fitsLess, repeats
    }
    public enum Terrain: String, Codable, CaseIterable, Sendable { case flat, rolling, hilly }

    /// What the page can offer when there is no loop, or when there was no time to look for more. Each is one more `read` with that switch.
    public enum Offer: String, Codable, CaseIterable, Sendable { case longer, looser }
    public struct Search: Equatable, Sendable {
        /// Look five times as long.
        public var longer: Bool
        /// Show loops that fit less well too.
        public var looser: Bool
        public init(longer: Bool = false, looser: Bool = false) { self.longer = longer; self.looser = looser }
        var seconds: Double { longer ? 5 * patience : patience }
    }

    public struct Suggestion: Codable, Equatable, Sendable {
        public var meters: Double
        /// The climb the loop has, rounded (`about`) and always shown, with `terrain` beside it. The exact sum is not handed out: on flat land it changes by half
        /// with the way heights are smoothed and counted.
        public var climbAboutM: Int
        public var terrain: Terrain
        /// At the wearer's own pace for this session, in whole minutes; nil when it is not known.
        public var seconds: Double?
        public var ground: Ground
        public var firmShare: Double, softShare: Double, mainRoadShare: Double
        /// The share that is run or ridden a second time.
        public var twiceShare: Double
        public var notes: [Note]
        public var line: [RouteFix]
        /// The share over ground the wearer has been on. nil without recorded ways of this sport.
        public var knownShare: Double?
    }

    public struct Result: Codable, Equatable, Sendable {
        public var wish: LoopWish?
        public var loops: [Suggestion] = []
        public var missing: Missing?
        /// Without a loop: what the wearer's own recorded ways give for the same wish. nil when there are loops, or no wish that can be looked for.
        public var own: Own?
        public var offers: [Offer] = []
        /// The search ran out of time. With `loops`, there may be better ones.
        public var isUnfinished = false
        /// Regions on the phone that cannot be read, by id. They may or may not hold this place.
        public var brokenRegions: [String] = []
        /// How long loops can be, metres, with `length`.
        public var shortestM: Double?, longestM: Double?
        /// The region that was used and the day of its map data.
        public var region: String?, date: String?
        public init(wish: LoopWish? = nil, missing: Missing? = nil) { self.wish = wish; self.missing = missing }
    }

    /// Own ways instead of loops: whole ones that fit, and the beginning of others there and back.
    public struct Own: Codable, Equatable, Sendable {
        public var routes: [OwnRoutes.Suggestion]
        public var turned: [OwnRoutes.Turned]
        /// Set when there are neither.
        public var missing: OwnRoutes.Missing?
        public var isEmpty: Bool { routes.isEmpty && turned.isEmpty }
    }

    static func own(_ way: SessionWay, past: [OwnRoutes.Past], near: RouteFix, today: String) -> Own {
        let fit = OwnRoutes.suggest(way, past: past, near: near, today: today)
        // Hills cannot be promised on a part of a way.
        let turned = way.kind == .hills ? [] : OwnRoutes.turned(way, past: past, near: near, count: OwnRoutes.most - fit.suggestions.count)
        return Own(routes: fit.suggestions, turned: turned, missing: fit.suggestions.isEmpty && turned.isEmpty ? fit.missing : nil)
    }

    /// Assumptions: the seconds a search may take, and the metres to the first way that are not worth a word.
    static let patience = 6.0, awayM = 80.0, farM = 400.0

    public static func read(_ ask: Ask, from start: RouteFix, search: Search = Search(), folder: URL, store: WhoopStore, now: Int, timeZone: TimeZone) async throws -> Result {
        // Whether the session needs a way at all does not hang on the pace.
        guard let any = ask.way(easy: 1), any.meters != nil else { return Result(missing: .noSession) }
        let (past, easy) = try await RouteSuggestions.past(ask.family, store: store, now: now, timeZone: timeZone)
        guard let way = ask.way(easy: easy), let wish = ask.wish(way) else { return Result(missing: .noPace) }
        // An easy or long day may go uphill, but the gentlest way comes first. Who chose for themselves gets the best loop first.
        var gentlest = wish.hills == .any
        if case .own = ask { gentlest = false }
        let speed = way.seconds.flatMap { s in way.meters.map { $0 / s } }, first = gentlest, today = WallClock.reading(now, timeZone: timeZone).day
        // The search takes up to seconds: never on the thread that draws.
        return await Task.detached(priority: .userInitiated) {
            var out = find(wish, from: start, search: search, folder: folder, metersPerSecond: speed, gentlestFirst: first)
            for i in out.loops.indices { out.loops[i].knownShare = OwnRoutes.known(out.loops[i].line, past: past) }
            if out.loops.isEmpty { out.own = own(way, past: past, near: start, today: today) }
            return out
        }.value
    }

    static func find(_ wish: LoopWish, from start: RouteFix, search: Search = Search(), folder: URL, metersPerSecond: Double?, gentlestFirst: Bool = false, seconds: Double? = nil) -> Result {
        var out = Result(wish: wish)
        let range = LoopWish.range(wish.sport)
        guard range.contains(wish.meters) else { out.missing = .length; out.shortestM = range.lowerBound; out.longestM = range.upperBound; return out }
        let (files, broken) = RouteRegions.holding(start, folder: folder)
        out.brokenRegions = broken
        let from = WayPoint(start.lat, start.lon), end = Date().addingTimeInterval(seconds ?? search.seconds)
        // Regions overlap at their edges: the next one may know what the first does not. Of several reasons the one that says most stays.
        var reason = Missing.noRegion
        func missing(_ m: Missing) {
            let order: [Missing] = [.noRegion, .broken, .noWays, .noLoop, .regionEnds, .notFinished]
            if order.firstIndex(of: m)! > order.firstIndex(of: reason)! { reason = m }
        }
        for (i, file) in files.enumerated() {
            // Each region gets its share of the time, so that a slow first one leaves some for the next.
            let until = Date().addingTimeInterval(end.timeIntervalSinceNow / Double(files.count - i))
            let region: WayRegion
            do { region = try file.region(around: from, reach: wish.reach) } catch { out.brokenRegions.append(file.id); missing(.broken); continue }
            let finder = LoopFinder(region, sport: wish.sport)
            guard let near = finder.nearest(from), near.meters <= farM else { missing(.noWays); continue }
            var loops = finder.loops(from: from, wish, looser: search.looser, until: until)
            if finder.wasStopped { out.isUnfinished = true }
            guard !loops.isEmpty else { missing(finder.wasStopped ? .notFinished : (file.box.room(start) < wish.reach / 2 ? .regionEnds : .noLoop)); continue }
            if gentlestFirst { loops.sort { $0.climbPerKm < $1.climbPerKm } }
            out.isUnfinished = finder.wasStopped
            out.region = file.id; out.date = file.date
            out.loops = loops.map { l in
                let terrain = terrain(l.climbPerKm)
                var notes: [Note] = []
                if !l.isWorthShowing(wish) { notes.append(.fitsLess) }
                if l.twice > 0.15 || l.beside > 0.2 { notes.append(.repeats) }
                if wish.hills == .flat, terrain == .hilly { notes.append(.notFlatter) }
                if wish.hills == .hilly, terrain != .hilly { notes.append(.notHillier) }
                if l.bigRoad >= 0.1 { notes.append(.mainRoad) }
                if wish.sport == .cycling, finder.hasSteps(l) { notes.append(.steps) }
                if finder.isClosedAtTimes(l) { notes.append(.closedAtTimes) }
                if near.meters > awayM { notes.append(.startAway) }
                let ground: Ground = l.firm >= 0.75 ? .firm : (l.soft >= 0.6 ? .soft : (l.firm + l.soft >= 0.7 ? .mixed : .unknown))
                return Suggestion(meters: l.meters, climbAboutM: about(l.climb), terrain: terrain, seconds: metersPerSecond.map { (l.meters / $0 / 60).rounded() * 60 }, ground: ground,
                                  firmShare: l.firm, softShare: l.soft, mainRoadShare: l.bigRoad, twiceShare: l.twice, notes: notes, line: finder.line(l).map(\.fix))
            }
            break
        }
        if out.loops.isEmpty { out.missing = reason }
        if out.isUnfinished, !search.longer { out.offers.append(.longer) }
        if let m = out.missing, [.notFinished, .noLoop, .regionEnds].contains(m), !search.looser { out.offers.append(.looser) }
        return out
    }

    /// To ten metres, from 200 on to fifty.
    static func about(_ climb: Double) -> Int { let step = climb < 200 ? 10.0 : 50; return Int((climb / step).rounded() * step) }
    /// The same limits as for recorded ways (`OwnRoutes`): what is flat enough for a steady pace, and what is too much for one.
    static func terrain(_ climbPerKm: Double) -> Terrain { climbPerKm <= OwnRoutes.flatPerKm ? .flat : (climbPerKm < OwnRoutes.unevenPerKm ? .rolling : .hilly) }
}

/// The words around the loops.
public enum LoopText {
    public static let title = CatalogPhrase("loops.title", "New loops from here")
    public static let method = CatalogPhrase("loops.method", "Worked out on your phone from open map data. Where you are stays on the phone.")
    /// Always beside the loops.
    public static let care = CatalogPhrase("loops.care", "Map data can be wrong or out of date. Look out for yourself, and keep to signs and closures.")
    /// The climb of a loop, never without "about".
    public static func climb(_ s: LoopRoutes.Suggestion) -> CatalogPhrase {
        s.climbAboutM == 0 ? CatalogPhrase("loops.climb.none", "Hardly any climb") : CatalogPhrase("loops.climb.about", "About %lld m of climb", [.int(s.climbAboutM)])
    }
    /// Once under the loops.
    public static let climbMethod = CatalogPhrase("loops.climb.method", "The climb is worked out from map data and is only approximate.")
    public static func terrain(_ t: LoopRoutes.Terrain) -> CatalogPhrase {
        switch t {
        case .flat: return CatalogPhrase("loops.terrain.flat", "Flat")
        case .rolling: return CatalogPhrase("loops.terrain.rolling", "Rolling")
        case .hilly: return CatalogPhrase("loops.terrain.hilly", "Hilly")
        }
    }
    /// How much of a loop the wearer knows, to ten percent.
    public static func known(_ share: Double) -> CatalogPhrase {
        let tens = Int((share * 10).rounded()) * 10
        switch tens {
        case ...0: return CatalogPhrase("loops.known.none", "All new to you")
        case 100...: return CatalogPhrase("loops.known.all", "All known to you")
        default: return CatalogPhrase("loops.known.about", "About %lld %% known to you", [.int(tens)])
        }
    }
    public static let turnsAfter = CatalogPhrase("loops.turned.after", "Turn around after")
    public static let turned = CatalogPhrase("loops.turned.why", "The beginning of a route you recorded, there and back.")
    /// Above own routes that stand in for loops.
    public static let ownInstead = CatalogPhrase("loops.own.instead", "These come from routes you recorded.")
    /// The card while no map data is on the phone.
    public static let wishTitle = CatalogPhrase("loops.wish.title", "A route by distance or time")
    public static let wishMethod = CatalogPhrase("loops.wish.method", "Looked for among the routes you recorded near here. Where you are stays on the phone.")
    public static let wishFind = CatalogPhrase("loops.wish.find", "Find routes from here")
    /// Why the own routes give nothing. `forToday` when a session of the plan asked.
    public static func missingOwn(_ m: OwnRoutes.Missing, forToday: Bool) -> CatalogPhrase {
        if m == .noneThisLong, !forToday { return CatalogPhrase("loops.own.noneThisLong", "None of your recorded routes here is long enough for this or about this long.") }
        return RouteSuggestionText.missing(m)
    }
    /// Beside loops when the time was up.
    public static let unfinished = CatalogPhrase("loops.unfinished", "The search was not finished. There may be better loops.")
    public static func offer(_ o: LoopRoutes.Offer) -> CatalogPhrase {
        switch o {
        case .longer: return CatalogPhrase("loops.offer.longer", "Keep looking")
        case .looser: return CatalogPhrase("loops.offer.looser", "Show loops that fit less well")
        }
    }
    /// For each of `brokenRegions`, with its name from the list of regions when that is at hand.
    public static func broken(_ name: String) -> CatalogPhrase { CatalogPhrase("loops.brokenRegion", "The map data of %@ cannot be read. Load that region again.", [.text(name)]) }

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
        case .closedAtTimes: return CatalogPhrase("loops.note.closedAtTimes", "Part of the way is closed at certain times. Look at the signs.")
        case .fitsLess: return CatalogPhrase("loops.note.fitsLess", "Fits your wish less well.")
        case .repeats: return CatalogPhrase("loops.note.repeats", "Part of the way comes twice, or runs right beside itself.")
        case .startAway: return CatalogPhrase("loops.note.startAway", "Starts at the nearest way, a little away from you.")
        }
    }

    /// `longer` when the search already had the longer time.
    public static func missing(_ m: LoopRoutes.Missing, _ sport: LoopWish.Sport, longer: Bool = false) -> CatalogPhrase {
        switch m {
        case .notFinished:
            return longer ? CatalogPhrase("loops.missing.notFinishedLonger", "The search was not finished this time either. Try a shorter loop.")
                : CatalogPhrase("loops.missing.notFinished", "The search was not finished in time. There may still be a good loop here.")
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
