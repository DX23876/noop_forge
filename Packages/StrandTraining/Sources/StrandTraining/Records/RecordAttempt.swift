import Foundation

// MARK: - The record while it is run
//
// The distance is measured from the moment the wearer says "now", after the warm-up. The reading compares with an even
// pace: seconds ahead or behind, and the pace the rest needs. It is a guide only; the best time itself is read from the
// recorded route afterwards, as for every run.
//
// Analysis migration required: no.

public struct RecordAttempt: Codable, Equatable, Sendable {
    /// The day of the call this belongs to.
    public var day: String
    public var meters: Double
    public var under: Double
    /// Distance and moving time of the workout when the wearer said "now"; nil during the warm-up.
    public var fromM: Double?
    public var fromS: Double?

    public init(day: String, meters: Double, under: Double) { self.day = day; self.meters = meters; self.under = under }

    public init?(_ call: RecordCall) {
        guard case .run(let meters, let under) = call.goal, meters > 0, under > 0 else { return nil }
        self.init(day: call.day, meters: meters, under: under)
    }

    /// Seconds per kilometre of an even pace.
    public var paceS: Double { under / (meters / 1_000) }

    public mutating func begin(distanceM: Double, movingS: Double) { fromM = distanceM; fromS = movingS }
    public mutating func again() { fromM = nil; fromS = nil }

    public struct Reading: Codable, Equatable, Sendable {
        public var leftM: Double, spentS: Double
        /// Positive: faster than an even pace. Nil over the first stretch, where a position says too little.
        public var aheadS: Double?
        /// The pace the rest needs, seconds per kilometre; nil when it is no longer possible or done.
        public var needsS: Double?
        public var share: Double
        /// The distance is run; `spentS` stops there.
        public var done: Bool
    }

    /// Too short to compare: a satellite position is off by some metres.
    static let settleM = 150.0
    /// Nobody runs faster than this; a goal that would need it is gone for today.
    static let fastestS = 140.0

    /// Nil before the start of the attempt.
    public func reading(distanceM: Double, movingS: Double) -> Reading? {
        guard let fromM, let fromS, distanceM.isFinite, movingS.isFinite else { return nil }
        let run = max(0, distanceM - fromM), spent = max(0, movingS - fromS)
        let done = run >= meters
        let left = max(0, meters - run)
        let ahead: Double? = run >= Self.settleM ? run / meters * under - spent : nil
        var needs: Double?
        if !done, left > 0 {
            let pace = (under - spent) / (left / 1_000)
            // Over the last metres the figure jumps around and helps nobody.
            if pace >= Self.fastestS, left >= 100 { needs = pace }
        }
        return Reading(leftM: left, spentS: spent, aheadS: ahead, needsS: needs, share: min(1, run / meters), done: done)
    }
}
