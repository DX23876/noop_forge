import Foundation

// SleepNeedGap.swift — one night's sleep against its need, as a signed gap in whole minutes.
//
// Pure and database-free. The Sleep page states the night in words ("1 h 12 min more than you need") and
// labels its hours-against-need ring in the same minutes; both read this one resolver so the two readouts
// cannot disagree. The tolerance is the sleep-debt ledger's own on-target band (`SleepDebt.onTargetBandMin`),
// so a night that reads "right on your need" is also one that adds no debt.

public enum SleepNeedGap: Equatable, Sendable {
    /// Within `toleranceMin` of the need either way.
    case onNeed
    /// Slept this many minutes more than the need.
    case more(minutes: Int)
    /// Slept this many minutes less than the need.
    case short(minutes: Int)

    /// Minutes either side of the need that still read as meeting it.
    public static let toleranceMin: Double = SleepDebt.onTargetBandMin

    /// The gap for one night, or nil when either figure is missing, non-positive or not finite.
    public static func resolve(asleepMin: Double, needMin: Double) -> SleepNeedGap? {
        guard asleepMin.isFinite, needMin.isFinite, asleepMin > 0, needMin > 0 else { return nil }
        let diff = asleepMin - needMin
        if abs(diff) < toleranceMin { return .onNeed }
        // From the whole minutes the page writes both figures in: 7:15 against 7:57 is 42, never 41.
        let minutes = abs(Int(asleepMin.rounded()) - Int(needMin.rounded()))
        return diff > 0 ? .more(minutes: minutes) : .short(minutes: minutes)
    }

    /// The gap as signed minutes: positive above the need, negative below, zero on it.
    public var signedMinutes: Int {
        switch self {
        case .onNeed: return 0
        case .more(let m): return m
        case .short(let m): return -m
        }
    }
}

/// Where the need falls on a night drawn as one band from bedtime to wake. A night that met it carries the tick where
/// the need was reached; a night that fell short ends before the tick, so the empty rest of the track is what was
/// missing.
public struct SleepNeedMark: Equatable, Sendable {
    /// The share of the track the night itself fills, 1 where the need was met.
    public let night: Double
    /// Where the need stands on the track, 0 to 1.
    public let need: Double

    /// `asleep` are the stretches spent asleep, in the seconds `start` and `end` are given in. Nil without a night or a
    /// need to draw.
    public static func resolve(start: Double, end: Double, asleep: [(start: Double, end: Double)],
                               asleepMin: Double, needMin: Double) -> SleepNeedMark? {
        guard start.isFinite, end.isFinite, end > start, SleepNeedGap.resolve(asleepMin: asleepMin, needMin: needMin) != nil
        else { return nil }
        // In the whole minutes the page writes both figures in, as the gap itself.
        let missing = needMin.rounded() - asleepMin.rounded()
        if missing > 0 {
            let track = end - start + missing * 60
            return SleepNeedMark(night: (end - start) / track, need: 1)
        }
        var left = needMin * 60
        for run in asleep.sorted(by: { $0.start < $1.start }) where run.end > run.start {
            let length = run.end - run.start
            if length >= left {
                return SleepNeedMark(night: 1, need: min(1, max(0, (run.start + left - start) / (end - start))))
            }
            left -= length
        }
        // The stretches hold a little less than the night's own total: the need was met with the last of them.
        return SleepNeedMark(night: 1, need: 1)
    }
}
