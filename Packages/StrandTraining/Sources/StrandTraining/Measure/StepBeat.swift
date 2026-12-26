import Foundation

// MARK: - A beat for the step rate (running package, science.md topic 54)
//
// A quiet metronome that nudges somebody towards slightly quicker, shorter steps. The target comes from their own runs and
// lies a few percent above what they do anyway. It beats for a short while, then leaves them alone and listens; it is
// silent in every step of a session that is no running, and while the voice speaks.
//
// It promises nothing about injuries. What is known: at a step rate 5 percent higher the knee took up about a fifth less energy
// on a treadmill, the hip clearly less only at 10 percent (Heiderscheit et al. 2011). The beat here goes up by 3 percent, which
// nobody studied. That any of it prevents injuries has not been shown.
//
// Analysis migration required: no. Nothing here is stored.

public enum StepBeat {
    /// Steps a minute of one recent run, over its running seconds.
    public struct Run: Equatable, Sendable {
        public var day: String
        public var cadence: Double
        public init(day: String, cadence: Double) { self.day = day; self.cadence = cadence }
    }

    public static let days = 42
    public static let minRuns = 3
    /// Below it people walk, above it the sensor counted something else.
    static let plausible = 140.0...210.0
    /// One step up. Assumption: a third to half of what the laboratory studies tried.
    public static let step = 0.03
    /// The usual rate is quick enough from here on: no higher target is offered. Assumption.
    public static let quick = 180.0

    public struct Usual: Codable, Equatable, Sendable {
        public var cadence: Int
        /// 0: the wearer counted it.
        public var runs: Int
    }

    /// The middle of the recent runs; nil with too few of them.
    public static func usual(_ runs: [Run], today: String) -> Usual? {
        let from = StudioDay.add(today, -days)
        let v = runs.filter { $0.day > from && $0.day <= today && plausible.contains($0.cadence) }.map(\.cadence)
        guard v.count >= minRuns, let m = RunFitness.median(v) else { return nil }
        return Usual(cadence: Int(m.rounded()), runs: v.count)
    }

    /// From steps the wearer counted over 30 seconds while running easily: every step, or only those of one foot.
    public static func counted(_ steps: Int, oneFoot: Bool) -> Usual? {
        let c = Double(steps) * (oneFoot ? 4 : 2)
        return plausible.contains(c) ? Usual(cadence: Int(c), runs: 0) : nil
    }

    public enum Aim: String, Codable, CaseIterable, Sendable {
        /// Hold the usual rate when tired; a little quicker.
        case hold, quicker
    }

    /// The rate to beat. A usual rate that has risen moves the target along by itself, so it climbs step by step and never
    /// jumps. Quick steppers are held where they are.
    public static func target(_ u: Usual, aim: Aim) -> Int {
        let c = Double(u.cadence)
        guard aim == .quicker, c < quick else { return u.cadence }
        return Int(min(quick, max(c + 2, c * (1 + step))).rounded())
    }

    /// Whether to beat now.
    public struct Beat: Codable, Equatable, Sendable {
        public enum Quiet: String, Codable, CaseIterable, Sendable {
            /// Paused or over; a step that is no running; the first seconds of a step; the wearer already runs it; the pause
            /// between two spells; the voice speaks.
            case stopped, notRunning, settling, onTarget, listening, voice
        }
        public var target: Int
        /// Seconds between two beats, nil while quiet. One beat for each step, or for every second one.
        public var interval: Double?
        public var quiet: Quiet?
        public var isOn: Bool { interval != nil }
    }

    // Assumptions: a minute of beats, three to try it alone.
    static let settleSeconds = 30, onSeconds = 60, cycleSeconds = 240
    /// Within this share of the target the wearer is there and hears nothing.
    static let close = 0.015

    /// `secondsInStep` counts from the start of the guided step (without a guided session from the start of the run).
    /// `cadence` is the rate of the last ten seconds or so, nil when nothing measures it.
    public static func now(target: Int, running: Bool, paused: Bool, secondsInStep: Int, cadence: Double?, voice: Bool,
                           everySecondStep: Bool = false) -> Beat {
        func quiet(_ q: Beat.Quiet) -> Beat { Beat(target: target, interval: nil, quiet: q) }
        if paused || !plausible.contains(Double(target)) { return quiet(.stopped) }
        if !running { return quiet(.notRunning) }
        if voice { return quiet(.voice) }
        if secondsInStep < settleSeconds { return quiet(.settling) }
        // Slower than a run: a walking break the plan does not know, or a red light.
        if let cadence, cadence < plausible.lowerBound { return quiet(.notRunning) }
        if let cadence, cadence >= Double(target) * (1 - close) { return quiet(.onTarget) }
        guard (secondsInStep - settleSeconds) % cycleSeconds < onSeconds else { return quiet(.listening) }
        return Beat(target: target, interval: (everySecondStep ? 120 : 60) / Double(target), quiet: nil)
    }

    /// Whether a guided step is run: work, steady parts and strides. Warm-up and cool-down are left in peace, recoveries and
    /// walking breaks are no running.
    public static func runs(_ step: GuidedStep?) -> Bool {
        guard let step, let role = step.role else { return false }
        return (role == .work || role == .steady) && step.effort != .recovery
    }
}
