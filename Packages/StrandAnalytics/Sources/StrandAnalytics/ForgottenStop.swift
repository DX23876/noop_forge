import Foundation
import WhoopProtocol

/// Whether a workout was left running after it was over, and when it really ended.
///
/// Only the end of the workout is looked at. It counts as rest when the pulse has come back near the wearer's resting level
/// and stays there to the very end, and nothing says that they moved or trained. So a long break between heavy sets, the
/// breaks of an interval session or a coffee stop on a ride are never it: training goes on after them.
///
/// This suggests and never cuts. What is not known is said (`Suggestion.motionKnown`): a WHOOP 4.0 stores motion only now and
/// then, and the pulse alone cannot tell a rest from a very easy way home. Then the rest has to be longer before anything is
/// suggested, and the end is told as less certain.
///
/// Every limit here is an assumption, checked on made-up sessions only.
///
/// Analysis migration required: no. Nothing is stored and nothing is scored from it.
public enum ForgottenStop {
    public struct Suggestion: Codable, Equatable, Sendable {
        /// Where the workout is suggested to end, on a whole minute from its start.
        public var endTs: Int
        /// The last moment that was surely training, and the first that was surely rest. The real end lies between.
        public var earliestTs: Int
        public var latestTs: Int
        /// Minutes of rest at the end.
        public var restMinutes: Int
        /// Something besides the pulse says that nobody moved: the strap, the position, a sensor on the bicycle or the shoe.
        public var motionKnown: Bool
    }

    /// Why nothing is suggested. For a log and for tests: the page shows nothing.
    public enum Reason: String, Codable, CaseIterable, Sendable {
        case tooShort, noRestingHeartRate, noHeartRate
        /// The pulse never rose clearly above rest, so its fall says nothing.
        case neverWorked
        /// The end is no rest, or a short one.
        case trained
    }

    public enum Outcome: Equatable, Sendable { case suggest(Suggestion), nothing(Reason) }

    public struct Input: Sendable {
        public var startTs: Int
        public var endTs: Int
        public var restingHR: Double?
        public var hr: [HRSample]
        /// The strap's motion, as stored.
        public var motion: [GravitySample]
        /// Strength training: its breaks are long, so its rest has to be longer.
        public var isStrength: Bool
        /// The last moment something measured the wearer going: speed, cadence, power, the position. nil when nothing did.
        public var lastMovingTs: Int?
        /// Whether that source was still measuring at the end of the workout.
        public var movingKnownToEnd: Bool
        /// The last thing the wearer did in the workout: a set ticked off, a lap pressed.
        public var lastActionTs: Int?

        public init(startTs: Int, endTs: Int, restingHR: Double?, hr: [HRSample], motion: [GravitySample] = [], isStrength: Bool = false,
                    lastMovingTs: Int? = nil, movingKnownToEnd: Bool = false, lastActionTs: Int? = nil) {
            self.startTs = startTs; self.endTs = endTs; self.restingHR = restingHR; self.hr = hr; self.motion = motion; self.isStrength = isStrength
            self.lastMovingTs = lastMovingTs; self.movingKnownToEnd = movingKnownToEnd; self.lastActionTs = lastActionTs
        }
    }

    /// Below this share of the way from resting to working pulse is rest, above the other is training.
    static let restShare = 0.4, workShare = 0.6
    /// The working pulse lies at least this far above rest, or the session was too gentle to read.
    static let leastRise = 25.0
    /// So many of the hardest minutes say what the working pulse was. A short run has as many, a climb of the stairs has not.
    static let hardestMinutes = 16
    /// Minutes of rest before anything is said. A heavy set is seldom followed by more than five to eight.
    static let restMinutes = 10, strengthRestMinutes = 15
    /// On top when nothing but the pulse tells it.
    static let extraWithoutMotion = 10
    /// Shares of the resting minutes that must be quiet, carry heart rate, and carry motion to call it known.
    static let quietShare = 0.85, pulseShare = 0.7, motionShare = 0.6
    /// Readings in a minute that make its motion known. A WHOOP 4.0 often stores fewer.
    static let motionReadings = 10
    /// The longest stretch inside the rest that may be restless: up for a glass of water.
    static let restlessMinutes = 3

    public static func check(_ x: Input) -> Outcome {
        let minutes = (x.endTs - x.startTs) / 60
        guard minutes >= 20 else { return .nothing(.tooShort) }
        guard let resting = x.restingHR, resting > 25 else { return .nothing(.noRestingHeartRate) }

        var beats = [[Double]](repeating: [], count: minutes)
        for s in x.hr where s.ts >= x.startTs { let m = (s.ts - x.startTs) / 60; if m < minutes { beats[m].append(Double(s.bpm)) } }
        let pulse = beats.map { b in b.isEmpty ? nil : b.sorted()[b.count / 2] }
        let known = pulse.compactMap { $0 }.sorted()
        guard known.count >= minutes / 3 else { return .nothing(.noHeartRate) }
        // The working level: the middle of the hardest minutes. A share of the whole recording would lie on the sofa after a night.
        let work = known[known.count - 1 - min(hardestMinutes, known.count / 2) / 2]
        guard work - resting >= leastRise else { return .nothing(.neverWorked) }
        let calm = resting + restShare * (work - resting), busy = resting + workShare * (work - resting)

        var moved = [[Double]](repeating: [], count: minutes)
        for p in WorkoutDetector.activitySeries(x.motion).dropFirst() where p.ts >= x.startTs {
            let m = (p.ts - x.startTs) / 60
            if m < minutes { moved[m].append(p.intensity) }
        }
        let motion = moved.map { $0.count >= motionReadings ? $0.reduce(0, +) / Double($0.count) : nil }

        // Minute by minute from the end, for as long as it is rest.
        let floor = [x.lastMovingTs, x.lastActionTs].compactMap { $0 }.max().map { max(0, ($0 - x.startTs + 59) / 60) } ?? 0
        var first = minutes, restless = 0, m = minutes - 1
        while m >= floor {
            let up = (pulse[m].map { $0 > calm } ?? false) || (motion[m].map { $0 >= WorkoutDetector.motionThreshold } ?? false)
            if pulse[m].map({ $0 >= busy }) ?? false { break }
            restless = up ? restless + 1 : 0
            if restless > restlessMinutes { break }
            if !up, pulse[m] != nil { first = m }
            m -= 1
        }
        let rest = first..<minutes
        guard !rest.isEmpty else { return .nothing(.trained) }
        let measured = rest.filter { pulse[$0] != nil }.count
        // A strap that was taken off has no pulse at all. That is no rest that could be read.
        guard Double(measured) >= pulseShare * Double(rest.count) else { return .nothing(.noHeartRate) }
        let quiet = rest.filter { i in !((pulse[i].map { $0 > calm } ?? false) || (motion[i].map { $0 >= WorkoutDetector.motionThreshold } ?? false)) }.count
        let motionKnown = x.movingKnownToEnd || Double(rest.filter { motion[$0] != nil }.count) >= motionShare * Double(rest.count)
        let least = (x.isStrength ? strengthRestMinutes : restMinutes) + (motionKnown ? 0 : extraWithoutMotion)
        guard rest.count >= least, Double(quiet) >= quietShare * Double(rest.count) else { return .nothing(.trained) }

        // The end lies between the last minute that was work and the first of rest; the pulse needs a while to come down.
        let lastWork = pulse[..<first].lastIndex { $0.map { $0 >= busy } ?? false }.map { $0 + 1 } ?? 0
        // Where the way ended is known when something measured it to the end; the pulse lags behind it.
        let arrived = x.lastMovingTs != nil && x.movingKnownToEnd
        let early = min(first, arrived ? floor : max(lastWork, floor))
        // Else the cool-down belongs to the workout, up to half of the time in between.
        let end = max(1, arrived ? early : early + (first - early + 1) / 2)
        return .suggest(Suggestion(endTs: x.startTs + end * 60, earliestTs: x.startTs + early * 60, latestTs: x.startTs + first * 60, restMinutes: rest.count,
                                   motionKnown: motionKnown))
    }
}
