import Foundation

// MARK: - Which of the wearer's own ways fits today
//
// Ways ridden or run before, against what the session of the day asks for (`SessionWay`). The same loop counts as one way,
// also backwards or from another door. Of the ways that fit, one not used for a while comes first, so that it is not the
// same loop every day.
//
// Analysis migration required: no.

public enum OwnRoutes {
    /// One recorded session with its way.
    public struct Past: Sendable {
        public var id: String
        public var day: String
        public var startTs: Int
        public var track: RouteTrack
        /// Time without pauses.
        public var seconds: Double?
        public var climbM: Double?
        public init(id: String, day: String, startTs: Int, track: RouteTrack, seconds: Double?, climbM: Double?) {
            self.id = id; self.day = day; self.startTs = startTs; self.track = track; self.seconds = seconds; self.climbM = climbM
        }
        var speed: Double? { seconds.flatMap { $0 > 60 ? track.meters / $0 : nil } }
    }

    public struct Suggestion: Codable, Equatable, Sendable {
        /// The session whose line is drawn: the last one on this way.
        public var sessionId: String
        public var distanceM: Double
        /// The middle of what was measured on it; nil when it never was.
        public var climbM: Double?
        /// How long the planned session takes on it.
        public var fromSeconds: Double?
        public var toSeconds: Double?
        public var lastDay: String
        public var times: Int
        /// It ends where it began, within `loopGapM`.
        public var isLoop: Bool
        /// Metres from the position given to where it begins.
        public var awayM: Double?
        public var isFlat: Bool?
        public var line: [RouteFix]
    }

    /// The first part of an own way and the same back again, for a length no own way has.
    public struct Turned: Codable, Equatable, Sendable, Identifiable {
        public var id: String { sessionId }
        /// The last session on the way it is taken from.
        public var sessionId: String
        public var distanceM: Double
        public var turnsAtM: Double
        /// At the pace of the session.
        public var seconds: Double?
        /// How often the way was taken.
        public var times: Int
        public var line: [RouteFix]
    }

    /// Why there is nothing.
    public enum Missing: String, Codable, CaseIterable, Sendable {
        /// Not a run or ride that needs a way: rest, strength, a treadmill, a race.
        case noSession
        /// The plan gives a time, and no session tells the wearer's pace yet.
        case noPace
        case noRoutes
        /// Ways there are, but none begins near here.
        case noneNear
        /// None is about as long. `nearestM` is the closest.
        case noneThisLong
        /// The right length, but with too much climb for today.
        case tooHilly
        /// The right length, but none with the climb a hill session needs.
        case noHills
    }

    public struct Result: Codable, Equatable, Sendable {
        public var way: SessionWay?
        public var suggestions: [Suggestion] = []
        public var missing: Missing?
        public var nearestM: Double?
        /// Different ways of this sport on record, near or not.
        public var ways = 0
        public init(way: SessionWay? = nil) { self.way = way }
    }

    /// Assumptions, all of them.
    public static let most = 3
    /// A way this much shorter or longer than the session still fits.
    static let lengthRoom = 0.15
    static let loopGapM = 150.0
    static let nearM: [PlannedDay.Family: Double] = [.running: 3_000, .cycling: 6_000]
    /// Metres of climb a kilometre: flat to the legs below the first, too much for even work above the second.
    public static let flatPerKm = 6.0, unevenPerKm = 15.0
    public static let hillsPerKm = 10.0
    /// Two suggestions share at most this part of their way.
    static let mostShared = 0.7

    /// The wearer's usual easy speed: the middle of their last sessions, but never faster than their best times allow for
    /// an easy day. Easy running ends at about 0.8 of the critical speed (`StudioConstants.easyCeilingFractionOfCS`), which
    /// lies close above the speed of a best ten kilometres. A ride's best says more about wind and hills than about the rider.
    public static func easySpeed(_ past: [Past], best: [BestTimes.Board] = [], family: PlannedDay.Family) -> Double? {
        let recent = past.sorted { $0.startTs > $1.startTs }.compactMap(\.speed).prefix(20).sorted()
        guard !recent.isEmpty else { return nil }
        let middle = recent[recent.count / 2]
        guard family == .running else { return middle }
        let caps = [(10_000.0, 0.85), (5_000.0, 0.8)].compactMap { d, share in
            best.first { $0.distanceM == d }?.places.first.map { d / $0.seconds * share }
        }
        // Somebody who never runs hard has an easy run as their best. Their slower sessions are then easy, not slower still.
        return caps.first.map { min(middle, max($0, recent[recent.count / 4])) } ?? middle
    }

    /// Up to `most` ways for a session. `near` is where the wearer is; without it the place most of their last ways begin
    /// at. The position is used here and nowhere kept.
    public static func suggest(_ way: SessionWay, past: [Past], near: RouteFix? = nil, today: String) -> Result {
        var out = Result(way: way)
        guard !past.isEmpty else { out.missing = .noRoutes; return out }
        guard let wish = way.meters else { out.missing = .noPace; return out }
        let newest = past.filter { $0.track.meters >= RouteMatch.minMeters && $0.track.fixes.count >= 2 }.sorted { $0.startTs > $1.startTs }
        let groups = grouped(newest)
        out.ways = groups.count
        guard !groups.isEmpty else { out.missing = .noRoutes; return out }

        let from = near ?? usualStart(newest, within: nearM[way.family] ?? 3_000)
        let close = groups.filter { RouteMatch.distance($0.start, from) <= nearM[way.family] ?? 3_000 }
        guard !close.isEmpty else { out.missing = .noneNear; return out }
        let long = close.filter { abs($0.meters - wish) <= lengthRoom * wish }
        guard !long.isEmpty else {
            out.missing = .noneThisLong
            out.nearestM = close.map(\.meters).min { abs($0 - wish) < abs($1 - wish) }
            return out
        }
        // A climb that was never measured is not held against a way, but hills are not promised without one.
        let fitting = long.filter { g in
            switch way.kind {
            case .steady, .intervals, .recovery: return g.climbPerKm.map { $0 <= unevenPerKm } ?? true
            case .hills: return g.climbPerKm.map { $0 >= hillsPerKm } ?? false
            case .easy, .long: return true
            }
        }
        guard !fitting.isEmpty else { out.missing = way.kind == .hills ? .noHills : .tooHilly; return out }

        let recentDays = newest.prefix(10).map(\.id)
        func cost(_ g: Group) -> Double {
            var c = abs(g.meters - wish) / wish / lengthRoom
            if let climb = g.climbPerKm {
                switch way.kind {
                case .recovery, .steady, .intervals: c += max(0, climb - flatPerKm) / (unevenPerKm - flatPerKm)
                case .easy: c += max(0, climb - flatPerKm) / 20
                case .long: break
                case .hills: c -= min(1, (climb - hillsPerKm) / 20)
                }
            } else if way.kind != .long { c += 0.3 }
            let days = StudioDay.days(from: g.last.day, to: today) ?? .max
            c += days <= 2 ? 0.8 : days <= 7 ? 0.4 : days <= 14 ? 0.15 : 0
            return c + 0.8 * Double(g.all.filter { recentDays.contains($0.id) }.count) / Double(max(1, recentDays.count))
        }
        let usual = way.seconds.map { wish / $0 }, speeds = newest.compactMap(\.speed).prefix(20).sorted()
        var chosen: [Group] = []
        for g in fitting.map({ (cost($0), $0) }).sorted(by: { ($0.0, $1.1.last.startTs) < ($1.0, $0.1.last.startTs) }).map(\.1) where chosen.count < most {
            if chosen.contains(where: { g.shape.share(in: $0.shape) >= mostShared }) { continue }
            chosen.append(g)
        }
        out.suggestions = chosen.map { g in
            let time = expected(g, sessionSpeed: usual, speeds: speeds)
            return Suggestion(sessionId: g.last.id, distanceM: g.meters, climbM: g.climbM, fromSeconds: time?.lowerBound, toSeconds: time?.upperBound, lastDay: g.last.day,
                              times: g.all.count, isLoop: RouteMatch.distance(g.start, g.last.track.fixes[g.last.track.fixes.count - 1]) <= loopGapM,
                              awayM: near.map { RouteMatch.distance($0, g.start) }, isFlat: g.climbPerKm.map { $0 <= flatPerKm }, line: g.last.track.fixes)
        }
        return out
    }

    /// Up to `count` ways there and back over the beginning of own ways that start near here, the most used first.
    public static func turned(_ way: SessionWay, past: [Past], near: RouteFix, count: Int = most) -> [Turned] {
        guard let wish = way.meters, wish >= 2 * RouteMatch.minMeters, count > 0 else { return [] }
        let newest = past.filter { $0.track.meters >= RouteMatch.minMeters && $0.track.fixes.count >= 2 }.sorted { $0.startTs > $1.startTs }
        let close = grouped(newest).filter { RouteMatch.distance($0.start, near) <= nearM[way.family] ?? 3_000 }.sorted { ($0.all.count, $0.last.startTs) > ($1.all.count, $1.last.startTs) }
        let half = wish / 2
        var out: [Turned] = [], shapes: [Shape] = []
        for g in close where out.count < count {
            let track = g.last.track
            let isLoop = RouteMatch.distance(g.start, track.fixes[track.fixes.count - 1]) <= loopGapM
            // Late on a loop the way home is ahead and not behind. Where the recording has a hole nobody knows the way.
            guard track.meters >= (isLoop ? wish : half), abs(track.meters - wish) > lengthRoom * wish,
                  let end = track.along.firstIndex(where: { $0 >= half }), end > 0, !track.breaks.contains(where: { $0 <= end }) else { continue }
            let span = track.along[end] - track.along[end - 1], share = span > 0 ? (half - track.along[end - 1]) / span : 1
            let a = track.fixes[end - 1], b = track.fixes[end]
            let there = Array(track.fixes[..<end]) + [RouteFix(lat: a.lat + share * (b.lat - a.lat), lon: a.lon + share * (b.lon - a.lon))]
            let shape = Shape(there), middle = max(1, there.count / 2)
            // A way that comes back on itself before the turn would be walked four times.
            guard there.count > 2, Shape(Array(there[middle...])).share(in: Shape(Array(there[...(middle - 1)]))) < 0.3,
                  !shapes.contains(where: { shape.share(in: $0) >= mostShared }) else { continue }
            shapes.append(shape)
            out.append(Turned(sessionId: g.last.id, distanceM: 2 * half, turnsAtM: half, seconds: way.seconds.map { ($0 / 60).rounded() * 60 }, times: g.all.count,
                              line: there + there.dropLast().reversed()))
        }
        return out
    }

    /// The part of a line that runs over ground the wearer has been on, 0 to 1. nil without recorded ways.
    public static func known(_ line: [RouteFix], past: [Past]) -> Double? {
        guard !past.isEmpty, line.count >= 2 else { return nil }
        let wanted = Shape(line)
        return wanted.share(in: past.lazy.filter { wanted.isNear($0.track.fixes) }.map { Shape($0.track.fixes) })
    }

    /// The session's own speed on this way, faster or slower by what the way itself did to the wearer before (from three
    /// times on), give or take how much their speed differs from day to day. Whole minutes.
    private static func expected(_ g: Group, sessionSpeed: Double?, speeds: [Double]) -> ClosedRange<Double>? {
        guard let v = sessionSpeed, v > 0 else { return nil }
        var factor = 1.0, room = 0.08
        if speeds.count >= 5 {
            let middle = speeds[speeds.count / 2], own = g.all.compactMap(\.speed).sorted()
            if own.count >= 3 { factor = min(1.15, max(0.85, own[own.count / 2] / middle)) }
            room = min(0.15, max(0.04, (speeds[speeds.count * 3 / 4] - speeds[speeds.count / 4]) / 2 / middle))
        }
        let t = g.meters / (v * factor)
        let low = (t * (1 - room) / 60).rounded(.down) * 60, high = (t * (1 + room) / 60).rounded(.up) * 60
        return max(60, low)...max(120, high)
    }

    // MARK: The same way again

    struct Group {
        /// The newest first.
        var all: [Past]
        var shape: Shape
        var last: Past { all[0] }
        var start: RouteFix { last.track.fixes[0] }
        var meters: Double { let m = all.map(\.track.meters).sorted(); return m[m.count / 2] }
        var climbM: Double? { let c = all.compactMap(\.climbM).sorted(); return c.isEmpty ? nil : c[c.count / 2] }
        var climbPerKm: Double? { climbM.map { $0 / max(0.5, meters / 1_000) } }
    }

    static func grouped(_ newest: [Past]) -> [Group] {
        var out: [Group] = []
        for p in newest {
            let shape = Shape(p.track.fixes)
            if let i = out.firstIndex(where: { $0.shape.isSame(shape) }) { out[i].all.append(p) } else { out.append(Group(all: [p], shape: shape)) }
        }
        return out
    }

    /// The place the most of the last twenty ways begin at, the newer one on a tie.
    static func usualStart(_ newest: [Past], within: Double) -> RouteFix {
        let starts = newest.prefix(20).map { $0.track.fixes[0] }
        var best = (0, starts[0])
        for s in starts {
            let n = starts.filter { RouteMatch.distance($0, s) <= within }.count
            if n > best.0 { best = (n, s) }
        }
        return best.1
    }

    /// A way as the ground it covers, whatever the direction and wherever it begins.
    struct Shape {
        private static let cellM = 25.0
        let meters: Double
        private let middle: RouteFix
        private let samples: [RouteFix]
        private let ground: GeoGrid<Bool>

        init(_ line: [RouteFix]) {
            var g = GeoGrid<Bool>(size: Self.cellM), total = 0.0
            func add(_ f: RouteFix) { if g.cells[g.cell(f)] == nil { g.insert(true, at: f) } }
            line.first.map(add)
            for (a, b) in zip(line, line.dropFirst()) {
                let d = RouteMatch.distance(a, b), n = max(1, Int((d / Self.cellM).rounded(.up)))
                total += d
                for i in 1...n { let f = Double(i) / Double(n); add(RouteFix(lat: a.lat + f * (b.lat - a.lat), lon: a.lon + f * (b.lon - a.lon))) }
            }
            ground = g; meters = total
            // Points spaced by way, not by index: the recording keeps more of them where it is slow, and a simplified
            // line has none along a straight.
            var points: [RouteFix] = [], next = 0.0, at = 0.0
            let step = max(1, total / 100)
            for (a, b) in zip(line, line.dropFirst()) {
                let d = RouteMatch.distance(a, b)
                while next < at + d {
                    let f = (next - at) / d
                    points.append(RouteFix(lat: a.lat + f * (b.lat - a.lat), lon: a.lon + f * (b.lon - a.lon)))
                    next += step
                }
                at += d
            }
            samples = points
            let n = Double(max(1, points.count))
            middle = RouteFix(lat: points.reduce(0) { $0 + $1.lat } / n, lon: points.reduce(0) { $0 + $1.lon } / n)
        }

        /// The part of this way that runs over the ground of another.
        func share(in other: Shape) -> Double {
            guard !samples.isEmpty else { return 0 }
            let near = samples.filter { f in var hit = false; other.ground.forEachNear(f) { _ in hit = true }; return hit }.count
            return Double(near) / Double(samples.count)
        }

        /// The part of this way that runs over the ground of any of the others.
        func share<S: Sequence>(in others: S) -> Double where S.Element == Shape {
            guard !samples.isEmpty else { return 0 }
            var open = samples
            for o in others where !open.isEmpty {
                open = open.filter { f in var hit = false; o.ground.forEachNear(f) { _ in hit = true }; return !hit }
            }
            return 1 - Double(open.count) / Double(samples.count)
        }

        /// Some point of the line lies as close as this way is long: anything else cannot touch it.
        func isNear(_ line: [RouteFix]) -> Bool {
            stride(from: 0, to: line.count, by: 10).contains { RouteMatch.distance(middle, line[$0]) <= max(1_000, meters) }
        }

        func isSame(_ other: Shape) -> Bool {
            let longer = max(meters, other.meters)
            guard abs(meters - other.meters) <= RouteMatch.maxLengthDifference * longer, RouteMatch.distance(middle, other.middle) <= 0.15 * longer else { return false }
            return share(in: other) >= RouteMatch.minShare && other.share(in: self) >= RouteMatch.minShare
        }
    }
}
