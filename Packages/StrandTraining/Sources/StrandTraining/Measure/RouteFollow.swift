import Foundation

// MARK: - Following a route (running package, science.md topic 52)
//
// From a stream of positions and a route: on the way or off it, how far is left, the wrong direction, the finish. A pure
// state machine; it names no turns and draws nothing. The phone feeds it every position and speaks or shakes when `step`
// returns an event.
//
// Two things make this harder than "distance to the line". Satellites wander, so one bad position must never alarm: being
// off counts only when several positions over a while agree, further away than the phone itself says it may be wrong. And a
// route crosses itself, runs back over its own way or goes round in laps, so the nearest point of the line is often the
// wrong one: progress is looked for near where the runner was last, and only after being off is the whole line open again.
//
// Analysis migration required: no. Nothing here is stored.

public struct RouteToFollow: Equatable, Sendable {
    public let fixes: [RouteFix]
    /// Metres from the start to each point.
    public let along: [Double]
    public var meters: Double { along.last ?? 0 }
    /// Start and finish are the same place.
    public let isLoop: Bool

    /// nil for a line too short to follow or with points that are none.
    public init?(_ line: [RouteFix]) {
        var kept: [RouteFix] = []
        for f in line where RouteTrack.isValid(f) {
            if let last = kept.last, RouteMatch.distance(last, f) < 1 { continue }
            kept.append(f)
        }
        guard kept.count >= 2 else { return nil }
        var sum = 0.0
        let along = kept.indices.map { i -> Double in
            if i > 0 { sum += RouteMatch.distance(kept[i - 1], kept[i]) }
            return sum
        }
        guard sum >= 200 else { return nil }
        fixes = kept; self.along = along
        isLoop = RouteMatch.distance(kept[0], kept[kept.count - 1]) <= 40
    }

    /// The same way from the finish to the start.
    public var reversed: RouteToFollow { RouteToFollow(fixes.reversed()) ?? self }

    /// The nearest place on the line between two distances from the start. With `expected`, a place further along or back
    /// costs `pull` metres a metre: where the way lies double, the runner is where they were heading.
    func nearest(_ p: RouteFix, from: Double, to: Double, expected: Double? = nil, pull: Double = 0.15) -> (off: Double, at: Double)? {
        guard from <= to, let first = RouteTrack.firstIndex(in: along, atLeast: from) else { return nil }
        var best: (off: Double, at: Double)?, least = Double.infinity
        var i = max(1, first)
        while i < fixes.count, along[i - 1] <= to {
            let o = RouteMatch.offset(p, fromSegment: fixes[i - 1], fixes[i])
            let length = along[i] - along[i - 1]
            var at = along[i - 1] + o.at * length, off = o.off
            if at < from || at > to {
                // The foot lies outside the part asked for: its edge is the nearest place inside.
                at = min(to, max(from, at))
                off = RouteMatch.distance(p, point(at: at))
            }
            let cost = off + (expected.map { pull * abs($0 - at) } ?? 0)
            if cost < least { least = cost; best = (off, at) }
            i += 1
        }
        return best
    }

    /// Every separate place of the way about as close as the closest: a street run twice, a crossing, another lap.
    func places(_ p: RouteFix, from start: Double = 0, within limit: Double) -> [Double] {
        var out: [(off: Double, at: Double)] = [], from = start
        while from < meters {
            let to = min(meters, from + 100)
            if let hit = nearest(p, from: from, to: to), hit.off <= limit { out.append(hit) }
            from = to
        }
        guard let closest = out.map(\.off).min() else { return [] }
        return out.filter { $0.off <= closest + 12 }.map(\.at)
    }

    /// The direction of the way at a distance, degrees from north.
    func heading(at meters: Double) -> Double {
        let a = point(at: max(0, meters - 10)), b = point(at: min(self.meters, meters + 10))
        return RouteMatch.heading(a, b)
    }

    func point(at meters: Double) -> RouteFix {
        guard let j = RouteTrack.firstIndex(in: along, atLeast: meters), j > 0 else { return meters <= 0 ? fixes[0] : fixes[fixes.count - 1] }
        let span = along[j] - along[j - 1], t = span > 0 ? min(1, max(0, (meters - along[j - 1]) / span)) : 0
        let a = fixes[j - 1], b = fixes[j]
        return RouteFix(lat: a.lat + (b.lat - a.lat) * t, lon: a.lon + (b.lon - a.lon) * t)
    }
}

public struct RouteFollower: Equatable, Sendable {
    public enum State: String, Codable, CaseIterable, Sendable {
        /// Not at the route yet.
        case toStart
        case on
        case off
        /// On the line, but running it backwards.
        case wrongWay
        case finished
        /// No usable position for a while: nothing is claimed.
        case noSignal
    }

    public enum Event: Equatable, Sendable {
        case started
        /// `meters` is the distance to the way.
        case leftRoute(meters: Double)
        case backOnRoute
        case wrongWay
        case rightWay
        case finished
        case signalLost
        case signalBack
    }

    public struct Reading: Equatable, Sendable, Codable {
        public var state: State
        /// Metres along the route; nil before the start.
        public var doneM: Double?
        /// Metres left along the route from the last known place on it.
        public var leftM: Double
        /// Distance to the way while off it or before its start.
        public var offM: Double?
        /// The nearest place of the way, to point an arrow at; nil while on it.
        public var backTo: RouteFix?
        /// Metres of the way left out by short cuts or by joining it later.
        public var skippedM: Double
        /// Where `backTo` lies as seen in the direction of moving: 0 straight ahead, 90 to the right, -90 to the left. nil until the
        /// runner has moved a little, because a phone in a pocket does not know where its wearer looks.
        public var turn: Double? = nil
    }

    // Assumptions, set by the made-up noisy tracks in `RouteFollowerTests`.
    /// Off the way counts from here, or from twice what the phone says it may be wrong, up to `farOffM`.
    public static let offM = 35.0
    static let farOffM = 90.0
    /// Back on it only when clearly closer again, so that the edge does not flicker.
    static let onM = 22.0
    /// So long and so many positions in a row have to agree. Far away it goes faster.
    static let offSeconds = 12.0, offFixes = 4, farSeconds = 6.0
    static let onSeconds = 4.0, onFixes = 2
    /// Metres run backwards along the line, over at least so long, before it is called the wrong way.
    static let wrongM = 60.0, wrongSeconds = 15.0
    /// A worse position is not read at all; without a better one for so long nothing is claimed any more.
    static let maxAccuracyM = 50.0, silentSeconds = 25.0
    /// How far ahead of and behind the last place the way is looked for.
    static let ahead = 120.0, behind = 60.0
    static let finishM = 35.0

    public let route: RouteToFollow
    public private(set) var state = State.toStart
    /// Metres along the route.
    public private(set) var done: Double?
    private var last: TimedFix?
    private var off: Double?
    private var nearest: RouteFix?
    private var before = State.toStart
    /// Since when and how often the positions say otherwise than the state.
    private var since: Double?
    private var count = 0
    /// The furthest place reached and the start of a way back.
    private var highest: Double?
    private var turnedAt: Double?
    private var turnedFix: RouteFix?
    private var lowest: Double?
    private var skipped = 0.0
    /// Where the way was left, and the position before this one.
    private var offFrom: RouteFix?
    private var previous: RouteFix?
    /// The direction of moving over the last steps of `courseM`, degrees from north, and where the running step began.
    private var course: Double?
    private var courseFrom: RouteFix?
    static let courseM = 15.0

    public init(_ route: RouteToFollow) { self.route = route }

    public var reading: Reading {
        let isAway = state == .off || state == .toStart
        return Reading(state: state, doneM: done, leftM: max(0, route.meters - (done ?? 0)), offM: isAway ? off : nil,
                       backTo: isAway ? nearest : nil, skippedM: skipped, turn: isAway ? turn : nil)
    }

    private var turn: Double? {
        guard let nearest, let here = last?.fix, let course else { return nil }
        let t = (RouteMatch.heading(here, nearest) - course).truncatingRemainder(dividingBy: 360)
        return t > 180 ? t - 360 : t <= -180 ? t + 360 : t
    }

    private mutating func move(over fix: RouteFix) {
        guard let from = courseFrom else { courseFrom = fix; return }
        guard RouteMatch.distance(from, fix) >= Self.courseM else { return }
        course = RouteMatch.heading(from, fix)
        courseFrom = fix
    }

    /// Time passes without a position, for a phone that hears nothing.
    public mutating func tick(now: Double) -> Event? {
        guard let last, state != .noSignal, state != .finished, now - last.ts > Self.silentSeconds else { return nil }
        before = state
        state = .noSignal
        clearDoubt()
        return .signalLost
    }

    /// Reads one position. At most one event each; the states never jump back and forth within seconds.
    public mutating func step(_ fix: TimedFix) -> Event? {
        guard state != .finished, RouteTrack.isValid(fix.fix), fix.ts.isFinite, last.map({ fix.ts > $0.ts }) ?? true else { return nil }
        if let a = fix.accuracyM, !(0...Self.maxAccuracyM).contains(a) { return tick(now: fix.ts) }
        let gap = last.map { fix.ts - $0.ts } ?? 0
        // Faster than anybody runs or rides here: a jump, unless the next positions agree with it.
        if let l = last, gap > 0, gap <= Self.silentSeconds, RouteMatch.distance(l.fix, fix.fix) / gap > 30 { return nil }
        previous = last?.fix
        last = fix
        move(over: fix.fix)
        var event: Event?
        if state == .noSignal {
            state = before == .wrongWay ? .on : before
            event = .signalBack
        }
        let limit = min(Self.farOffM, max(Self.offM, 2 * (fix.accuracyM ?? 0)))
        return follow(fix, gap: gap, limit: limit) ?? event
    }

    private mutating func follow(_ fix: TimedFix, gap: Double, limit: Double) -> Event? {
        switch state {
        case .toStart: return seekStart(fix, limit: limit)
        case .off: return seekBack(fix, limit: limit)
        case .on, .wrongWay: return stay(fix, gap: gap, limit: limit)
        case .finished, .noSignal: return nil
        }
    }

    /// The start, or any later place of the way for somebody who joins it on the road. Near the start the start wins: on a
    /// loop the finish is just as close.
    private mutating func seekStart(_ fix: TimedFix, limit: Double) -> Event? {
        let early = route.nearest(fix.fix, from: 0, to: min(route.meters, 300))
        guard let hit = early.flatMap({ $0.off <= limit ? $0 : nil }) ?? route.nearest(fix.fix, from: 0, to: route.meters) else { return nil }
        off = hit.off; nearest = route.point(at: hit.at)
        guard hit.off <= Self.onM else { clearDoubt(); return nil }
        guard agree(fix.ts, seconds: Self.onSeconds, fixes: Self.onFixes) else { return nil }
        let place = hit.at <= 300 ? hit.at : route.places(fix.fix, within: Self.onM).min() ?? hit.at
        if place > 100 { skipped += place }
        begin(at: place)
        return .started
    }

    private mutating func stay(_ fix: TimedFix, gap: Double, limit: Double) -> Event? {
        let at = done ?? 0
        let moved = min(60, previous.map { RouteMatch.distance($0, fix.fix) } ?? 0)
        // After a gap the runner may be further on.
        let reach = Self.ahead + 8 * min(gap, 120)
        let from = max(0, at - Self.behind - (state == .wrongWay ? reach : 0)), to = min(route.meters, at + reach)
        guard let hit = route.nearest(fix.fix, from: from, to: to, expected: turnedAt == nil && state == .on ? at + moved : at) else { return nil }
        guard hit.off <= limit else {
            off = hit.off; nearest = route.point(at: hit.at)
            let far = hit.off > Self.farOffM
            guard agree(fix.ts, seconds: far ? Self.farSeconds : Self.offSeconds, fixes: Self.offFixes) else { return nil }
            state = .off
            offFrom = fix.fix
            clearDoubt()
            return .leftRoute(meters: hit.off)
        }
        clearDoubt()
        off = nil; nearest = nil
        return move(to: hit.at, fix: fix)
    }

    /// Moves along the line and looks at the direction.
    private mutating func move(to at: Double, fix: TimedFix) -> Event? {
        let top = max(highest ?? at, at)
        if state == .on {
            if at >= top - 5 { highest = top; turnedAt = nil; turnedFix = nil; done = at } else {
                if turnedAt == nil { turnedAt = fix.ts; turnedFix = fix.fix }
                done = at
                if top - at >= Self.wrongM, fix.ts - (turnedAt ?? fix.ts) >= Self.wrongSeconds {
                    // Turned round early on a way that comes back here: that is the way back, not the wrong one.
                    if let turnedFix, RouteMatch.distance(turnedFix, fix.fix) >= 25 {
                        let way = RouteMatch.heading(turnedFix, fix.fix)
                        if let later = route.places(fix.fix, from: top, within: Self.onM)
                            .first(where: { RouteMatch.turn(way, route.heading(at: $0)) <= 60 }) {
                            skipped += later - top
                            begin(at: later)
                            return nil
                        }
                    }
                    state = .wrongWay
                    lowest = at
                    return .wrongWay
                }
            }
        } else {
            done = at
            lowest = min(lowest ?? at, at)
            if at - (lowest ?? at) >= Self.wrongM / 2 {
                state = .on
                highest = at; turnedAt = nil; lowest = nil
                return .rightWay
            }
        }
        // The finish counts only at its end of the line, so a loop does not end where it begins.
        if state == .on, route.meters - at <= Self.finishM {
            done = route.meters
            state = .finished
            return .finished
        }
        return nil
    }

    /// Back on the way: a little behind the place it was left, or anywhere further on for who took a short cut. Where the way
    /// passes twice, the place closest to the one left wins.
    private mutating func seekBack(_ fix: TimedFix, limit: Double) -> Event? {
        let at = done ?? 0
        guard let any = route.nearest(fix.fix, from: 0, to: route.meters) else { return nil }
        off = any.off; nearest = route.point(at: any.at)
        guard any.off <= Self.onM + max(0, (limit - Self.offM) / 2) else { clearDoubt(); return nil }
        guard agree(fix.ts, seconds: Self.onSeconds, fixes: Self.onFixes) else { return nil }
        // Forward costs less than back: who was off usually comes back further on.
        func cost(_ x: Double) -> Double { x >= at - 30 ? x - at : 2 * (at - x) + 200 }
        let place = route.places(fix.fix, within: any.off).min { cost($0) < cost($1) } ?? any.at
        let gone = offFrom.map { RouteMatch.distance($0, fix.fix) } ?? 0
        if place - at > gone + 100 { skipped += place - at - gone }
        begin(at: place)
        return .backOnRoute
    }

    private mutating func begin(at place: Double) {
        state = .on
        done = place; highest = place
        turnedAt = nil; turnedFix = nil; lowest = nil; off = nil; nearest = nil; offFrom = nil
        clearDoubt()
    }

    private mutating func agree(_ ts: Double, seconds: Double, fixes: Int) -> Bool {
        if since == nil { since = ts; count = 0 }
        count += 1
        return count >= fixes && ts - (since ?? ts) >= seconds
    }

    private mutating func clearDoubt() { since = nil; count = 0 }
}
