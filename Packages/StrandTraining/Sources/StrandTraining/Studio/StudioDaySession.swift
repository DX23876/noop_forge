import Foundation

// MARK: - Training Studio: one session for today without a plan
//
// For people who follow no plan: one concrete session (what, how long, how hard, why), two others in its place and rest as
// a full answer. It decides nothing about the day: the morning advice does (`MorningAdvice`), and this turns that advice and
// its offers into something to start. So it can never say "go" on a day the advice says "rest", never fills a lane the
// advice holds back and never asks for more minutes than the advice's own offer.
//
// What it adds (assumptions): the lane that waited longer goes first; a session takes the wearer's usual length, never more
// than a tenth above their longest of the last four weeks; a hard one only on a day the advice says push, two clear days
// after the last hard one and with six sessions of that sport in four weeks behind it.
//
// Analysis migration required: no. Read and offered, stored nowhere.

public enum StudioDaySession {
    /// What the wearer does of one endurance family lately.
    public struct Usual: Equatable, Sendable {
        public var family: PlannedDay.Family
        /// Sessions, the usual and the longest length in minutes over the last four weeks.
        public var sessions: Int
        public var minutes: Int
        public var longest: Int
        public var lastDay: String
        public init(family: PlannedDay.Family, sessions: Int, minutes: Int, longest: Int, lastDay: String) {
            self.family = family; self.sessions = sessions; self.minutes = minutes; self.longest = longest; self.lastDay = lastDay
        }

        /// From sessions of at least ten minutes: families an endurance session can be made for.
        public static func read(_ rows: [(family: PlannedDay.Family, day: String, minutes: Int)]) -> [Usual] {
            Dictionary(grouping: rows.filter { StudioDaySession.families.contains($0.family) && $0.minutes >= 10 }, by: \.family)
                .map { family, all in
                    let sorted = all.map(\.minutes).sorted()
                    return Usual(family: family, sessions: all.count, minutes: sorted[sorted.count / 2], longest: sorted.last ?? 0,
                                 lastDay: all.map(\.day).max() ?? "")
                }
                .sorted { ($0.sessions, $0.minutes, $1.family.rawValue) > ($1.sessions, $1.minutes, $0.family.rawValue) }
        }
    }

    public static let families: Set<PlannedDay.Family> = [.running, .cycling, .walking, .hiking, .swimming, .rowing]

    public struct Input: Equatable, Sendable {
        public var today: String
        public var advice: MorningAdviceLevel
        /// The lane the advice holds back on its own.
        public var limited: MorningAdviceLane?
        /// An open warning sign; the night is still on its way; something was already done today; a plan is followed.
        public var stop = false, waiting = false, trainedToday = false, planned = false
        /// The wearer paused their training, with or without a plan that waits (`PlanPauseBook`).
        public var pause: Pause?
        /// In the easier days after a pause: how often a session is made lighter (`PlanPause.rounds(on:)`).
        public var easeRounds = 0
        /// Minutes the advice's own cardio offer leaves, nil when it made none though the wearer has a usual sport.
        public var cardioRoom: Int?
        /// The sport that offer names: it goes first, so both name one sport.
        public var offered: PlannedDay.Family?
        /// The advice offers strength.
        public var strengthOffered = false
        /// No hard session: the safety layer, the light week after a break or a lighter one.
        public var noHard = false
        public var usual: [Usual] = []
        public var lastStrengthDay: String?
        public var lastHardDay: String?
        /// A session of the last days has no pulse, so nobody knows whether it was hard: no hard one is offered on top.
        public var hardUnknown = false
        /// Strength days this week and how many the wearer's focus asks for at least.
        public var strengthDays = 0, strengthTarget = 2
        public var spare: Set<BodyCare.Part> = []
        /// Minutes the wearer has today, nil when they did not say.
        public var minutes: Int?

        public init(today: String, advice: MorningAdviceLevel) { self.today = today; self.advice = advice }
    }

    public enum Why: String, Codable, CaseIterable, Sendable {
        /// The advice says easy; it holds one lane back and this is the other; hard work is due; strength waited longer; the usual
        /// sport; no sport of one's own yet; shorter than usual because the room is small.
        case easyDay, otherLane, readyForHard, strengthWaited, strengthFirst, cardioWaited, usualSport, firstSteps, smallRoom
    }

    public struct Choice: Equatable, Sendable, Encodable {
        public var family: PlannedDay.Family
        public var minutes: Int
        public var effort: StudioEffort
        public var why: Why
        /// The session to play. A strength session holds no exercises yet: the caller has it solved
        /// (`StudioController.daySession`) with the wearer's equipment.
        public var session: StudioSession
    }

    public enum Pause: Equatable, Sendable {
        case away
        /// Fever or chest complaints: see a doctor first, and nothing else is said.
        case doctor
    }

    public enum Day: Equatable, Sendable {
        /// The training is paused by the wearer's own word. A plan that waits is not "no plan", so nothing is offered.
        case paused(Pause)
        /// Nothing at all: a warning sign is open.
        case stop
        /// The night is not read yet.
        case waiting
        /// A plan is followed; it speaks for the day.
        case planned
        /// Something was done today; that is enough.
        case done
        /// Rest is the answer; the others are for who wants to move.
        case rest([Choice])
        /// One session, up to two in its place. Rest stands beside it as well.
        case session(Choice, others: [Choice])
    }

    /// How long a strength session is when the wearer said nothing, minutes.
    static let strengthMinutes = 40
    /// Below this there is no strength session: warming up takes most of it.
    static let strengthLeast = 15
    static let shortShare = 0.6
    public static let hardAfterDays = 3
    static let hardNeedsSessions = 6

    public static func day(_ input: Input, profile: AthleteProfile) -> Day {
        if input.stop { return .stop }
        if let p = input.pause { return .paused(p) }
        if input.planned { return .planned }
        if input.trainedToday { return .done }
        if input.waiting { return .waiting }
        if input.advice == .rest { return .rest(gentle(input, profile: profile)) }

        let bothEasy = input.advice == .easy && input.limited == nil
        let strengthOpen = input.strengthOffered && input.limited != .strength && !bothEasy && rested(input)
            && (input.minutes ?? strengthMinutes) >= strengthLeast
        // The advice's own offer decides about cardio: it made none when there is no room.
        let known = usable(input).first
        let cardioOpen = input.limited != .cardio && !bothEasy && (known == nil || input.cardioRoom != nil)

        if bothEasy || (!strengthOpen && !cardioOpen) {
            let all = gentle(input, profile: profile)
            guard let first = all.first else { return .rest([]) }
            return .session(first, others: Array(all.dropFirst()))
        }
        let cardio = cardioOpen ? endurance(input, usual: known, profile: profile) : nil
        let strength = strengthOpen ? lifting(input) : nil
        let first: Choice, second: Choice?
        switch (cardio, strength) {
        case (let c?, let s?):
            // A hard day the advice calls for goes first; else the lane that waited longer.
            let lifts = c.effort.isHard ? false : waited(input.lastStrengthDay, input.today) > waited(known?.lastDay, input.today)
                || input.strengthDays < input.strengthTarget && waited(known?.lastDay, input.today) <= 1
            first = lifts ? s : c; second = lifts ? c : s
        case (let c?, nil): first = c; second = other(input, not: c.family, profile: profile)
        case (nil, let s?): first = s; second = gentle(input, profile: profile).first
        case (nil, nil): return .rest(gentle(input, profile: profile))
        }
        return .session(first, others: [shorter(first, input: input, profile: profile), second].compactMap { $0 })
    }

    // MARK: The parts

    /// The wearer's sports a spared knee, hip or ankle leaves open.
    static func usable(_ input: Input) -> [Usual] {
        let legs = input.spare.contains(where: \.carriesSteps)
        let open = input.usual.filter { !legs || ![.running, .hiking, .walking].contains($0.family) }
        return open.filter { $0.family == input.offered } + open.filter { $0.family != input.offered }
    }

    static func waited(_ day: String?, _ today: String) -> Int { day.flatMap { StudioDay.days(from: $0, to: today) } ?? 99 }

    static func rested(_ input: Input) -> Bool { waited(input.lastStrengthDay, input.today) >= 2 }

    static func rounded(_ minutes: Double, least: Int = 10) -> Int { max(least, Int(minutes / 5) * 5) }

    static func make(_ input: Input, _ family: PlannedDay.Family, minutes: Int, effort: StudioEffort, why: Why, steps: [StudioStep]? = nil,
                     title: StudioSessionTitle = .easy) -> Choice {
        let id = "day-\(input.today)-\(family.rawValue)-\(minutes)"
        let content: StudioContent
        switch family {
        case .strength: content = .strength(StudioStrength(exercises: []))
        case .mobility: content = .mobility(drills)
        default:
            content = .endurance(StudioEndurance(steps: steps ?? [
                StudioStep(id: "\(id)-main", role: .steady, length: .seconds(minutes * 60), target: .effort(effort)),
            ]))
        }
        let session = StudioSession(id: id, family: family, effort: effort, title: title.english(family),
                                    weekday: StudioDay.weekday(input.today) ?? .monday, minutes: minutes, content: content)
        return Choice(family: family, minutes: minutes, effort: effort, why: why, session: session)
    }

    /// Ten minutes of moving through the joints for a day of rest: the engine's own everyday drills.
    static let drills: [StudioDrill] = SolverContent.mobilityKeys.map { StudioDrill(key: $0, seconds: 45, perSide: true, rounds: 1) }

    /// What an easy or a rest day leaves: a walk (a short easy ride or swim for spared legs) and mobility.
    static func gentle(_ input: Input, profile: AthleteProfile) -> [Choice] {
        let legs = input.spare.contains(where: \.carriesSteps)
        let rest = input.advice == .rest
        var out: [Choice] = []
        let most = min(input.minutes ?? 60, rest ? 20 : 40)
        let own = usable(input).first
        if !rest, let own, own.family != .walking {
            out.append(make(input, own.family, minutes: min(most, rounded(Double(own.minutes) * shortShare)), effort: .recovery, why: .easyDay))
        }
        if !legs { out.append(make(input, .walking, minutes: rounded(Double(min(most, 30))), effort: .recovery, why: .easyDay)) }
        out.append(make(input, .mobility, minutes: 10, effort: .recovery, why: .easyDay, title: .mobility))
        return Array(out.prefix(rest ? 2 : 3))
    }

    static func lifting(_ input: Input) -> Choice {
        let minutes = min(input.minutes ?? strengthMinutes, 90)
        let why: Why = input.limited == .cardio ? .otherLane : waited(input.lastStrengthDay, input.today) > 14 ? .strengthFirst : .strengthWaited
        return make(input, .strength, minutes: max(strengthLeast, minutes), effort: .steady, why: why)
    }

    static func endurance(_ input: Input, usual: Usual?, profile: AthleteProfile) -> Choice {
        guard let usual else {
            let legs = input.spare.contains(where: \.carriesSteps)
            let minutes = min(input.minutes ?? 30, 30, input.cardioRoom ?? 30)
            return make(input, legs ? .cycling : .walking, minutes: rounded(Double(minutes)), effort: legs ? .easy : .steady, why: .firstSteps,
                        title: legs ? .easy : .brisk)
        }
        let ease = pow(PlanAdaptation.lighterShare, Double(max(0, input.easeRounds)))
        let wish = min(Double(input.minutes ?? usual.minutes), input.easeRounds > 0 ? Double(usual.minutes) * ease : .infinity)
        let most = min(Double(usual.longest) * 1.1, Double(input.cardioRoom ?? .max))
        let minutes = rounded(min(wish, most))
        let small = Double(minutes) < Double(usual.minutes) * 0.75 && input.minutes == nil
        let why: Why = small ? .smallRoom : input.limited == .strength ? .otherLane
            : waited(usual.lastDay, input.today) >= 3 ? .cardioWaited : .usualSport
        if input.advice == .push, !input.noHard, !input.hardUnknown, input.easeRounds == 0, usual.sessions >= hardNeedsSessions, waited(input.lastHardDay, input.today) >= hardAfterDays,
           let hard = quality(input, usual: usual, minutes: minutes, profile: profile) { return hard }
        return make(input, usual.family, minutes: minutes, effort: .easy, why: why)
    }

    /// A hard session of the wearer's sport: the running library's kinds in turn, for the others four blocks of threshold.
    static func quality(_ input: Input, usual: Usual, minutes: Int, profile: AthleteProfile) -> Choice? {
        guard minutes >= 30, usual.family != .walking, usual.family != .hiking else { return nil }
        let turn = (StudioDay.days(from: "2026-01-05", to: input.today) ?? 0) / 7
        let weekly = Double(profile.weeklyMinutes(usual.family) ?? usual.sessions * usual.minutes / 4)
        if usual.family == .running {
            let kinds: [StudioRunKind] = [.threshold, .fartlek, .intervals]
            for i in 0..<kinds.count {
                let kind = kinds[(turn + i) % kinds.count]
                if let steps = StudioRuns.steps(kind, id: "day-\(input.today)", minutes: minutes, weekMinutes: weekly, profile: profile) {
                    return make(input, .running, minutes: minutes, effort: kind.effort, why: .readyForHard, steps: steps, title: kind.title)
                }
            }
            return nil
        }
        let blocks = min(4, (minutes - 15) / 7)
        guard blocks >= 2 else { return nil }
        func step(_ part: String, _ role: StudioStep.Role, _ m: Int, _ e: StudioEffort) -> StudioStep {
            StudioStep(id: "day-\(input.today)-\(part)", role: role, length: .seconds(m * 60), target: .effort(e))
        }
        let main = StudioStep(id: "day-\(input.today)-g", role: .work, length: .seconds(0),
                              children: [step("w", .work, 5, .threshold), step("r", .recover, 2, .easy)], repeats: blocks)
        let steps = [step("in", .warmup, minutes - 5 - blocks * 7, .easy), main, step("out", .cooldown, 5, .recovery)]
        return make(input, usual.family, minutes: minutes, effort: .threshold, why: .readyForHard, steps: steps, title: .threshold)
    }

    /// The same, shorter; nil when it is short already.
    static func shorter(_ c: Choice, input: Input, profile: AthleteProfile) -> Choice? {
        let minutes = rounded(Double(c.minutes) * shortShare, least: c.family == .strength ? strengthLeast : 10)
        guard minutes <= c.minutes - 5 else { return nil }
        return make(input, c.family, minutes: minutes, effort: c.effort.isHard ? .easy : c.effort, why: c.why == .readyForHard ? .usualSport : c.why,
                    title: c.effort.isHard ? .easy : StudioSessionTitle.match(c.session) ?? .easy)
    }

    /// Another sport than `family`: the wearer's next one, else a walk, else mobility.
    static func other(_ input: Input, not family: PlannedDay.Family, profile: AthleteProfile) -> Choice? {
        if let next = usable(input).first(where: { $0.family != family }) {
            let room = Double(input.cardioRoom ?? next.minutes)
            return make(input, next.family, minutes: rounded(min(Double(next.minutes), Double(input.minutes ?? .max), room)), effort: .easy, why: .usualSport)
        }
        return gentle(input, profile: profile).first { $0.family != family }
    }

    // MARK: Strength

    /// The choice with the exercises of the solved plan's session whose regions waited longest: the one whose exercises the
    /// wearer did least lately. Nil when the engine found none.
    public static func picked(_ choice: Choice, from solved: StudioPlan, recentExercises: [String: Int] = [:]) -> Choice? {
        let sessions = solved.week(0).filter {
            if $0.family == .strength, case .strength(let s) = $0.content { return !s.exercises.isEmpty }
            return false
        }
        func done(_ s: StudioSession) -> Int {
            guard case .strength(let c) = s.content else { return 0 }
            return c.exercises.reduce(0) { $0 + (recentExercises[$1.exerciseId] ?? 0) }
        }
        guard let best = sessions.enumerated().min(by: { (done($0.element), $0.offset) < (done($1.element), $1.offset) })?.element else { return nil }
        var out = choice
        out.session.content = best.content
        out.session.title = best.title
        out.session.minutes = best.minutes
        out.minutes = best.minutes
        out.effort = best.effort
        out.session.effort = best.effort
        return out
    }
}
