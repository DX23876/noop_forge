import Foundation

// MARK: - What way a planned session asks for
//
// Its length from the plan's own steps, its kind from what they are. The shares are assumptions, tried out in the trial for
// routes without network.
//
// Analysis migration required: no.

public struct SessionWay: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case recovery, easy, long, steady, intervals, hills }

    public var kind: Kind
    /// `.running` or `.cycling`.
    public var family: PlannedDay.Family
    /// nil when the plan gives minutes and the wearer's pace is not known.
    public var meters: Double?
    /// nil when the plan gives metres and the pace is not known.
    public var seconds: Double?

    /// A session with its length in one number, for a plan without steps. nil without a length or for another sport.
    public init?(_ kind: Kind, _ family: PlannedDay.Family, meters: Double? = nil, seconds: Double? = nil, easyMetersPerSecond easy: Double? = nil) {
        guard Self.families.contains(family) else { return nil }
        func usable(_ v: Double?) -> Double? { v.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } }
        guard usable(meters) != nil || usable(seconds) != nil else { return nil }
        self.kind = kind; self.family = family
        let speed = usable(easy).map { $0 * Self.speed(Self.effort(kind), family) }
        self.meters = usable(meters) ?? usable(seconds).flatMap { s in speed.map { s * $0 } }
        self.seconds = usable(seconds) ?? usable(meters).flatMap { m in speed.map { m / $0 } }
    }

    /// nil for a session that needs no way of its own: another sport, a treadmill, strength, a race with its course.
    public init?(_ s: StudioSession, easyMetersPerSecond easy: Double? = nil) {
        guard let kind = Self.kind(of: s), case .endurance(let e) = s.content else { return nil }
        self.kind = kind; family = s.family
        let speed = easy.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        var meters = 0.0, seconds = 0.0, metersKnown = true, secondsKnown = true
        for step in e.flattened {
            // A walking break is walked, whatever the wearer's running speed.
            let pace = speed.map { step.cue == StudioCue.walkBreak ? min($0, Self.walking) : $0 * Self.speed(step.target?.effort ?? .easy, s.family) }
            switch step.length {
            case .meters(let m):
                meters += m
                if let pace { seconds += m / pace } else { secondsKnown = false }
            case .open: break
            default:
                let t = Self.seconds(step)
                seconds += t
                if let pace { meters += t * pace } else { metersKnown = false }
            }
        }
        // Steps without any length: the session's own minutes.
        if meters <= 0, seconds <= 0, s.minutes > 0 {
            seconds = Double(s.minutes) * 60
            if let speed { meters = seconds * speed * Self.speed(s.effort, s.family) } else { metersKnown = false }
        }
        self.meters = metersKnown && meters > 0 ? meters : nil
        self.seconds = secondsKnown && seconds > 0 ? seconds : nil
        if self.meters == nil, self.seconds == nil { return nil }
    }

    /// Ten minutes a kilometre, as `WalkBreaks.averagePace` counts it (assumption).
    static let walking = 1_000.0 / 600

    public static let families: Set<PlannedDay.Family> = [.running, .cycling]

    public static func kind(of s: StudioSession) -> Kind? {
        guard families.contains(s.family), !s.isRace, !StudioRuns.isOnTreadmill(s), case .endurance(let e) = s.content else { return nil }
        let steps = e.flattened
        if steps.contains(where: { $0.cue == StudioCue.uphill }) { return .hills }
        // Blocks with breaks in between, the short ones: longer blocks are an even effort on an even way.
        let blocks = steps.filter { $0.role == .work && ($0.target?.effort ?? .easy).isHard }
        if blocks.count >= 3, blocks.allSatisfy({ seconds($0) <= 360 }) { return .intervals }
        if !blocks.isEmpty || steps.contains(where: { ($0.target?.effort ?? .easy) >= .steady && $0.role != .strides && seconds($0) >= 300 }) { return .steady }
        if s.reasons.contains(.keyLongSession) { return .long }
        return s.effort == .recovery || s.reasons.contains(.recoveryDay) ? .recovery : .easy
    }

    /// Speed against easy speed for each effort. A ride's speed changes less, since the air holds back more the faster it goes.
    public static func speed(_ effort: StudioEffort, _ family: PlannedDay.Family) -> Double {
        let run: Double = switch effort {
        case .recovery: 0.94
        case .easy: 1
        case .steady: 1.07
        case .tempo: 1.15
        case .threshold: 1.22
        case .hard: 1.32
        case .sprint: 1.6
        }
        return family == .running ? run : 1 + (run - 1) * 0.6
    }

    /// The effort a session of a kind has on average, warm-up and breaks included.
    static func effort(_ kind: Kind) -> StudioEffort {
        switch kind { case .recovery: return .recovery; case .easy, .long, .hills: return .easy; case .steady, .intervals: return .steady }
    }

    private static func seconds(_ step: StudioStep) -> Double {
        switch step.length {
        case .seconds(let s): return Double(s)
        case .untilHeartRateBelow(_, let most): return Double(most) * 0.75
        case .meters(let m): return m / 3
        case .open: return 0
        }
    }
}
