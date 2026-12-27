import Foundation

// MARK: - A recorded way with its times, cleaned of what the satellites got wrong
//
// Best times and stretches read a route from here and never from the raw points: a jump, a pause or the wandering of a
// position at a red light must not make anybody faster. Every rule errs towards a slower time.
//
// Analysis migration required: no. The cached form (`routeDigest`) is rebuilt from the routes.

/// One recorded position.
public struct TimedFix: Codable, Equatable, Hashable, Sendable {
    public var lat: Double
    public var lon: Double
    /// Unix seconds, fractions allowed.
    public var ts: Double
    /// Horizontal accuracy the phone stated, metres.
    public var accuracyM: Double?
    /// Changes where the recording was paused or lost.
    public var segment: Int?

    public init(lat: Double, lon: Double, ts: Double, accuracyM: Double? = nil, segment: Int? = nil) {
        self.lat = lat; self.lon = lon; self.ts = ts; self.accuracyM = accuracyM; self.segment = segment
    }
    public var fix: RouteFix { RouteFix(lat: lat, lon: lon) }
}

public struct RouteTrack: Codable, Equatable, Sendable {
    /// The cleaned way, a point about every `stepM`.
    public let fixes: [RouteFix]
    /// Unix seconds of the points; empty for a line whose times are not known.
    public let times: [Double]
    /// Points the way to which is not known (after a pause, a gap or a jump). It counts no metres, but its time runs.
    public let breaks: [Int]
    /// Metres from the start to each point.
    public let along: [Double]

    public var isTimed: Bool { !times.isEmpty }
    public var meters: Double { along.last ?? 0 }

    /// Distance between two kept points: at least `stepM`, wider where the phone states a worse position, because an error
    /// that wanders adds way at every point kept. Assumption, set by the made-up tracks in `RouteTrackTests`: what is
    /// left stays about one percent, and a bend of a running track loses about as much.
    static let stepM = 20.0
    static func step(_ fixes: [TimedFix]) -> Double {
        let stated = fixes.compactMap(\.accuracyM).sorted()
        guard !stated.isEmpty else { return 25 }
        return min(60, max(stepM, 5 * stated[stated.count / 2]))
    }
    /// Fixes worse than this are left out, metres. Assumption.
    static let maxAccuracyM = 50.0
    /// A longer time without a fix is a gap whose way is not known, seconds. Assumption.
    static let maxGapS = 60.0
    /// Positions this many seconds to either side are averaged. Assumption.
    static let smoothS = 3.0

    enum CodingKeys: String, CodingKey { case fixes, times, breaks }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(fixes: try c.decode([RouteFix].self, forKey: .fixes), times: try c.decode([Double].self, forKey: .times),
                  breaks: try c.decode([Int].self, forKey: .breaks))
    }

    public init(fixes: [RouteFix], times: [Double], breaks: [Int]) {
        self.fixes = fixes
        self.times = times.count == fixes.count ? times : []
        self.breaks = breaks.filter { $0 > 0 && $0 < fixes.count }.sorted()
        let cut = Set(self.breaks)
        var sum = 0.0
        along = fixes.indices.map { i in
            if i > 0, !cut.contains(i) { sum += RouteMatch.distance(fixes[i - 1], fixes[i]) }
            return sum
        }
    }

    // MARK: Building

    /// A line without times: only the map can use it.
    public init?(line: [RouteFix]) {
        let kept = Self.thinned(line.filter(Self.isValid).map { TimedFix(lat: $0.lat, lon: $0.lon, ts: 0) })
        guard kept.count >= 2 else { return nil }
        self.init(fixes: kept.map(\.fix), times: [], breaks: [])
    }

    /// A line whose times come from a speed measured second by second (a file keeps the line without its times). nil
    /// when the two do not tell the same distance within 5 percent (assumption): then they cannot be laid together.
    public init?(line: [RouteFix], speed: SecondGrid) {
        guard let plain = RouteTrack(line: line), plain.meters >= RouteMatch.minMeters,
              Double(speed.measuredSeconds) >= SessionInsights.minMeasuredShare * Double(speed.values.count) else { return nil }
        var run = [0.0]
        for v in speed.values { run.append(run[run.count - 1] + (v ?? 0)) }
        let total = run[run.count - 1]
        guard total > 0, abs(total / plain.meters - 1) <= 0.05 else { return nil }
        var j = 0
        let times = plain.along.map { a -> Double in
            let target = a / plain.meters * total
            while j < run.count - 2, run[j + 1] < target { j += 1 }
            let step = run[j + 1] - run[j]
            return Double(speed.firstTs) + Double(j) + (step > 0 ? min(1, max(0, (target - run[j]) / step)) : 0)
        }
        self.init(fixes: plain.fixes, times: times, breaks: [])
    }

    /// The measured points of a recording. nil when fewer than two usable ones are left.
    public init?(_ raw: [TimedFix], family: PlannedDay.Family) {
        var fixes: [TimedFix] = []
        for f in raw.filter({ Self.isValid($0.fix) && $0.ts.isFinite && $0.ts > 0
            && ($0.accuracyM.map { (0...Self.maxAccuracyM).contains($0) } ?? true) }).sorted(by: { $0.ts < $1.ts })
        where fixes.last.map({ f.ts > $0.ts }) ?? true { fixes.append(f) }
        fixes = Self.withoutSpikes(fixes)
        let step = Self.step(fixes)
        let parts = Self.pieces(fixes, top: Self.topSpeed(fixes, family: family))
            .flatMap { Self.withoutVehicles($0, top: Self.sustainedSpeed(fixes, family: family)) }
        var out: [TimedFix] = [], breaks: [Int] = []
        for part in parts {
            let kept = Self.thinned(Self.smoothed(part), step: step)
            guard kept.count >= 2 else { continue }
            if !out.isEmpty { breaks.append(out.count) }
            out += kept
        }
        guard out.count >= 2 else { return nil }
        self.init(fixes: out.map(\.fix), times: out.map(\.ts), breaks: breaks)
    }

    /// A stored way read as another sport, when its recorded points are gone: that sport's speed limits cut it again, and
    /// nothing is smoothed a second time. A way of which nothing is left keeps its line for the map and loses its times.
    public func reread(as family: PlannedDay.Family) -> RouteTrack {
        guard times.count == fixes.count else { return self }
        let points = zip(fixes, times).map { TimedFix(lat: $0.lat, lon: $0.lon, ts: $1) }
        let top = Self.topSpeed(points, family: family), sustained = Self.sustainedSpeed(points, family: family)
        var out: [TimedFix] = [], cuts: [Int] = []
        for (from, to) in zip([0] + breaks, breaks + [points.count]) where from < to {
            for part in Self.pieces(Array(points[from..<to]), top: top).flatMap({ Self.withoutVehicles($0, top: sustained) }) where part.count >= 2 {
                if !out.isEmpty { cuts.append(out.count) }
                out += part
            }
        }
        guard out.count >= 2 else { return RouteTrack(fixes: fixes, times: [], breaks: breaks) }
        return RouteTrack(fixes: out.map(\.fix), times: out.map(\.ts), breaks: cuts)
    }

    public static func isValid(_ f: RouteFix) -> Bool {
        f.lat.isFinite && f.lon.isFinite && abs(f.lat) <= 90 && abs(f.lon) <= 180
    }

    private static func speed(_ a: TimedFix, _ b: TimedFix) -> Double {
        RouteMatch.distance(a.fix, b.fix) / max(0.001, b.ts - a.ts)
    }

    /// The usual speed while moving, metres per second.
    private static func usualSpeed(_ fixes: [TimedFix]) -> Double {
        let v = zip(fixes, fixes.dropFirst()).filter { $1.ts - $0.ts <= maxGapS }.map { speed($0, $1) }
            .filter { $0 > 0.5 }.sorted()
        return v.isEmpty ? 0 : v[v.count / 2]
    }

    /// The speed above which two fixes cannot both be right. On foot it follows the runner, because a jump of a hundred
    /// metres within ten seconds would still be slower than a sprinter. Assumptions.
    static func topSpeed(_ fixes: [TimedFix], family: PlannedDay.Family) -> Double {
        switch family {
        case .cycling: return 30
        case .running, .walking, .hiking: return min(12, max(7, 2.5 * usualSpeed(fixes)))
        default: return 40
        }
    }

    /// The speed nobody holds for half a minute on foot: twice their own, at most a little above the best ever over a
    /// kilometre. Assumption. nil for sports on wheels.
    static func sustainedSpeed(_ fixes: [TimedFix], family: PlannedDay.Family) -> Double? {
        [.running, .walking, .hiking].contains(family) ? min(7.8, max(6, 2 * usualSpeed(fixes))) : nil
    }

    /// Cuts out what was driven: every half minute faster than `top`, and a shorter piece that is.
    static func withoutVehicles(_ part: [TimedFix], top: Double?) -> [[TimedFix]] {
        guard let top, let first = part.first, let end = part.last else { return [part] }
        if end.ts - first.ts < 30 { return speed(first, end) > top ? [] : [part] }
        var driven = [Bool](repeating: false, count: part.count), j = 0, marked = 0
        for i in part.indices {
            while j < part.count - 1, part[j].ts - part[i].ts < 30 { j += 1 }
            guard part[j].ts - part[i].ts >= 30 else { break }
            if speed(part[i], part[j]) > top { for k in max(i, marked)...j { driven[k] = true }; marked = j }
        }
        var out: [[TimedFix]] = [[]]
        for (f, gone) in zip(part, driven) { if gone { if !out[out.count - 1].isEmpty { out.append([]) } } else { out[out.count - 1].append(f) } }
        return out.filter { !$0.isEmpty }
    }

    /// Leaves out a single fix that lies off the way and back again: both legs clearly faster than usual and together at
    /// least three times the direct way. Somebody who turns round does it at their own speed and keeps the point.
    static func withoutSpikes(_ fixes: [TimedFix]) -> [TimedFix] {
        guard fixes.count >= 3 else { return fixes }
        let fast = 1.6 * usualSpeed(fixes)
        var out = [fixes[0]]
        for i in 1..<(fixes.count - 1) {
            let (a, b, c) = (out[out.count - 1], fixes[i], fixes[i + 1])
            let there = RouteMatch.distance(a.fix, b.fix), back = RouteMatch.distance(b.fix, c.fix)
            if there + back > 3 * RouteMatch.distance(a.fix, c.fix), speed(a, b) > fast, speed(b, c) > fast,
               a.segment == b.segment, b.segment == c.segment { continue }
            out.append(b)
        }
        return out + [fixes[fixes.count - 1]]
    }

    /// Cuts the fixes where the way between two is not known. A position that jumps away waits until three fixes over
    /// ten seconds agree with each other; then a new piece begins there. If it comes back before, it never happened.
    static func pieces(_ fixes: [TimedFix], top: Double) -> [[TimedFix]] {
        guard let first = fixes.first else { return [] }
        var out = [[first]], waiting: [TimedFix] = []
        for f in fixes.dropFirst() {
            let last = out[out.count - 1][out[out.count - 1].count - 1]
            if f.segment != last.segment || f.ts - last.ts > maxGapS { out.append([f]); waiting = []; continue }
            if speed(last, f) <= top, waiting.last.map({ speed(last, f) < speed($0, f) }) ?? true {
                out[out.count - 1].append(f); waiting = []; continue
            }
            if let w = waiting.last, speed(w, f) <= top { waiting.append(f) } else { waiting = [f] }
            if waiting.count >= 3, waiting[waiting.count - 1].ts - waiting[0].ts >= 10 { out.append(waiting); waiting = [] }
        }
        return out
    }

    /// The middle of the neighbours within `smoothS`, then their mean.
    static func smoothed(_ part: [TimedFix]) -> [TimedFix] {
        func pass(_ list: [TimedFix], _ pick: ([Double]) -> Double) -> [TimedFix] {
            var a = 0, b = 0
            return list.indices.map { i in
                while list[i].ts - list[a].ts > smoothS { a += 1 }
                while b < list.count - 1, list[b + 1].ts - list[i].ts <= smoothS { b += 1 }
                // The same reach to both sides, so the ends are not pulled inwards.
                let r = min(i - a, b - i)
                guard r > 0 else { return list[i] }
                var f = list[i]
                f.lat = pick(list[(i - r)...(i + r)].map(\.lat)); f.lon = pick(list[(i - r)...(i + r)].map(\.lon))
                return f
            }
        }
        // Longitudes jump from 180 to -180 at one line on the map; there the raw points stay.
        guard let lo = part.map(\.lon).min(), let hi = part.map(\.lon).max(), hi - lo < 180 else { return part }
        return pass(pass(part) { $0.sorted()[$0.count / 2] }) { $0.reduce(0, +) / Double($0.count) }
    }

    /// Keeps a point once it is a step away from the last one kept, and the end. Wandering about a place adds nothing.
    static func thinned(_ part: [TimedFix], step: Double = stepM) -> [TimedFix] {
        guard var last = part.first else { return [] }
        var out = [last]
        for f in part.dropFirst() where RouteMatch.distance(last.fix, f.fix) >= step { out.append(f); last = f }
        // The rest shorter than a step belongs to the way when it was still moving.
        if let end = part.last, end != last, RouteMatch.distance(last.fix, end.fix) >= step / 2 { out.append(end) }
        return out
    }

    // MARK: Reading

    /// The point at a distance from the start.
    public func fix(at meters: Double) -> RouteFix? {
        guard let first = fixes.first else { return nil }
        guard meters > 0 else { return first }
        guard let j = Self.firstIndex(in: along, atLeast: meters), j > 0 else { return fixes.last }
        let span = along[j] - along[j - 1], f = span > 0 ? (meters - along[j - 1]) / span : 1
        let (a, b) = (fixes[j - 1], fixes[j])
        return RouteFix(lat: a.lat + f * (b.lat - a.lat), lon: a.lon + f * (b.lon - a.lon))
    }

    /// The way between two distances, for a stretch the wearer marks on a session.
    public func part(from: Double, to: Double) -> [RouteFix] {
        guard to > from, let a = fix(at: from), let b = fix(at: to) else { return [] }
        return [a] + zip(along, fixes).filter { $0.0 > from && $0.0 < to }.map(\.1) + [b]
    }

    static func firstIndex(in sorted: [Double], atLeast x: Double) -> Int? {
        var lo = 0, hi = sorted.count
        while lo < hi { let m = (lo + hi) / 2; if sorted[m] < x { lo = m + 1 } else { hi = m } }
        return lo < sorted.count ? lo : nil
    }
}
