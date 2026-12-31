import Foundation

// MARK: - Racing yourself on the same route
//
// An earlier time over a route as the seconds at each place of it, and how a time that is being run now stands against it. Both are read by the
// same follower, so a place on the route means the same for both. Standing still counts for both; a pause of the recording counts for neither.
//
// Analysis migration required: no. Nothing here is stored.

public struct RouteGhost: Codable, Equatable, Sendable {
    /// Any name the host gives it, so that it can say which day it was.
    public var id: String
    public var day: String
    /// Metres along the route, rising, and the seconds since its start there.
    public private(set) var along: [Double]
    public private(set) var seconds: [Double]
    /// The length of the route.
    public var meters: Double
    /// For the whole route, also where its first and last metres were not caught.
    public var totalS: Double { seconds(at: meters) - seconds(at: 0) }

    /// Assumptions: how much of the route may be missing at both ends and in between.
    static let edgeM = 90.0, edgeShare = 0.03
    static func edge(_ meters: Double) -> Double { max(edgeM, edgeShare * meters) }

    /// nil when the track did not take this route from its start to its end, or has no times.
    public init?(_ track: RouteTrack, on route: RouteToFollow, id: String, day: String) {
        guard track.isTimed, track.fixes.count >= 2 else { return nil }
        self.id = id; self.day = day
        along = []; seconds = []; meters = route.meters
        var follower = RouteFollower(route), clock = RouteClock()
        let cuts = Set(track.breaks)
        var part = 0
        for i in track.fixes.indices {
            if cuts.contains(i) { part += 1 }
            let f = track.fixes[i]
            let fix = TimedFix(lat: f.lat, lon: f.lon, ts: track.times[i], accuracyM: nil, segment: part)
            clock.step(fix)
            _ = follower.step(fix)
            // The follower calls the finish some metres before it: that place is not where the runner was.
            guard follower.state == .on, let at = follower.done else { continue }
            if let last = along.last, at <= last { continue }
            along.append(at); seconds.append(clock.seconds)
        }
        let room = Self.edge(route.meters)
        guard along.count >= 10, let first = along.first, let last = along.last, first <= room, route.meters - last <= room,
              follower.reading.skippedM <= room else { return nil }
        let start = seconds[0]
        seconds = seconds.map { $0 - start }
        guard (seconds.last ?? 0) > 0 else { return nil }
    }

    /// Seconds since the start of the route at a place of it.
    public func seconds(at meters: Double) -> Double {
        // Beyond what was caught at the mean speed.
        let first = along[0], last = along[along.count - 1], all = seconds[seconds.count - 1]
        let pace = all / max(1, last - first)
        guard meters > first else { return (meters - first) * pace }
        guard let j = RouteTrack.firstIndex(in: along, atLeast: meters), j > 0 else { return all + (meters - last) * pace }
        let span = along[j] - along[j - 1]
        let t = span > 0 ? (meters - along[j - 1]) / span : 1
        return seconds[j - 1] + t * (seconds[j] - seconds[j - 1])
    }

    /// The fastest of some recorded ways that took this route in this direction.
    public static func best(on route: RouteToFollow, of tracks: [(id: String, day: String, track: RouteTrack)]) -> RouteGhost? {
        let timed = tracks.filter { $0.track.isTimed }
        let same = RouteMatch.matches(route.fixes, in: timed.map(\.track.fixes))
        return same.compactMap { i in RouteGhost(timed[i].track, on: route, id: timed[i].id, day: timed[i].day) }
            .min { ($0.totalS, $1.day) < ($1.totalS, $0.day) }
    }
}

/// Seconds of a recording without its pauses: a part that ends and goes on at the same place was a pause.
struct RouteClock: Equatable, Sendable {
    private(set) var seconds = 0.0
    private var last: TimedFix?
    /// Assumption: whoever came further than this while nothing was recorded was moving.
    static let sameM = 50.0

    mutating func step(_ fix: TimedFix) {
        defer { last = fix }
        guard let l = last, fix.ts > l.ts else { return }
        if l.segment != fix.segment, RouteMatch.distance(l.fix, fix.fix) <= Self.sameM { return }
        seconds += fix.ts - l.ts
    }
}

/// How a time stands against an earlier one over the same route.
public struct RouteRace: Equatable, Sendable {
    public let ghost: RouteGhost
    /// Seconds ahead, below 0 behind; nil before the start.
    public private(set) var aheadS: Double?
    /// A piece was left out: the two are no longer the same way, and nothing is said any more.
    public private(set) var isOver = false
    /// It began near the start. Whoever joined later was only timed over a part, and that is no time for the route.
    public var isWhole: Bool { begun.map { $0.done <= RouteGhost.edge(ghost.meters) } ?? false }
    private var begun: (done: Double, clock: Double, skipped: Double)?
    private var told = 0
    /// Told at these shares of the way, and at its end.
    static let stops = [0.25, 0.5, 0.75]
    static let skipRoomM = 60.0

    public init(_ ghost: RouteGhost) { self.ghost = ghost }

    public static func == (a: RouteRace, b: RouteRace) -> Bool {
        a.ghost == b.ghost && a.aheadS == b.aheadS && a.isOver == b.isOver && a.told == b.told
    }

    /// Seconds ahead when it is time to say so, else nil.
    mutating func step(doneM: Double, skippedM: Double, clock: Double, meters: Double, isFinished: Bool) -> Double? {
        guard !isOver else { return nil }
        guard let from = begun else { begun = (doneM, clock, skippedM); return nil }
        if skippedM - from.skipped > Self.skipRoomM { isOver = true; aheadS = nil; return nil }
        // At the finish the last place before it counts, see above.
        if !isFinished {
            let own = clock - from.clock, then = ghost.seconds(at: doneM) - ghost.seconds(at: from.done)
            aheadS = then - own
        }
        let passed = isFinished ? Self.stops.count + 1 : Self.stops.filter { doneM >= $0 * meters }.count
        guard passed > told else { return nil }
        // Joined later on the way: what lies behind is no news.
        let isLate = told == 0 && !isFinished && from.done >= Self.stops[passed - 1] * meters
        told = passed
        return isLate ? nil : aheadS
    }
}
