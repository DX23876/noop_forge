import Foundation

// MARK: - Training Studio: playing a guided script
//
// The one state machine that walks a `GuidedScript` while a session runs, so iPhone, watch and Android advance steps,
// fire cues and end recoveries identically; the screens only feed it time, distance and heart rate and draw what it
// says. It never reads a clock itself: the caller passes elapsed seconds (the readout rule's one supplied clock).
//
// Analysis migration required: no.

public struct GuidedPlayer: Equatable, Sendable {
    /// What the screen shows and says after a tick.
    public struct Event: Equatable, Sendable {
        public var cue: GuidedStep.Cue
        public var haptic: GuidedStep.Haptic
        public var stepIndex: Int
    }

    public let steps: [GuidedStep]
    public let marks: [GuidedScript.Mark]
    /// The step being done; `steps.count` once the session is over.
    public private(set) var current: Int
    /// Seconds and metres into the current step.
    public private(set) var stepSeconds: Int
    public private(set) var stepMeters: Double
    /// Seconds the session has run, pauses excluded.
    public private(set) var totalSeconds: Int
    public private(set) var paused: Bool
    /// Marks already fired in the current step, by their position in `marks`.
    private var fired: Set<Int>
    /// The pace hint showing now (for the regulation's hysteresis).
    public private(set) var paceHint: GuidedStep.Cue?

    public init(steps: [GuidedStep]) {
        self.steps = steps
        self.marks = GuidedScript.marks(for: steps)
        self.current = 0
        self.stepSeconds = 0
        self.stepMeters = 0
        self.totalSeconds = 0
        self.paused = false
        self.fired = []
        self.paceHint = nil
    }

    public var isFinished: Bool { current >= steps.count || steps[current].startCue == .done }
    public var step: GuidedStep? { steps.indices.contains(current) ? steps[current] : nil }
    public var next: GuidedStep? { steps.indices.contains(current + 1) ? steps[current + 1] : nil }

    /// Seconds left in a timed step (or a heart-rate recovery's cap), nil for distance, open and strength steps.
    public var secondsLeft: Int? {
        switch step?.length {
        case .seconds(let n): return max(0, n - stepSeconds)
        case .untilHeartRateBelow(_, let cap): return max(0, cap - stepSeconds)
        default: return nil
        }
    }

    /// Metres left in a distance step.
    public var metersLeft: Double? {
        if case .meters(let m) = step?.length { return max(0, m - stepMeters) }
        return nil
    }

    /// The first event: the session's start cue.
    public func startEvent() -> Event? {
        step.map { Event(cue: $0.startCue, haptic: $0.haptic, stepIndex: $0.index) }
    }

    public mutating func setPaused(_ value: Bool) { paused = value }

    /// Advances by `seconds` and `meters` with the latest heart rate and smoothed pace (s/km). Returns the events to
    /// show and say, in order: marks inside the step, a pace hint change, and the next step's start when this one ends.
    public mutating func tick(seconds: Int, meters: Double = 0, heartRate: Int? = nil,
                              paceSecondsPerKm: Double? = nil) -> [Event] {
        guard !paused, !isFinished, seconds >= 0, let now = step else { return [] }
        stepSeconds += seconds
        totalSeconds += seconds
        stepMeters += max(0, meters)
        var events: [Event] = []

        for (i, mark) in marks.enumerated() where mark.stepIndex == now.index && !fired.contains(i) {
            let due = mark.atSecond.map { stepSeconds >= $0 } ?? mark.atMeters.map { stepMeters >= $0 } ?? false
            if due {
                fired.insert(i)
                events.append(Event(cue: mark.cue, haptic: mark.haptic, stepIndex: now.index))
            }
        }

        if let pace = paceSecondsPerKm, let band = now.paceBand {
            let hint = SessionRegulation.paceFeedback(current: pace, band: band, previous: paceHint)
            if hint != paceHint, let hint, hint != .holdIt || paceHint != nil {
                events.append(Event(cue: hint, haptic: .tap, stepIndex: now.index))
            }
            paceHint = hint
        }

        if stepEnded(now, heartRate: heartRate) { events.append(contentsOf: advance()) }
        return events
    }

    /// Ends the current step now (the wearer pressed Next, or a strength set was logged).
    public mutating func skip() -> [Event] {
        guard !isFinished else { return [] }
        return advance()
    }

    private func stepEnded(_ s: GuidedStep, heartRate: Int?) -> Bool {
        switch s.length {
        case .seconds(let n): return stepSeconds >= n
        case .meters(let m): return stepMeters >= m
        case .untilHeartRateBelow:
            return SessionRegulation.recoveryDone(heartRate: heartRate, step: s.length, elapsedS: stepSeconds) != .running
        case .open: return false
        }
    }

    private mutating func advance() -> [Event] {
        current += 1
        stepSeconds = 0
        stepMeters = 0
        fired = []
        paceHint = nil
        guard let s = step else { return [] }
        return [Event(cue: s.startCue, haptic: s.haptic, stepIndex: s.index)]
    }
}
