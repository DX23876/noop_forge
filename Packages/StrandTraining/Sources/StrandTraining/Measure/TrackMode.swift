import Foundation

// MARK: - Track mode (running package, science.md topic 55)
//
// On a running track the satellites are the worst ruler: every bend is cut or widened and a lap reads anything between 380
// and 430 metres. The track itself is measured. So laps are counted from the loop closing at the place where the run began,
// each one is as long as its lane, and the pace comes from laps. Where the signal shows no loop, a tap closes the lap.
//
// Analysis migration required: no. Nothing here is stored.

public struct TrackLane: Codable, Equatable, Hashable, Sendable {
    /// 1 is the inside.
    public var lane: Int
    /// The length of a lap in lane 1 as built, 400 m unless the wearer entered another one.
    public var lapM: Double

    public static let lanes = 1...8
    public init(lane: Int = 1, lapM: Double = 400) {
        self.lane = min(Self.lanes.upperBound, max(1, lane)); self.lapM = min(1_000, max(150, lapM))
    }

    /// The true length of a lap. A standard track has straights of 84.39 m and an inner bend of 36.50 m; lane 1 is measured
    /// 30 cm outside its kerb, the others 20 cm outside their line, and a lane is 1.22 m wide (World Athletics, track
    /// marking plan). On a track of another length the bends are taken to grow by the same lanes.
    public var meters: Double {
        lane == 1 ? lapM : lapM + 2 * .pi * (1.22 * Double(lane - 1) - 0.10)
    }
}

public struct TrackLaps: Equatable, Sendable {
    public struct Lap: Codable, Equatable, Sendable {
        public enum How: String, Codable, CaseIterable, Sendable {
            case loop, tap
            /// The loop closed after about two laps: one closing was missed, both get the mean time.
            case halved
        }
        public var number: Int
        public var startTs: Double
        public var endTs: Double
        public var meters: Double
        public var how: How
        public var seconds: Double { endTs - startTs }
        public var secondsPerKm: Double { seconds / meters * 1_000 }
    }

    public enum State: String, Codable, CaseIterable, Sendable {
        /// Waiting for a usable position or a first tap.
        case waiting
        case counting
        /// The way does not come back to where it began: only taps count from here, until it does.
        case tapOnly
    }

    public enum Event: Equatable, Sendable {
        case lap(Lap)
        /// Say once that the signal shows no loop and laps are to be tapped.
        case noLoop
    }

    // Assumptions, set by the made-up tracks in `TrackLapsTests`.
    /// How near the start line the runner must pass, and how far away they must have been.
    static let nearM = 25.0, awayShare = 0.15
    /// How long a lap may read by satellite, as a share of its true length.
    static let lapShare = 0.80...1.30, doubleShare = 1.70...2.45
    static let lostShare = 1.6
    /// A tap this close to a counted lap corrects its time and counts nothing.
    static let sameLapShare = 0.35
    static let maxAccuracyM = 25.0

    public private(set) var lane: TrackLane
    public private(set) var state = State.waiting
    public private(set) var laps: [Lap] = []
    private var start: Double?
    private var line: RouteFix?
    /// Direction of running over the line, degrees; known once the runner is 25 m away.
    private var heading: Double?
    private var last: TimedFix?
    private var run = 0.0
    /// Where `run` was last counted to: a position jitters by metres every second, so the way is measured in steps of 10 m.
    private var anchor: RouteFix?
    static let strideM = 10.0
    static let gapS = 5.0
    private var away = false
    private var side: Double?
    private var saidNoLoop = false

    public init(_ lane: TrackLane) { self.lane = lane }

    /// Metres run: whole laps at their true length and the part since then as the satellites have it, never more than a lap.
    public var meters: Double {
        laps.reduce(0) { $0 + $1.meters } + (state == .tapOnly ? 0 : min(lane.meters * 0.99, run * correction))
    }

    /// True length over satellite length of the laps closed so far.
    private var satellites: [Double] = []
    private var correction: Double { satellites.isEmpty ? 1 : lane.meters / (satellites.reduce(0, +) / Double(satellites.count)) }

    /// The pace of the last lap; the mean of the last three is steadier (`lastPace(3)`).
    public func lastPace(_ n: Int = 1) -> Double? {
        let l = laps.suffix(max(1, n))
        let m = l.reduce(0) { $0 + $1.meters }
        return m > 0 ? l.reduce(0) { $0 + $1.seconds } / m * 1_000 : nil
    }

    /// The runner starts: the clock of the first lap. Without this the first usable position starts it.
    public mutating func begin(at ts: Double) { if start == nil { start = ts; if state == .waiting { state = .counting } } }

    /// The runner goes to another lane: counting begins again from here, with the length of that lane. The laps before it stay as
    /// they are; the part of a lap run so far belongs to neither lane and is dropped.
    public mutating func change(to lane: TrackLane, at ts: Double) {
        guard ts.isFinite, lane != self.lane else { return }
        self.lane = lane
        line = nil; heading = nil; side = nil; last = nil; anchor = nil
        satellites = []; saidNoLoop = false
        run = 0; away = false
        if start != nil { start = ts; state = .counting }
    }

    public mutating func step(_ f: TimedFix) -> Event? {
        guard RouteTrack.isValid(f.fix), f.ts.isFinite, f.accuracyM.map({ (0...Self.maxAccuracyM).contains($0) }) ?? true,
              last.map({ f.ts > $0.ts }) ?? true else { return nil }
        guard let line else {
            line = f.fix; last = f; anchor = f.fix
            begin(at: f.ts)
            return nil
        }
        let before = last ?? f
        let moved = RouteMatch.distance(before.fix, f.fix)
        guard moved / max(0.5, f.ts - before.ts) < 12 else { last = f; anchor = f.fix; return nil }
        last = f
        let gap = f.ts - before.ts
        if gap > Self.gapS, let from = start, before.ts > from {
            // Without a signal for a while the straight line between two places is no lap: the time at the pace so far is.
            run += max(moved, gap * run / (before.ts - from))
            anchor = f.fix
        }
        let on = RouteMatch.distance(anchor ?? f.fix, f.fix)
        if on >= Self.strideM { run += on; anchor = f.fix }
        let off = RouteMatch.distance(line, f.fix)
        if off >= lane.meters * Self.awayShare { away = true }
        if heading == nil, off >= 25 { heading = RouteMatch.heading(line, f.fix) }
        guard let heading else { return nil }
        let past = Self.beyond(line, f.fix, heading)
        defer { side = past }
        // The line is crossed in the direction of running, near its place.
        if away, let was = side, was < 0, past >= 0, off <= Self.nearM + moved {
            let share = (run + min(on, Self.strideM)) / lane.meters, at = before.ts + (f.ts - before.ts) * (was / (was - past))
            if Self.lapShare.contains(share) { return closed(at: at, laps: 1) }
            if Self.doubleShare.contains(share) { return closed(at: at, laps: 2) }
            if share > Self.doubleShare.upperBound { restart(at: at) }
        }
        if run > lane.meters * Self.lostShare * (laps.isEmpty ? 1 : 1.6), !saidNoLoop {
            saidNoLoop = true
            state = .tapOnly
            return .noLoop
        }
        return nil
    }

    /// The wearer closes a lap by hand.
    public mutating func tap(at ts: Double) -> Event? {
        guard ts.isFinite else { return nil }
        guard let from = start else { begin(at: ts); return nil }
        // Just before or after the loop closed by itself: the finger is the better clock, the lap is the same.
        if let l = laps.last, l.how != .tap, isRunningSince(l), ts - l.endTs < Self.sameLapShare * l.seconds, ts > l.startTs {
            laps[laps.count - 1].endTs = ts
            laps[laps.count - 1].how = .tap
            start = ts
            return .lap(laps[laps.count - 1])
        }
        guard ts - from >= lane.meters / 10 else { return nil }
        return add(end: ts, count: 1, how: .tap)
    }

    /// The runner stops. A lap that ends on the line and not a few steps behind it is a whole one.
    public mutating func finish(at ts: Double) -> Event? {
        guard state == .counting, away, let line, let last, RouteMatch.distance(line, last.fix) <= Self.nearM,
              (0.93...1.10).contains(run * correction / lane.meters) else { return nil }
        return closed(at: ts, laps: 1)
    }

    /// Takes the last lap back; its time belongs to the running one again.
    public mutating func undo() {
        guard let l = laps.last, isRunningSince(l) else { return }
        laps.removeLast()
        start = l.startTs
    }

    /// The running lap began where this one ended, and not at a change of the lane.
    private func isRunningSince(_ l: Lap) -> Bool { start.map { abs($0 - l.endTs) < 0.01 } ?? false }

    private mutating func closed(at ts: Double, laps count: Int) -> Event? {
        // A tap has closed this lap already: a loop closing shortly after it is the same one.
        if let l = laps.last, l.how == .tap, ts - l.endTs < Self.sameLapShare * l.seconds { restart(at: nil); return nil }
        satellites.append(run / Double(count))
        if satellites.count > 5 { satellites.removeFirst() }
        state = .counting
        return add(end: ts, count: count, how: count == 1 ? .loop : .halved)
    }

    private mutating func add(end: Double, count: Int, how: Lap.How) -> Event? {
        guard let from = start, end > from else { return nil }
        let each = (end - from) / Double(count)
        for i in 0..<count {
            laps.append(Lap(number: laps.count + 1, startTs: from + each * Double(i), endTs: from + each * Double(i + 1), meters: lane.meters, how: how))
        }
        restart(at: end)
        return laps.last.map { .lap($0) }
    }

    private mutating func restart(at ts: Double?) {
        if let ts { start = ts }
        run = 0; away = false; anchor = last?.fix
    }

    /// Metres beyond the line in the direction of running, negative before it.
    static func beyond(_ line: RouteFix, _ p: RouteFix, _ heading: Double) -> Double {
        let (x, y) = RouteMatch.flat(p, around: line), a = heading * .pi / 180
        return x * sin(a) + y * cos(a)
    }
}
