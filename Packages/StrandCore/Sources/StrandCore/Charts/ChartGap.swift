import Foundation
import StrandAnalytics

// Analysis migration required: no. What a chart draws between two readings; no average and no stored value reads it.

/// What a chart shows, as far as its gaps are concerned: how long it may be silent before a line across the silence
/// would claim something nobody measured. The curves of a day follow `CurveGaps`, which knows how fast each of them
/// changes; the values of days, weigh-ins and tests have their own lengths below.
public enum ChartGapKind: String, CaseIterable, Sendable {
    /// Read through the day or the night.
    case pulse, hrv, stress, skinTemperature, breathing, bloodOxygen, movement
    /// A value measured once a night (HRV, resting pulse, breathing, blood oxygen, skin temperature) or a score of a day.
    case daily
    /// What a day adds up to (steps, energy, minutes). A day without it is not the mean of its neighbours.
    case dailyTotal
    /// A weigh-in or a body measure: moves slowly and is taken when the wearer thinks of it.
    case measure
    /// Fitness estimates and tests, weeks apart by nature.
    case slow

    /// The signal of a curve through the day, nil for the kinds that count in days.
    public var signal: CurveGaps.Signal? { self == .pulse ? .heartRate : CurveGaps.Signal(rawValue: rawValue) }

    /// What the gaps of a stored daily value mean, by its catalogue key: totals of a day are never guessed, a fitness
    /// estimate comes weeks apart.
    public static func daily(key: String, unit: String = "") -> ChartGapKind {
        switch key {
        case "vo2max", "vo2max_est", "fitness_age", "vitality": return .slow
        case "weight", "body_fat", "bmi", "lean_mass", "waist": return .measure
        case "steps", "steps_est", "sleep_total_min", "asleep_min", "active_kcal", "basal_kcal", "total_kcal", "strain": return .dailyTotal
        default: return unit == "kcal" || unit == "min" ? .dailyTotal : .daily
        }
    }

    /// How far two readings of this kind lie apart, so each missing one inside a short gap can be read by itself. Nil
    /// where readings come when the wearer takes them, and a gap reads as one.
    public func step(spacing: Int? = nil) -> Int? {
        if signal != nil { return max(spacing ?? 60, 60) }
        return self == .daily || self == .dailyTotal ? 86_400 : nil
    }
}

/// Why nothing was measured, where that is known, in the few words that fit beside a chart. What the store knows comes
/// as a `ValueState`; an empty battery and a value nothing connected measures are the charts' own.
public enum ChartGapReason: String, CaseIterable, Sendable {
    case notWorn, batteryEmpty, notSyncedYet, noSource, moved

    public init?(_ state: ValueState?) {
        switch state {
        case .notWorn: self = .notWorn
        case .notLoaded: self = .notSyncedYet
        case .moved: self = .moved
        case .notSupported, .neverRecorded: self = .noSource
        default: return nil
        }
    }
}

/// What is known about the time a chart covers, for the reason of a gap. All times are Unix seconds.
public struct ChartGapFacts: Equatable, Sendable {
    /// The stretches the store has a reason for (`CurveReasons`).
    public var known: [CurveGaps.Known]
    /// When the strap last reported an all but empty battery and when it answered again, `[start, end)`.
    public var emptyBattery: [Range<Int>]
    /// Whether anything connected can fill this chart at all.
    public var hasSource: Bool

    public init(known: [CurveGaps.Known] = [], emptyBattery: [Range<Int>] = [], hasSource: Bool = true) {
        self.known = known
        self.emptyBattery = emptyBattery
        self.hasSource = hasSource
    }

    public static let none = ChartGapFacts()
}

/// A silence between two readings, or between the last reading and now.
public struct ChartGap: Equatable, Sendable {
    /// The reading before it, and the one after it. An open gap ends where the chart does.
    public let start: Int
    public let end: Int
    /// Short enough to be drawn across, in dashes, and read as estimated.
    public let isEstimated: Bool
    /// Nil where the reason is not known.
    public let reason: ChartGapReason?

    public init(start: Int, end: Int, isEstimated: Bool, reason: ChartGapReason?) {
        self.start = start
        self.end = end
        self.isEstimated = isEstimated
        self.reason = reason
    }
}

/// The ONE place every chart of both phones asks what a short gap is and why a longer one is there. A curve through the
/// day is laid by `CurveGaps.lay`; what counts in days has the lengths of `silence` and `bridge`.
public enum ChartGapRule {
    /// Two readings of a curve further apart than this are never neighbours, whatever the curve's own rhythm says: with
    /// three readings in a day there is no rhythm to go by.
    static let neighbours = 30 * 60

    /// The distance two neighbouring readings may have before anything is missing between them, in seconds.
    static func silence(_ kind: ChartGapKind) -> Int {
        switch kind {
        case .measure: return 15 * 86_400
        case .slow: return 46 * 86_400
        // A day and a half, so a night that began two hours later or a day with 25 hours is no gap.
        default: return 36 * 3_600
        }
    }

    /// The longest distance that is still drawn across, in seconds.
    static func bridge(_ kind: ChartGapKind) -> Int {
        switch kind {
        // Up to two days missing in a row.
        case .daily: return 3 * 86_400 + 12 * 3_600
        case .measure: return 46 * 86_400
        case .slow: return 120 * 86_400
        default: return kind.signal?.bridge ?? 0
        }
    }

    /// The gaps of a series of reading times, ascending. `window` closes the ends: a chart that begins before its first
    /// reading or goes on after its last one is silent there as well, and that silence is never an estimate.
    /// `spacing` is the distance of the readings where the caller thinned them out (a day drawn in ten-minute means).
    public static func gaps(times: [Int], kind: ChartGapKind, window: ClosedRange<Int>? = nil, spacing: Int? = nil,
                            facts: ChartGapFacts = .none) -> [ChartGap] {
        func open(_ from: Int, _ to: Int) -> ChartGap {
            ChartGap(start: from, end: to, isEstimated: false, reason: reason(from: from, to: to, facts: facts))
        }
        guard let first = times.first, let last = times.last else {
            guard let window, window.upperBound > window.lowerBound else { return [] }
            return [open(window.lowerBound, window.upperBound)]
        }
        if let signal = kind.signal {
            return curve(times, signal: signal, window: window ?? first...last, longest: max(neighbours, (spacing ?? 0) * 5 / 2),
                         open: open)
        }
        let limit = max(silence(kind), spacing.map { $0 + $0 / 2 } ?? 0)
        var out: [ChartGap] = []
        if let window, first - window.lowerBound > limit { out.append(open(window.lowerBound, first)) }
        for (a, b) in zip(times, times.dropFirst()) where b - a > limit {
            out.append(b - a <= bridge(kind) ? ChartGap(start: a, end: b, isEstimated: true, reason: nil) : open(a, b))
        }
        if let window, window.upperBound - last > limit { out.append(open(last, window.upperBound)) }
        return out
    }

    /// The stretches of `CurveGaps` that hold no readings. It is asked without the known reasons, because it would also
    /// break the line between readings that follow each other inside a known stretch: while the strap sends the pulse live and
    /// still holds its history, every one of them lies in time "not synced yet". A silence with a reason is never
    /// drawn across here either.
    private static func curve(_ times: [Int], signal: CurveGaps.Signal, window: ClosedRange<Int>, longest: Int,
                              open: (Int, Int) -> ChartGap) -> [ChartGap] {
        let laid = CurveGaps.lay(times.map { .init(ts: $0, value: 0) }, signal: signal, from: window.lowerBound, to: window.upperBound)
        var out: [ChartGap] = []
        for stretch in laid {
            switch stretch.kind {
            case .estimated:
                let gap = open(stretch.from, stretch.to)
                out.append(gap.reason == nil ? ChartGap(start: gap.start, end: gap.end, isEstimated: true, reason: nil) : gap)
            case .empty: out.append(open(stretch.from, stretch.to))
            case .measured:
                for (a, b) in zip(stretch.points, stretch.points.dropFirst()) where b.ts - a.ts > longest { out.append(open(a.ts, b.ts)) }
            }
        }
        // The same at the ends of a curve of a few readings.
        if let first = laid.first, first.kind == .measured, first.from - window.lowerBound > longest { out.insert(open(window.lowerBound, first.from), at: 0) }
        if let last = laid.last, last.kind == .measured, window.upperBound - last.to > longest { out.append(open(last.to, window.upperBound)) }
        return out
    }

    /// The longest distance the line of a curve goes on across, for a curve laid over another one: its own rhythm or a
    /// bridge, whichever these readings have.
    public static func joins(times: [Int], kind: ChartGapKind) -> Int {
        let open = Set(gaps(times: times, kind: kind).filter { !$0.isEstimated }.map(\.start))
        return zip(times, times.dropFirst()).filter { !open.contains($0.0) }.map { $1 - $0 }.max() ?? 0
    }

    /// Why `from..<to` is empty: the known stretch that covers at least half of it. Nil where nothing known explains it.
    public static func reason(from: Int, to: Int, facts: ChartGapFacts) -> ChartGapReason? {
        guard to > from else { return nil }
        guard facts.hasSource else { return .noSource }
        func covers(_ a: Int, _ b: Int) -> Bool { (min(b, to) - max(a, from)) * 2 >= to - from }
        if let known = facts.known.first(where: { covers($0.from, $0.to) }) { return ChartGapReason(known.why) }
        return facts.emptyBattery.contains { covers($0.lowerBound, $0.upperBound) } ? .batteryEmpty : nil
    }

    /// The value a short gap is drawn through at `at`, on the straight line between the readings around it.
    public static func estimate(at: Int, from: (at: Int, value: Double), to: (at: Int, value: Double)) -> Double {
        guard to.at > from.at else { return from.value }
        let share = min(max(Double(at - from.at) / Double(to.at - from.at), 0), 1)
        return from.value + (to.value - from.value) * share
    }
}
