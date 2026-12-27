import Foundation

// CurveGaps.swift: one rule for the gaps in a day's curve.
//
// Every stretch of a curve is measured, estimated across a short gap, or empty with the reason. The rule and the numbers live here once,
// so the pulse of a day, a night and a widget cannot break at different places. An estimate is something to draw and nothing else: it
// carries no points, and `measured` is the only way to numbers for a calculation.
//
// What a gap is. The strap writes one record a second, a ring one reading every few minutes, a watch one about every five. So a gap is
// told from the curve's own rhythm: more than `rhythmFactor` times its median spacing. Two missed readings in a row are a gap, one is not.
//
// How long may be bridged. Think of the signal as wandering around its level and forgetting where it was after its correlation time
// tau (the model `SparseHeartRateFill` already fills Effort with). Between two readings a time g apart the straight line is worst in the
// middle, and its error there is s * sqrt(tanh(g / 2 tau)), s being how far the signal wanders at all. A bridge is drawn while that
// error stays under half of s: the line still knows at least half of what there is to know. That gives g <= 2 tau * atanh(1/4), about half of tau.
//
// Where tau comes from: heart rate from `SparseHeartRateFill.residualMinutes`. The others are assumptions, marked below; there were no
// recordings where this was written. `heldOut` measures the same error on a real recording, so the numbers can be checked and replaced.
//
// Analysis migration required: no. Nothing here is stored or enters a score.

public enum CurveGaps {
    public enum Signal: String, Codable, CaseIterable, Sendable {
        case heartRate, hrv, stress, skinTemperature, breathing, bloodOxygen, movement

        /// Correlation time in minutes, nil for a signal no line may be drawn through.
        public var tauMinutes: Double? {
            switch self {
            case .heartRate: return SparseHeartRateFill.residualMinutes
            // Assumption: a windowed RMSSD averages two to ten minutes, so it cannot change faster than about its longest window.
            case .hrv: return 10
            // Each point is a whole hour of data, read every half hour: neighbours share half of it. One missing point may be bridged.
            case .stress: return 120
            // Assumption: skin warms and cools over tens of minutes.
            case .skinTemperature: return 40
            // Assumption: breathing changes with the sleep stage, which holds for about ten minutes.
            case .breathing: return 10
            // Read for half a minute about every 19 minutes, and a drop lasts well under a minute: what lies between is unknown.
            case .bloodOxygen: return nil
            // Counted, not read. A minute without a count is not half of its neighbours.
            case .movement: return nil
            }
        }

        /// The longest gap that is bridged, in seconds.
        public var bridge: Int { Int((tauMinutes.map { 2 * $0 * atanh(maxErrorShare * maxErrorShare) } ?? 0) * 60) }
        /// Whether neighbouring readings are joined at all, or stand as single dots.
        public var joins: Bool { self != .bloodOxygen }
    }

    /// The largest error in the middle of a bridge, as a share of how far the signal wanders.
    public static let maxErrorShare = 0.5
    public static let rhythmFactor = 2.5

    public struct Point: Codable, Equatable, Sendable {
        public var ts: Int
        public var value: Double
        public init(ts: Int, value: Double) { self.ts = ts; self.value = value }
    }

    /// A stretch for which the app knows why nothing was measured.
    public struct Known: Codable, Equatable, Sendable {
        public var from: Int, to: Int
        public var why: ValueState
        public init(from: Int, to: Int, why: ValueState) { self.from = from; self.to = to; self.why = why }
    }

    public struct Stretch: Encodable, Equatable, Sendable {
        public enum Kind: String, Encodable, Sendable { case measured, estimated, empty }
        public var kind: Kind
        public var from: Int, to: Int
        /// The readings of a measured stretch. Empty for the other two: nothing was measured there.
        public var points: [Point] = []
        /// The ends of the line to draw across an estimated stretch.
        public var line: [Double] = []
        /// Why a stretch is empty, or `estimated`.
        public var why: ValueState?
    }

    /// Lays a curve from `from` to `to` (for the day in progress: now). `known` are the stretches the app has a reason for; such a stretch is never
    /// bridged, however short: a strap in a drawer measured nothing to draw a line to. Points outside the window are left out.
    public static func lay(_ points: [Point], signal: Signal, from: Int, to: Int, known: [Known] = []) -> [Stretch] {
        guard to > from else { return [] }
        let p = points.filter { $0.ts >= from && $0.ts <= to && $0.value.isFinite }.sorted { $0.ts < $1.ts }
        func empty(_ a: Int, _ b: Int) -> Stretch { Stretch(kind: .empty, from: a, to: b, why: reason(a, b, known) ?? .unclear) }
        guard !p.isEmpty else { return [empty(from, to)] }
        let most = joinedUpTo(p)
        var out: [Stretch] = []
        if p[0].ts - from > most { out.append(empty(from, p[0].ts)) }
        var run = [p[0]]
        func close() { out.append(Stretch(kind: .measured, from: run[0].ts, to: run[run.count - 1].ts, points: run)) }
        for (a, b) in zip(p, p.dropFirst()) {
            let gap = b.ts - a.ts
            let told = reason(a.ts, b.ts, known)
            if signal.joins, gap <= most, told == nil { run.append(b); continue }
            // Dots stand alone, and what lies between two of them at their usual distance is no gap to explain.
            if !signal.joins, gap <= most { run.append(b); continue }
            close(); run = [b]
            if told == nil, gap <= signal.bridge { out.append(Stretch(kind: .estimated, from: a.ts, to: b.ts, line: [a.value, b.value], why: .estimated(.neighbours))) }
            else { out.append(empty(a.ts, b.ts)) }
        }
        close()
        if to - p[p.count - 1].ts > most { out.append(empty(p[p.count - 1].ts, to)) }
        return out
    }

    /// The readings a calculation may use.
    public static func measured(_ s: [Stretch]) -> [Point] { s.flatMap(\.points) }

    /// Up to which distance two readings are neighbours in this curve's own rhythm.
    static func joinedUpTo(_ p: [Point]) -> Int {
        let d = zip(p, p.dropFirst()).map { $1.ts - $0.ts }.sorted()
        guard !d.isEmpty else { return 0 }
        // A single second lost out of a one second stream is no gap anyone can see.
        return max(30, Int(Double(d[d.count / 2]) * rhythmFactor))
    }

    /// The reason that covers most of a gap, when it covers at least half of it or five minutes.
    static func reason(_ a: Int, _ b: Int, _ known: [Known]) -> ValueState? {
        func over(_ k: Known) -> Int { max(0, min(b, k.to) - max(a, k.from)) }
        guard let k = known.max(by: { over($0) < over($1) }), over(k) > 0, over(k) * 2 >= b - a || over(k) >= 300 else { return nil }
        return k.why
    }

    /// How far off a bridge of `gap` seconds would have been on a real recording: every stretch that long is taken out and compared with the
    /// line. The result is the usual error in the middle as a share of the signal's own spread; the rule allows `maxErrorShare`. Nil with
    /// fewer than 20 stretches.
    public static func heldOut(_ points: [Point], gap: Int) -> Double? {
        let p = points.sorted { $0.ts < $1.ts }
        guard p.count > 40, gap > 0 else { return nil }
        let most = joinedUpTo(p), mean = p.reduce(0) { $0 + $1.value } / Double(p.count)
        let spread = (p.reduce(0) { $0 + ($1.value - mean) * ($1.value - mean) } / Double(p.count)).squareRoot()
        guard spread > 0 else { return nil }
        // Where a run without gaps begins, for every reading.
        var start = 0, starts = [Int](repeating: 0, count: p.count)
        for i in 1..<p.count { if p[i].ts - p[i - 1].ts > most { start = i }; starts[i] = start }
        var errors: [Double] = [], a = 0, m = 0
        for b in p.indices {
            while p[b].ts - p[a].ts > gap { a += 1 }
            guard p[b].ts - p[a].ts >= gap - most, starts[b] <= a, b > a + 1 else { continue }
            let middle = (p[a].ts + p[b].ts) / 2
            m = max(m, a); while p[m].ts < middle { m += 1 }
            let line = p[a].value + (p[b].value - p[a].value) * Double(p[m].ts - p[a].ts) / Double(p[b].ts - p[a].ts)
            errors.append((p[m].value - line) * (p[m].value - line))
        }
        guard errors.count >= 20 else { return nil }
        return (errors.reduce(0, +) / Double(errors.count)).squareRoot() / spread
    }
}
