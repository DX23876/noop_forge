import Foundation

// MARK: - What you could run (running package, science.md topic 50)
//
// Times for the usual distances from the wearer's own runs. There is one answer to "what is this runner's level", and
// `RunBasis.pick` gives it: to this forecast, to the race page and to the plan's own race time. The time itself comes
// from the course model on a level course (`EnduranceRace.levelTime`), so the forecast can never name another time than
// the race planner does for the same race without its course and weather.
//
// An estimated VO2max is never read here. Without hard efforts the fastest stretch of a recent run stands in, with a
// wide range, and a distance far beyond anything run lately gets no time at all.
//
// Analysis migration required: no. Computed when shown, stored nowhere.

/// The fastest stretch of a distance inside one recent run (`BestTimes.Mark`).
public struct RunShown: Codable, Equatable, Hashable, Sendable {
    public var sessionId: String
    public var day: String
    public var distanceM: Double
    public var seconds: Double
    /// The pulse over the stretch was high enough for a hard effort; nil when no pulse was recorded.
    public var hard: Bool?

    public init(sessionId: String, day: String, distanceM: Double, seconds: Double, hard: Bool?) {
        self.sessionId = sessionId; self.day = day; self.distanceM = distanceM; self.seconds = seconds; self.hard = hard
    }

    /// Mean pulse over the stretch, as a share of the maximum, from which it counts as hard. Assumption: about the pulse
    /// of a pace that can be held for an hour.
    public static let hardPulse = 0.85
    /// A hard stretch inside a training run is still no race: read as it is, with a wider range. Assumption.
    static let hardSpread = 0.05
    /// A stretch that was not hard, or nobody knows: a race is taken to be this much faster, and the range reaches from
    /// the time shown to twice that. Assumption; it is meant to be wide.
    static let easyGain = 0.06, easySpread = 0.07

    public var reference: RunReference {
        hard == true ? RunReference(distanceM: distanceM, seconds: seconds, spread: Self.hardSpread)
            : RunReference(distanceM: distanceM, seconds: seconds * (1 - Self.easyGain), spread: Self.easySpread)
    }
}

/// What a runner's level is read from.
public enum RunBasis: Equatable, Sendable {
    /// A result the wearer named with a race.
    case stated(RunReference)
    /// Critical speed, from near-maximal stretches of their own runs (`AthleteModel.criticalSpeed`) or a threshold they
    /// accepted; `efforts` is how many it rests on, 0 when the wearer set it.
    case efforts(RunReference, efforts: Int)
    /// The best recent run.
    case shown(RunReference, RunShown)

    public var reference: RunReference {
        switch self { case .stated(let r), .efforts(let r, _), .shown(let r, _): return r }
    }

    /// The one resolver: the wearer's own word, then hard efforts, then the best of what recent runs show.
    public static func pick(known: RunReference?, profile: AthleteProfile, shown: [RunShown]) -> RunBasis? {
        if let known, known.isUsable { return .stated(known) }
        if let cs = profile.criticalSpeed, let r = RunReference.criticalSpeed(EnduranceRace.widened(cs)) {
            return .efforts(r, efforts: cs.observations)
        }
        return best(shown).map { .shown($0.reference, $0) }
    }

    /// The stretch that promises the fastest 10 km; of two alike the longer one.
    static func best(_ shown: [RunShown]) -> RunShown? {
        shown.compactMap { s in RunTime.predict(distanceM: 10_000, from: s.reference).map { (s, $0.valueS) } }
            .min { ($0.1, -$0.0.distanceM) < ($1.1, -$1.0.distanceM) }?.0
    }
}

public enum RunOutlook {
    public static let distances = [5_000, 10_000, RunTime.halfM, RunTime.marathonM]
    /// Runs of this many weeks count, as for critical speed.
    public static let weeks = StudioConstants.csWindowWeeks
    /// A distance up to this many times the longest recent run gets a time. Beyond it the legs and the food decide, and
    /// no run has shown anything about either. Assumption: 9.6 km for a half marathon, 19.2 km for a marathon.
    public static let reach = 2.2

    public struct Row: Equatable, Sendable, Codable {
        public var distanceM: Double
        /// nil: too far beyond anything run lately.
        public var time: TimeRange?
        /// The longest run that would open this distance, metres; nil when it is open.
        public var needsM: Double?
        /// Set when the active plan races this distance: the row then repeats the plan's race.
        public var goalId: String?
    }

    public enum Reading: Equatable, Sendable {
        /// Open warning signs: no times, as on the race page.
        case stopped
        /// No run with a position lately and no result named.
        case nothing
        case rows([Row], basis: RunBasis, longestM: Double)
    }

    /// `race` is the race of the followed plan, whose own answers count for its distance and whose result counts for all.
    public static func read(profile: AthleteProfile, shown: [RunShown], longestM: Double, race: StudioGoal? = nil,
                            stopped: Bool = false) -> Reading {
        if stopped { return .stopped }
        let known = race?.race?.known
        guard let basis = RunBasis.pick(known: known, profile: profile, shown: shown) else { return .nothing }
        // A named result was run as well.
        let longest = max(longestM, known.flatMap { $0.isUsable ? $0.distanceM : nil } ?? 0, shown.map(\.distanceM).max() ?? 0)
        let rows = distances.map { d -> Row in
            guard d <= longest * reach else { return Row(distanceM: d, time: nil, needsM: d / reach, goalId: nil) }
            var goal = StudioGoal(id: "outlook", kind: .race, family: .running, distanceM: d)
            goal.race = RaceSetup(known: known)
            var own: String?
            if let race, race.kind == .race, race.multisport == nil, race.family ?? .running == .running,
               race.race?.trail != true, let at = race.distanceM, abs(at / d - 1) < 0.01 {
                goal = race; own = race.id
            }
            return Row(distanceM: d, time: EnduranceRace.levelTime(goal, profile: profile, shown: shown), needsM: nil, goalId: own)
        }
        return .rows(rows, basis: basis, longestM: longest)
    }
}
