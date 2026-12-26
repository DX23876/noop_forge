import Foundation

// Analysis migration required: no. What a chart draws between two readings; no average and no stored value reads it.

/// What a chart shows, as far as its gaps are concerned: how long it may be silent before a line across the silence
/// would claim something nobody measured.
public enum ChartGapKind: String, CaseIterable, Sendable {
    /// The pulse through the day.
    case dayPulse
    /// The pulse, breathing and movement through a night.
    case nightPulse
    /// A value measured once a night (HRV, resting pulse, breathing, blood oxygen, skin temperature) or a score of a day.
    case daily
    /// What a day adds up to (steps, energy, minutes). A day without it is not the mean of its neighbours.
    case dailyTotal
    /// A weigh-in or a body measure: moves slowly and is taken when the wearer thinks of it.
    case measure
    /// Fitness estimates and tests, weeks apart by nature.
    case slow

    /// How far two readings of this kind lie apart, so each missing one inside a short gap can be read by itself. Nil
    /// where readings come when the wearer takes them, and a gap reads as one.
    public func step(spacing: Int? = nil) -> Int? {
        switch self {
        case .daily, .dailyTotal: return 86_400
        case .dayPulse, .nightPulse: return max(spacing ?? 60, 60)
        case .measure, .slow: return nil
        }
    }
}

/// Why nothing was measured, where that is known.
public enum ChartGapReason: String, CaseIterable, Sendable {
    case notWorn, batteryEmpty, notSyncedYet, noSource
}

/// What is known about the time a chart covers, for the reason of a gap. All times are Unix seconds.
public struct ChartGapFacts: Equatable, Sendable {
    /// When the strap lay off the wrist, `[start, end)`.
    public var offWrist: [Range<Int>]
    /// When the strap last reported an all but empty battery and when it answered again, `[start, end)`.
    public var emptyBattery: [Range<Int>]
    /// The newest moment the strap has handed over so far. Nil where no strap feeds the chart.
    public var arrivedUntil: Int?
    /// Whether anything connected can fill this chart at all.
    public var hasSource: Bool

    public init(offWrist: [Range<Int>] = [], emptyBattery: [Range<Int>] = [], arrivedUntil: Int? = nil,
                hasSource: Bool = true) {
        self.offWrist = offWrist
        self.emptyBattery = emptyBattery
        self.arrivedUntil = arrivedUntil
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

/// The ONE place that says what a short gap is and why a longer one is there. Both phones and every chart read it here;
/// another rule for the length or the reason replaces `silence`, `bridge` and `reason` and nothing else.
public enum ChartGapRule {
    /// The distance two neighbouring readings may have before anything is missing between them, in seconds.
    static func silence(_ kind: ChartGapKind) -> Int {
        switch kind {
        case .dayPulse, .nightPulse: return 6 * 60
        // A day and a half, so a night that began two hours later or a day with 25 hours is no gap.
        case .daily, .dailyTotal: return 36 * 3_600
        case .measure: return 15 * 86_400
        case .slow: return 46 * 86_400
        }
    }

    /// The longest distance that is still drawn across, in seconds.
    static func bridge(_ kind: ChartGapKind) -> Int {
        switch kind {
        case .dayPulse: return 20 * 60
        case .nightPulse: return 10 * 60
        // Up to two days missing in a row.
        case .daily: return 3 * 86_400 + 12 * 3_600
        case .dailyTotal: return 0
        case .measure: return 46 * 86_400
        case .slow: return 120 * 86_400
        }
    }

    /// The gaps of a series of reading times, ascending. `window` closes the ends: a chart that begins before its first
    /// reading or goes on after its last one is silent there as well, and that silence is never an estimate.
    /// `spacing` is the distance of the readings where the caller thinned them out (a day drawn in ten-minute means).
    public static func gaps(times: [Int], kind: ChartGapKind, window: ClosedRange<Int>? = nil, spacing: Int? = nil,
                            facts: ChartGapFacts = .none) -> [ChartGap] {
        let limit = max(silence(kind), spacing.map { $0 + $0 / 2 } ?? 0)
        func open(_ from: Int, _ to: Int) -> ChartGap {
            ChartGap(start: from, end: to, isEstimated: false, reason: reason(from: from, to: to, facts: facts))
        }
        guard let first = times.first, let last = times.last else {
            guard let window, window.upperBound > window.lowerBound else { return [] }
            return [open(window.lowerBound, window.upperBound)]
        }
        var out: [ChartGap] = []
        if let window, first - window.lowerBound > limit { out.append(open(window.lowerBound, first)) }
        for (a, b) in zip(times, times.dropFirst()) where b - a > limit {
            if b - a <= max(bridge(kind), 0) {
                out.append(ChartGap(start: a, end: b, isEstimated: true, reason: reason(from: a, to: b, facts: facts)))
            } else {
                out.append(open(a, b))
            }
        }
        if let window, window.upperBound - last > limit { out.append(open(last, window.upperBound)) }
        return out
    }

    /// Why `from..<to` is empty: the first cause that covers at least half of it. Nil where nothing known explains it.
    public static func reason(from: Int, to: Int, facts: ChartGapFacts) -> ChartGapReason? {
        guard to > from else { return nil }
        guard facts.hasSource else { return .noSource }
        let half = (to - from + 1) / 2
        func covered(_ spans: [Range<Int>]) -> Int {
            spans.reduce(0) { $0 + max(0, min($1.upperBound, to) - max($1.lowerBound, from)) }
        }
        if covered(facts.offWrist) >= half { return .notWorn }
        if covered(facts.emptyBattery) >= half { return .batteryEmpty }
        // What lies after the newest handed-over moment is still on the strap.
        if let arrived = facts.arrivedUntil, to - max(from, arrived) >= half { return .notSyncedYet }
        return nil
    }

    /// The value a short gap is drawn through at `at`, on the straight line between the readings around it.
    public static func estimate(at: Int, from: (at: Int, value: Double), to: (at: Int, value: Double)) -> Double {
        guard to.at > from.at else { return from.value }
        let share = min(max(Double(at - from.at) / Double(to.at - from.at), 0), 1)
        return from.value + (to.value - from.value) * share
    }
}
