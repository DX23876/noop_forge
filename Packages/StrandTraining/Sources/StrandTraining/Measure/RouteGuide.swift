import Foundation

// MARK: - Everything a followed route says
//
// The follower says where the wearer is, and from that alone come the next turn and the race against an earlier time. Both phones feed it every
// position and show and say what it answers.
//
// Analysis migration required: no. Nothing here is stored.

public struct RouteGuide: Equatable, Sendable {
    public enum News: Equatable, Sendable {
        case follow(RouteFollower.Event)
        case turn(RouteTurnCaller.Call)
        /// Seconds ahead of the earlier time, below 0 behind it. `isFinal` at the end of a route taken from its start.
        case race(aheadS: Double, isFinal: Bool)
    }

    public private(set) var follower: RouteFollower
    public private(set) var race: RouteRace?
    private var caller: RouteTurnCaller
    private var clock = RouteClock()
    private struct Mark: Equatable, Sendable { var done: Double, at: Double, skipped: Double }
    private var last: Mark?
    private var speed = 0.0
    /// Where the wearer was and when, a mark about every ten metres: an earlier time can come after the first positions.
    private var log: [Mark] = []

    public init(_ route: RouteToFollow, ghost: RouteGhost? = nil) {
        follower = RouteFollower(route)
        caller = RouteTurnCaller(route.turns)
        race = ghost.map { RouteRace($0) }
    }

    /// Races an earlier time from now on. What was run before counts, without a word about it.
    public mutating func begin(_ ghost: RouteGhost) {
        var r = RouteRace(ghost)
        for m in log { _ = r.step(doneM: m.done, skippedM: m.skipped, clock: m.at, meters: route.meters, isFinished: state == .finished && m == log.last) }
        race = r
    }

    public var route: RouteToFollow { follower.route }
    public var state: RouteFollower.State { follower.state }
    public var reading: RouteFollower.Reading { follower.reading }
    public var turns: [RouteTurn] { caller.turns }
    /// The turn that comes next, while on the route.
    public var next: RouteTurnCaller.Call? {
        guard state == .on, let done = follower.done else { return nil }
        return caller.next(after: done)
    }
    /// It is close enough to act on it.
    public var isTurnNear: Bool { next.map { $0.inM <= RouteTurnCaller.lead(speed) } ?? false }

    public mutating func tick(now: Double) -> [News] { follower.tick(now: now).map { [.follow($0)] } ?? [] }

    public mutating func step(_ fix: TimedFix) -> [News] {
        // The follower leaves such a position out as well.
        guard state != .finished, fix.ts.isFinite, RouteTrack.isValid(fix.fix) else { return [] }
        if fix.accuracyM.map({ (0...RouteFollower.maxAccuracyM).contains($0) }) ?? true { clock.step(fix) }
        var out: [News] = []
        if let event = follower.step(fix) { out.append(.follow(event)) }
        guard state == .on || state == .finished, let done = follower.done else { last = nil; return out }
        if let l = last, fix.ts > l.at, fix.ts - l.at <= 20 {
            let v = max(0, min(25, (done - l.done) / (fix.ts - l.at)))
            speed += 0.25 * (v - speed)
        }
        let skipped = reading.skippedM
        last = Mark(done: done, at: fix.ts, skipped: skipped)
        if log.last.map({ abs(done - $0.done) >= 10 }) ?? true || state == .finished { log.append(Mark(done: done, at: clock.seconds, skipped: skipped)) }
        if state == .on, let call = caller.step(doneM: done, metersPerSecond: speed) { out.append(.turn(call)) }
        let isFinished = state == .finished
        // Read first: `race` is being changed during the call.
        let seconds = clock.seconds, meters = route.meters
        if let ahead = race?.step(doneM: done, skippedM: skipped, clock: seconds, meters: meters, isFinished: isFinished) {
            out.append(.race(aheadS: ahead, isFinal: isFinished && race?.isWhole == true))
        }
        return out
    }
}

// MARK: - Back to the start before the end

/// The ways back to the start of a route somebody has walked part of.
public enum RouteReturn {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// The same way back.
        case sameWay
        /// A way found in the map data on the phone.
        case path
        /// Where the route comes back past this place: the part between is left out.
        case cut
    }
    public struct Option: Codable, Equatable, Sendable {
        public var kind: Kind
        public var meters: Double
        public var line: [RouteFix]
    }

    /// Why there is nothing to choose.
    public enum Nothing: String, Codable, CaseIterable, Sendable {
        /// Too near for a route to follow.
        case startIsNear
        /// On a loop: the end is nearer than the start behind.
        case goingOnIsShorter
        /// On a loop: turning round saves too little.
        case goingOnIsAboutAsShort
    }
    public struct Answer: Codable, Equatable, Sendable {
        /// The shortest first, only those clearly shorter than going on.
        public var ways: [Option]
        /// Set when there are none.
        public var nothing: Nothing?
    }

    /// Assumptions: a place of the route this close can be reached from here; a way that saves less is not worth a choice.
    static let hereM = 25.0, leastSavedM = 300.0
    /// Shorter than this nothing can be followed (`RouteToFollow`).
    static let leastM = 200.0

    /// `path` is what the map data found from here to the start.
    public static func options(_ route: RouteToFollow, doneM: Double, here: RouteFix, path: [RouteFix]? = nil) -> Answer {
        let left = max(0, route.meters - doneM)
        // On a one-way route the end is not where it began, so going on is no way back.
        let most = route.isLoop ? left - leastSavedM : Double.infinity
        var out: [Option] = [], shortest = Double.infinity
        func offer(_ kind: Kind, _ line: [RouteFix]) {
            let meters = RouteMatch.length(line)
            shortest = min(shortest, meters)
            if line.count >= 2, meters >= leastM, meters <= most { out.append(Option(kind: kind, meters: meters, line: line)) }
        }
        let been = route.part(from: 0, to: doneM)
        offer(.sameWay, [here] + been.reversed())
        if let path { offer(.path, path) }
        if route.isLoop {
            let later = route.places(here, from: min(route.meters, doneM + leastSavedM), within: hereM)
            if let at = later.last { offer(.cut, [here] + route.part(from: at, to: route.meters)) }
        }
        guard out.isEmpty else { return Answer(ways: out.sorted { $0.meters < $1.meters }, nothing: nil) }
        if route.isLoop, shortest >= left { return Answer(ways: [], nothing: .goingOnIsShorter) }
        return Answer(ways: [], nothing: shortest < leastM ? .startIsNear : .goingOnIsAboutAsShort)
    }
}

extension RouteToFollow {
    /// The way between two distances from the start.
    public func part(from: Double, to: Double) -> [RouteFix] {
        guard to > from else { return [] }
        let inside = zip(along, fixes).filter { $0.0 > from && $0.0 < to }.map(\.1)
        return [point(at: from)] + inside + [point(at: to)]
    }
}
