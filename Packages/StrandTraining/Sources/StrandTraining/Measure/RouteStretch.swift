import Foundation

// MARK: - Stretches run or ridden often (best times, part two)
//
// A stretch is a line with a direction. The app finds the ones a wearer uses often from their own routes, or the wearer
// marks one; either way every pass is timed the same way.
//
// Analysis migration required: no.

public struct RouteStretch: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    /// The wearer's name for it; nil for one the app found.
    public var name: String?
    public var family: PlannedDay.Family
    public var line: [RouteFix]
    public var meters: Double

    /// nil for a line shorter than `minMeters`.
    public init?(id: String, name: String? = nil, family: PlannedDay.Family, line: [RouteFix]) {
        let length = RouteMatch.length(line)
        guard line.allSatisfy(RouteTrack.isValid), length >= Self.minMeters, length <= Self.maxMeters else { return nil }
        self.id = id; self.name = name; self.family = family; self.line = line; meters = length
    }

    /// Assumptions, all of them: on less than 300 m two GPS errors decide the time; found ones are at least 500 m on foot
    /// and 1 km on the bike.
    public static let minMeters = 300.0
    public static let maxMeters = 60_000.0
    static func foundMeters(_ f: PlannedDay.Family) -> ClosedRange<Double> { f == .cycling ? 1_000...15_000 : 500...5_000 }
    /// How often a way must have been used, in different sessions, to be offered.
    public static let minUses = 4
    static let maxFound = 12
    /// Distance between the points of a stretch that a pass must touch.
    static let checkM = 50.0
}

/// One time over a stretch.
public struct StretchPass: Codable, Equatable, Hashable, Sendable {
    /// When it began, unix seconds.
    public var startTs: Double
    public var seconds: Double
    /// Metres from the start of the session.
    public var fromM: Double
    public var toM: Double
}

/// All passes of one stretch.
public struct StretchHistory: Codable, Equatable, Sendable {
    public struct Row: Codable, Equatable, Sendable {
        public var sessionId: String
        public var day: String
        public var startTs: Double
        public var seconds: Double
        /// Place by time in whole seconds, 1 = fastest.
        public var place: Int
    }
    public var stretch: RouteStretch
    /// Newest first.
    public var rows: [Row]
    /// The newest pass against the one before, seconds, negative = faster; nil for a single pass.
    public var secondsToPrevious: Double?

    public init(_ stretch: RouteStretch, passes: [(sessionId: String, day: String, pass: StretchPass)]) {
        self.stretch = stretch
        let times = passes.map { $0.pass.seconds.rounded() }
        rows = zip(passes, times).map { p, t in
            Row(sessionId: p.sessionId, day: p.day, startTs: p.pass.startTs, seconds: t, place: 1 + times.filter { $0 < t }.count)
        }.sorted { $0.startTs > $1.startTs }
        secondsToPrevious = rows.count > 1 ? rows[0].seconds - rows[1].seconds : nil
    }
}

extension RouteStretch {

    // MARK: Passes

    /// Every time a session followed the stretch from its start to its end, laps included.
    public func passes(in t: RouteTrack) -> [StretchPass] {
        guard t.isTimed, t.meters >= meters * (1 - RouteMatch.maxLengthDifference) else { return [] }
        let way = RouteTrack(fixes: line, times: [], breaks: [])
        let steps = max(2, Int((meters / Self.checkM).rounded(.up)))
        let checks = (0...steps).compactMap { way.fix(at: meters * Double($0) / Double(steps)) }
        let cut = Set(t.breaks), tolerance = RouteMatch.toleranceM
        guard checks.count == steps + 1 else { return [] }

        /// Where the track between two distances comes closest to a point.
        func nearest(_ p: RouteFix, from: Double, to: Double) -> (off: Double, at: Double)? {
            var best: (Double, Double)?
            var i = max(1, RouteTrack.firstIndex(in: t.along, atLeast: from) ?? t.along.count)
            while i < t.along.count, t.along[i - 1] <= to {
                if !cut.contains(i) {
                    let (off, f) = RouteMatch.offset(p, fromSegment: t.fixes[i - 1], t.fixes[i])
                    let at = min(to, max(from, t.along[i - 1] + f * (t.along[i] - t.along[i - 1])))
                    if best.map({ off < $0.0 }) ?? true { best = (off, at) }
                }
                i += 1
            }
            return best.map { (off: $0.0, at: $0.1) }
        }

        var out: [StretchPass] = [], i = 1, from = 0.0
        while i < t.fixes.count {
            // The next time the track comes near the start, at its closest there.
            guard !cut.contains(i), t.along[i] >= from,
                  RouteMatch.offset(checks[0], fromSegment: t.fixes[i - 1], t.fixes[i]).off <= tolerance else { i += 1; continue }
            var j = i
            while j + 1 < t.fixes.count, !cut.contains(j + 1),
                  RouteMatch.offset(checks[0], fromSegment: t.fixes[j], t.fixes[j + 1]).off <= tolerance { j += 1 }
            let entry = nearest(checks[0], from: max(from, t.along[i - 1]), to: t.along[j])
            i = j + 1
            guard let entry else { continue }
            var at = entry.at, missed = 0, end: Double?
            for k in 1...steps {
                let due = meters * Double(k) / Double(steps), slack = RouteMatch.maxLengthDifference * due + 60
                let hit = nearest(checks[k], from: max(at, entry.at + due - slack), to: entry.at + due + slack)
                if let hit, hit.off <= tolerance { at = hit.at; if k == steps { end = hit.at } } else { missed += 1 }
                if Double(missed) > (1 - RouteMatch.minShare) * Double(steps) { break }
            }
            guard let end, end > entry.at, Double(missed) <= (1 - RouteMatch.minShare) * Double(steps) else { continue }
            let start = BestTimes.departure(t, entry.at), seconds = BestTimes.arrival(t, end) - start
            guard seconds > 0, meters / seconds <= BestTimes.limit(meters, family) else { continue }
            out.append(StretchPass(startTs: start, seconds: seconds, fromM: entry.at, toM: end))
            from = end
            i = max(i, RouteTrack.firstIndex(in: t.along, atLeast: end) ?? t.fixes.count)
        }
        return out
    }

    // MARK: Finding

    /// The stretches used in at least `minUses` of the given sessions, the most used and longest first. `known` are the
    /// wearer's own: what lies on them is not offered again. Reads the newest 300 sessions (assumption, for speed).
    public static func find(_ tracks: [RouteTrack], family: PlannedDay.Family, known: [RouteStretch] = []) -> [RouteStretch] {
        let tracks = Array(tracks.filter { $0.meters >= RouteMatch.minMeters }.prefix(300))
        guard tracks.count >= minUses else { return [] }
        let range = foundMeters(family), step = 100.0
        struct Spot { var track: Int; var fix: RouteFix; var heading: Double }
        // Every session as a point each 100 m with its direction.
        let spots: [[Spot]] = tracks.enumerated().map { n, t in
            stride(from: 0, to: t.meters, by: step).compactMap { a in
                guard let p = t.fix(at: a), let q = t.fix(at: min(t.meters, a + step / 2)) else { return nil }
                return Spot(track: n, fix: p, heading: RouteMatch.heading(p, q))
            }
        }
        var grid = GeoGrid<Spot>(size: 70)
        for s in spots.joined() { grid.insert(s, at: s.fix) }
        // Which sessions came by at each point, in the same direction.
        let words = (tracks.count + 63) / 64
        let here: [[[UInt64]]] = spots.map { $0.map { s in
            var set = [UInt64](repeating: 0, count: words)
            grid.forEachNear(s.fix) { o in
                if RouteMatch.turn(s.heading, o.heading) <= 60, RouteMatch.distance(s.fix, o.fix) <= 70 {
                    set[o.track / 64] |= 1 << UInt64(o.track % 64)
                }
            }
            return set
        } }
        struct Candidate { var track: Int; var from: Int; var to: Int; var score: Double }
        var candidates: [Candidate] = []
        for (n, sets) in here.enumerated() {
            for from in sets.indices {
                var common = sets[from], best: Candidate?
                for to in (from + 1)..<max(from + 1, sets.count) {
                    for w in 0..<words { common[w] &= sets[to][w] }
                    let uses = common.reduce(0) { $0 + $1.nonzeroBitCount }, length = Double(to - from) * step
                    guard uses >= minUses, length <= range.upperBound else { break }
                    let score = Double(uses) * length
                    if length >= range.lowerBound, score > best?.score ?? 0 { best = Candidate(track: n, from: from, to: to, score: score) }
                }
                if let best { candidates.append(best) }
            }
        }
        candidates.sort { ($0.score, $1.track, $1.from) > ($1.score, $0.track, $0.from) }
        // Take the best, then the best that is mostly somewhere else, and so on.
        var taken = GeoGrid<(fix: RouteFix, heading: Double)>(size: 100)
        func take(_ line: [RouteFix]) {
            let t = RouteTrack(fixes: line, times: [], breaks: [])
            for a in stride(from: 0, through: t.meters, by: step / 2) {
                if let p = t.fix(at: a), let q = t.fix(at: min(t.meters, a + step / 2)), a < t.meters { taken.insert((p, RouteMatch.heading(p, q)), at: p) }
            }
        }
        for k in known where k.family == family { take(k.line) }
        var out: [RouteStretch] = []
        for c in candidates {
            guard out.count < maxFound else { break }
            let part = spots[c.track][c.from...c.to]
            let old = part.filter { s in
                var hit = false
                taken.forEachNear(s.fix) { if !hit, RouteMatch.turn($0.heading, s.heading) <= 60, RouteMatch.distance($0.fix, s.fix) <= 100 { hit = true } }
                return hit
            }.count
            guard Double(old) <= 0.3 * Double(part.count) else { continue }
            let line = tracks[c.track].part(from: Double(c.from) * step, to: Double(c.to) * step)
            guard let a = line.first, let b = line.last else { continue }
            let id = "found-" + [a.lat, a.lon, b.lat, b.lon].map { String(Int(($0 * 1_000).rounded())) }.joined(separator: "_")
            guard let s = RouteStretch(id: id, family: family, line: line),
                  tracks.filter({ !s.passes(in: $0).isEmpty }).count >= minUses else { continue }
            take(line)
            out.append(s)
        }
        return out
    }
}
