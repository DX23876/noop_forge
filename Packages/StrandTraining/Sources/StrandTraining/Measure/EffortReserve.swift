import Foundation

// MARK: - The reserve above the lasting power (W' balance)
//
// Critical power is what somebody can hold for long; above it they spend a limited amount of work, called W' in the
// literature, and below it that amount fills up again. This follows the second by second form of the model:
//
//   Skiba PF, Fulford J, Clarke DC, Vanhatalo A, Jones AM 2015. Intramuscular determinants of the ability to recover
//   work capacity above critical power. Eur J Appl Physiol 115:703-713. doi:10.1007/s00421-014-3050-3
//
//   above critical power   d(left)/dt = -(P - CP)
//   below critical power   d(left)/dt = (CP - P) x (W' - left) / W'
//
// The equation was taken from descriptions of the paper, not from its full text (2026-12-26). Seconds of constant power
// are solved exactly, so the step length changes nothing.
//
// Critical power and W' come from one fit of the wearer's own hard efforts (`ThresholdLearning.criticalPower`) and
// belong together: a critical power from elsewhere must not be paired with this W'. A W' out of ordinary rides is
// rough (science.md topics 7 and 30), so screens show it in steps of five percent and with "about".
//
// Analysis migration required: no. Computed when shown.

public struct EffortReserve: Codable, Equatable, Sendable {
    /// Watts that can be held for long.
    public let lastingW: Double
    /// The full reserve, joules.
    public let capacityJ: Double
    /// How many hard efforts it rests on.
    public let efforts: Int

    public init?(lastingW: Double, capacityJ: Double, efforts: Int = 0) {
        guard lastingW.isFinite, lastingW > 0, capacityJ.isFinite, ThresholdLearning.plausibleWPrime.contains(capacityJ) else { return nil }
        self.lastingW = lastingW; self.capacityJ = capacityJ; self.efforts = efforts
    }

    /// From a learned critical power; nil for one found on climbs, which knows no reserve.
    public init?(_ t: LearnedThreshold) {
        guard t.method == .powerMeter, let w = t.reserve else { return nil }
        self.init(lastingW: t.value, capacityJ: w, efforts: t.efforts.count)
    }

    /// The reserve of a wearer from their rides, or why there is none.
    public static func learn(rides: [RideTrace], maxHeartRate: Double?, today: String) -> Result<EffortReserve, ThresholdRefusal> {
        ThresholdLearning.criticalPower(rides: rides, maxHeartRate: maxHeartRate, today: today)
            .flatMap { EffortReserve($0).map(Result.success) ?? .failure(.poorFit) }
    }

    // MARK: Second by second

    public struct Tank: Codable, Equatable, Sendable {
        /// Joules left, 0 to the capacity.
        public internal(set) var leftJ: Double
        /// Work done above critical power after the reserve read empty. More than a little of it means that the wearer
        /// can do more than their stored efforts show.
        public internal(set) var beyondJ = 0.0
    }

    public var full: Tank { Tank(leftJ: capacityJ) }

    /// Goes on by some seconds at a power.
    public func step(_ tank: inout Tank, watts: Double, seconds: Double) {
        guard watts.isFinite, seconds.isFinite, seconds > 0 else { return }
        let over = max(0, watts) - lastingW
        if over > 0 {
            let left = tank.leftJ - over * seconds
            tank.beyondJ += max(0, -left)
            tank.leftJ = max(0, left)
        } else {
            tank.leftJ = capacityJ - (capacityJ - tank.leftJ) * exp(over * seconds / capacityJ)
        }
    }

    /// Seconds a power above the lasting one can still be held; nil for a power that can be held on.
    public func secondsLeft(_ tank: Tank, at watts: Double) -> Double? {
        watts > lastingW ? tank.leftJ / (watts - lastingW) : nil
    }

    // MARK: A ride, running or stored

    /// One hard stretch: from where the reserve began to fall to its lowest point before it filled up again.
    public struct Effort: Codable, Equatable, Sendable {
        public var startTs: Int
        public var endTs: Int
        /// Shares of the full reserve, 0 to 1.
        public var before: Double
        public var after: Double
        public var used: Double { before - after }
        enum CodingKeys: String, CodingKey { case startTs, endTs, before, after }
    }

    public struct Course: Codable, Equatable, Sendable {
        /// Unix second of the first value.
        public var firstTs: Int
        /// The share left after each second, 0 to 1, in thousandths rounded.
        public var left: [Double]
        public var lowest: Double
        public var lowestTs: Int
        public var efforts: [Effort]
        public var tank: Tank
        /// Seconds without a reading, taken as not pedalling.
        public var silentSeconds: Int
        /// Watts of the last second, nil while the meter is silent.
        public var watts: Double?
        /// The stored efforts say too little about this wearer: they went on well past empty.
        public var tooLow: Bool
    }

    /// A meter that says nothing for up to this long keeps its last value; after that the wearer is not pedalling: many
    /// meters stop sending then, and a paused recording has no readings either. Assumption.
    static let holdSeconds = 5
    /// An effort takes at least this share of the full reserve. Assumption.
    static let minUse = 0.10
    /// Work past empty that shows the estimate is too low, as a share of the reserve. Assumption.
    static let beyondShare = 0.10

    /// The reserve along a ride. Live and afterwards are one calculation: live passes `until`, the present second.
    public func course(_ power: SecondGrid, until now: Int? = nil) -> Course? {
        let end = max(power.endTs, min(now ?? power.endTs, power.firstTs + SecondGrid.maxSeconds))
        guard !power.values.isEmpty, end > power.firstTs else { return nil }
        var tank = full, left: [Double] = [], last: (watts: Double, ts: Int)?, silent = 0, shown: Double?
        left.reserveCapacity(end - power.firstTs)
        for ts in power.firstTs..<end {
            if let v = power.value(at: ts), v.isFinite, v >= 0 { last = (v, ts) }
            if let l = last, ts - l.ts <= Self.holdSeconds { shown = l.watts } else { shown = nil; silent += 1 }
            step(&tank, watts: shown ?? 0, seconds: 1)
            left.append((tank.leftJ / capacityJ * 1_000).rounded() / 1_000)
        }
        let low = left.indices.min { left[$0] < left[$1] } ?? 0
        return Course(firstTs: power.firstTs, left: left, lowest: left[low], lowestTs: power.firstTs + low,
                      efforts: Self.efforts(left, firstTs: power.firstTs), tank: tank, silentSeconds: silent, watts: shown,
                      tooLow: tank.beyondJ > Self.beyondShare * capacityJ)
    }

    /// The falls of at least `minUse`, each ending where the reserve has risen by half as much again.
    static func efforts(_ left: [Double], firstTs: Int) -> [Effort] {
        var out: [Effort] = [], top = 0, bottom = 0
        func close() {
            if left[top] - left[bottom] >= minUse {
                out.append(Effort(startTs: firstTs + top, endTs: firstTs + bottom, before: left[top], after: left[bottom]))
            }
        }
        for i in left.indices {
            if left[i] < left[bottom] { bottom = i }
            else if bottom > top, left[i] >= left[bottom] + minUse / 2 { close(); top = i; bottom = i }
            // Before a fall the start moves along with the refilling.
            if bottom == top || left[i] >= left[top], left[i] >= left[top] { top = i; bottom = i }
        }
        if !left.isEmpty { close() }
        return out
    }

    /// The share as a screen shows it: steps of five percent, and 0 only when it is empty.
    public static func shown(_ share: Double) -> Int {
        let p = min(100, max(0, share * 100))
        return p <= 0 ? 0 : max(5, Int((p / 5).rounded()) * 5)
    }
}
