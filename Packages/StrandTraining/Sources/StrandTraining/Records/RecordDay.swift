import Foundation

// MARK: - Record day: the one own record that is in reach today
//
// Rare and honest. The day is asked first (rested, slept, nothing hard in the legs, no plan that says easy, no race
// close by) and only then the records. A record is offered only when other recent sessions of the wearer point at it, so
// an old best alone never becomes a goal. Strength is always over several repetitions, never a tested maximum.
//
// The call is made once, before the attempt, and kept as it was (`RecordCall`): the list on the page can say how often
// it held. It says "possible", never "you will". Nothing here claims that being rested makes a record or that it
// prevents an injury; being rested is only the condition for asking at all.
//
// The figures (assumptions of this app): 14 days between two calls, six weeks for the same goal, 10 days before and 7
// after a race, three days after hard endurance work and two after the same lift, at most 4 % faster than the best.
//
// Analysis migration required: no. The calls are kept as they were made; no analysis reads them.

/// What a call is about.
public enum RecordGoal: Codable, Equatable, Hashable, Sendable {
    /// A distance in fewer seconds than `under`.
    case run(meters: Double, under: Double)
    /// `reps` repetitions with `weightKg`.
    case lift(exerciseId: String, weightKg: Double, reps: Int)
    /// `reps` repetitions with one's own body.
    case bodyweight(exerciseId: String, reps: Int)

    /// The same goal whatever the number: six weeks lie between two attempts at it.
    public var key: String {
        switch self {
        case .run(let m, _): return "run-\(Int(m.rounded()))"
        case .lift(let id, _, _), .bodyweight(let id, _): return "lift-\(id)"
        }
    }
    public var isRun: Bool { if case .run = self { return true } else { return false } }
    /// With an outside weight.
    public var isLift: Bool { if case .lift = self { return true } else { return false } }
}

public struct RecordCall: Codable, Equatable, Sendable, Identifiable {
    /// How likely, in three words. Never a percentage: the ranges behind it are too wide for one.
    public enum Chance: String, Codable, CaseIterable, Comparable, Sendable {
        /// About as likely as not; more likely than not; well in reach.
        case even, good, strong
        private var rank: Int { self == .even ? 0 : (self == .good ? 1 : 2) }
        public static func < (a: Chance, b: Chance) -> Bool { a.rank < b.rank }
    }

    public enum Why: String, Codable, CaseIterable, Sendable {
        /// A recent run, or recent hard runs together, point at the time.
        case recentRun
        /// A recent set at another weight, or one with repetitions left, points at it.
        case recentSet
        /// Cool enough to run fast.
        case coolAir
        /// Slept well and rested.
        case rested
        /// The last hard session is some days ago.
        case freshLegs
    }

    public enum Outcome: String, Codable, CaseIterable, Sendable {
        case reached, close, notToday
        /// Nobody tried; nothing is said about it and it counts neither way.
        case notTried
    }

    /// The day it was made for; there is one a day at most.
    public var id: String { day }
    public var day: String
    public var goal: RecordGoal
    /// The best so far: seconds for a run, repetitions otherwise.
    public var best: Double
    public var bestDay: String?
    public var chance: Chance
    public var why: [Why]
    /// The day of the session `recentRun` or `recentSet` speaks about.
    public var evidenceDay: String?
    public var madeAt: Int
    public var outcome: Outcome?
    /// What came out: seconds or repetitions.
    public var result: Double?
    /// The wearer said "not today": the cards are gone, the page still shows it.
    public var declined: Bool?

    public init(day: String, goal: RecordGoal, best: Double, bestDay: String?, chance: Chance, why: [Why],
                evidenceDay: String? = nil, madeAt: Int, outcome: Outcome? = nil, result: Double? = nil) {
        self.day = day; self.goal = goal; self.best = best; self.bestDay = bestDay; self.chance = chance; self.why = why
        self.evidenceDay = evidenceDay; self.madeAt = madeAt; self.outcome = outcome; self.result = result
    }
}

public enum RecordDay {

    // MARK: What is known

    /// What the plan has for today.
    public enum Plan: Equatable, Sendable {
        /// No plan is followed.
        case none
        /// A plan is followed and has nothing, or something easy, for today.
        case easyOrRest
        /// Hard sessions of these kinds.
        case hard(Set<PlannedDay.Family>)
    }

    /// The last hard endurance session.
    public enum LastHard: Equatable, Sendable {
        case none
        case on(String)
        /// A session of the last days has no pulse, so nobody knows how hard it was.
        case unknown
    }

    /// One best time and how many sessions covered the distance.
    public struct RunBest: Equatable, Sendable {
        public var distanceM: Double, seconds: Double, day: String, sessionId: String, sessions: Int
        public init(distanceM: Double, seconds: Double, day: String, sessionId: String, sessions: Int) {
            self.distanceM = distanceM; self.seconds = seconds; self.day = day; self.sessionId = sessionId; self.sessions = sessions
        }
    }

    /// One logged working set.
    public struct LoggedSet: Equatable, Sendable {
        public var exerciseId: String, day: String
        /// Nil for an exercise with one's own body only.
        public var weightKg: Double?
        public var reps: Int
        /// Repetitions left at the end, when the wearer rated the set.
        public var left: Double?
        public init(exerciseId: String, day: String, weightKg: Double?, reps: Int, left: Double? = nil) {
            self.exerciseId = exerciseId; self.day = day; self.weightKg = weightKg; self.reps = reps; self.left = left
        }
    }

    public struct Input: Equatable, Sendable {
        public var today: String
        public var now: Int
        public var advice: MorningAdviceLevel
        public var limited: MorningAdviceLane?
        /// A warning sign is open; ill, injured or a paused training; the safety layer holds pushing or tests; a lighter
        /// week, the way back after a break or too little food; the load is more than the wearer copes with.
        public var stop = false, unwell = false, held = false, lighter = false, loaded = false
        /// The night is not read yet; something was done today.
        public var waiting = false, trainedToday = false
        public var charge: Double?
        /// Last night and a usual night, minutes asleep.
        public var sleptMin: Double?, usualSleepMin: Double?
        /// The wearer logged alcohol for last evening, or symptoms today.
        public var roughNight = false
        public var plan = Plan.none
        public var raceDays: [String] = []
        public var lastHard = LastHard.none
        /// Full speed is not advised (`EnduranceSafety`): no running record.
        public var noFullSpeed = false
        public var runBests: [RunBest] = []
        /// Recent stretches (`RunningBook.shown`) and critical speed, for the forecast.
        public var shown: [RunShown] = []
        public var criticalSpeed: StudioEstimate?
        /// Days with a run in the last four weeks.
        public var runDays: [String] = []
        /// Today's conditions at the usual training place, only when the wearer allowed the weather.
        public var weather: RaceConditions?
        public var usedToHeat = false
        /// Every working set, warm-ups left out: "your best so far" has no start date.
        public var sets: [LoggedSet] = []
        /// Exercises a joint report keeps out, and body parts spared (nothing with legs).
        public var heldExercises: Set<String> = []
        public var legsSpared = false
        public var past: [RecordCall] = []

        public init(today: String, now: Int, advice: MorningAdviceLevel) { self.today = today; self.now = now; self.advice = advice }
    }

    /// Why there is no record day, in the order it is asked.
    public enum Quiet: String, Codable, CaseIterable, Sendable {
        case stop, unwell, held, waiting, trained, tired, loaded, lighter, planEasy, raceClose, recentHard, recentCall
        /// Too few sessions of one's own; enough sessions, but none points at a record.
        case noData, notClose
    }

    public enum Day: Equatable, Sendable {
        case quiet(Quiet)
        case call(RecordCall)
    }

    // MARK: The rules

    static let daysBetweenCalls = 14, daysSameGoal = 42
    static let daysBeforeRace = 10, daysAfterRace = 7
    static let hardAfterDays = 3, liftAfterDays = 2
    static let leastCharge = 67.0
    /// A night of six hours and nine tenths of the usual one.
    static let leastSleepMin = 360.0, sleepShare = 0.9
    /// At most this much faster than the best in one go.
    static let mostGain = 0.04
    static let leastRunDays = 6, leastRunSessions = 3
    static let leastLiftDays = 4, liftWindow = 56, recentLift = 21, lastLiftWithin = 14
    static let leastReps = 3, mostReps = 12, mostBodyweightReps = 40

    /// The distances a record is offered for: long enough to pace, short enough to need no food plan.
    public static let distances = [1_000, 1_609.344, 5_000, 10_000]

    /// Today's answer. A call already made for today stands as it was made, unless something now speaks against trying.
    public static func day(_ i: Input) -> Day {
        if let q = barred(i) { return .quiet(q) }
        if let made = i.past.first(where: { $0.day == i.today }) {
            // Something logged since the morning can still say "not today", as long as nobody has started.
            let tired = i.advice == .rest || i.advice == .easy || i.roughNight
            return tired && made.outcome == nil && !i.trainedToday ? .quiet(.tired) : .call(made)
        }
        if let q = notToday(i) { return .quiet(q) }
        let runs = runCalls(i), lifts = liftCalls(i)
        // The likelier one; of two alike the run, whose best day depends more on today.
        if let best = (runs + lifts).enumerated().max(by: { ($0.element.chance, -$0.offset) < ($1.element.chance, -$1.offset) }) {
            return .call(best.element)
        }
        let known = i.runDays.count >= leastRunDays && !i.runBests.isEmpty || !liftDays(i).filter({ $0.value.count >= leastLiftDays }).isEmpty
        return .quiet(known ? .notClose : .noData)
    }

    private static func barred(_ i: Input) -> Quiet? {
        if i.stop { return .stop }
        if i.unwell { return .unwell }
        return i.held ? .held : nil
    }

    /// Whether the day itself is one for a record, before a single record is looked at: false when `day` answers without them.
    /// A caller reads the long history of runs and sets only then.
    public static func asksHistory(_ i: Input) -> Bool {
        barred(i) == nil && !i.past.contains { $0.day == i.today } && notToday(i) == nil
    }

    static func notToday(_ i: Input) -> Quiet? {
        if i.waiting { return .waiting }
        if i.trainedToday { return .trained }
        if i.advice == .rest || i.advice == .easy || i.roughNight { return .tired }
        // Without a measured night nobody knows whether the wearer is rested.
        guard let charge = i.charge, charge >= leastCharge, let slept = i.sleptMin,
              slept >= max(leastSleepMin, (i.usualSleepMin ?? 0) * sleepShare) else { return .tired }
        if i.loaded { return .loaded }
        if i.lighter { return .lighter }
        if i.plan == .easyOrRest { return .planEasy }
        for race in i.raceDays {
            if let d = StudioDay.days(from: i.today, to: race), (-daysAfterRace...daysBeforeRace).contains(d) { return .raceClose }
        }
        switch i.lastHard {
        case .unknown: return .recentHard
        case .on(let day): if let d = StudioDay.days(from: day, to: i.today), d < hardAfterDays { return .recentHard }
        case .none: break
        }
        if i.past.contains(where: { c in StudioDay.days(from: c.day, to: i.today).map { (0..<daysBetweenCalls).contains($0) } ?? false }) {
            return .recentCall
        }
        return nil
    }

    private static func allowed(_ family: PlannedDay.Family, _ i: Input) -> Bool {
        if case .hard(let families) = i.plan { return families.contains(family) }
        return true
    }

    private static func triedLately(_ key: String, _ i: Input) -> Bool {
        i.past.contains { c in
            c.goal.key == key && (StudioDay.days(from: c.day, to: i.today).map { $0 < daysSameGoal } ?? false)
        }
    }

    // MARK: Runs

    /// The step a time is rounded to: a goal is "under 25:00", not "under 25:07".
    static func step(_ meters: Double) -> Double { meters < 2_000 ? 5 : (meters <= 5_000 ? 30 : 60) }

    static func runCalls(_ i: Input) -> [RecordCall] {
        guard !i.noFullSpeed, !i.legsSpared, i.limited != .cardio, allowed(.running, i), Set(i.runDays).count >= leastRunDays else { return [] }
        if let w = i.weather, tooWarm(w) { return [] }
        return i.runBests.filter { distances.contains($0.distanceM) && $0.sessions >= leastRunSessions }
            .compactMap { runCall($0, i) }
            .sorted { ($0.chance, $0.day) > ($1.chance, $1.day) }
    }

    static func tooWarm(_ w: RaceConditions) -> Bool {
        switch HeatClass.of(w) { case .hot, .extreme: return true; default: return false }
    }

    static func runCall(_ best: RunBest, _ i: Input) -> RecordCall? {
        guard !triedLately("run-\(Int(best.distanceM.rounded()))", i), let f = forecast(best, i) else { return nil }
        func sd(_ r: TimeRange) -> Double { max(r.valueS * 0.01, (r.highS - r.lowS) / 2 / 1.28) }
        func chance(under t: Double) -> RecordCall.Chance? { word((t - f.time.valueS) / sd(f.time)) }
        // The best itself, or the hardest round time that is more likely than not.
        // In whole seconds, as it is shown and judged: 25:07.4 is beaten by 25:06, never by 25:07.
        let step = step(best.distanceM), record = best.seconds.rounded()
        var target = record
        var next = (record / step).rounded(.up) * step - step
        while next >= record * (1 - mostGain), let c = chance(under: next), c >= .good { target = next; next -= step }
        guard let c = chance(under: target) else { return nil }
        var why: [RecordCall.Why] = [.recentRun]
        if let w = i.weather, HeatClass.of(w) == .cool { why.append(.coolAir) } else { why.append(body(i)) }
        return RecordCall(day: i.today, goal: .run(meters: best.distanceM, under: target), best: record, bestDay: best.day,
                          chance: c, why: why, evidenceDay: f.day, madeAt: i.now)
    }

    /// What recent runs say about a distance, without the record itself: an old best says nothing about today. Only hard
    /// efforts count; what an easy run might have become is a guess.
    static func forecast(_ best: RunBest, _ i: Input) -> (time: TimeRange, day: String?)? {
        let hard = i.shown.filter { s in
            s.hard == true && s.sessionId != best.sessionId && (0.3...3.5).contains(s.distanceM / best.distanceM)
        }
        let fastest = hard.compactMap { s -> (time: TimeRange, day: String?)? in
            RunTime.predict(distanceM: best.distanceM, from: s.reference).map { ($0, s.day) }
        }.min { $0.time.valueS < $1.time.valueS }
        let fromSpeed = i.criticalSpeed.flatMap { e -> TimeRange? in
            // Critical speed is an effort of half an hour; it says little about a kilometre.
            guard best.distanceM >= 5_000, let r = RunReference.criticalSpeed(e) else { return nil }
            return RunTime.predict(distanceM: best.distanceM, from: r)
        }
        guard var found = fastest ?? fromSpeed.map({ ($0, nil) }) else { return nil }
        if let w = i.weather {
            let loss = WeatherEffect.temperature(w, seconds: found.time.valueS, usedToHeat: i.usedToHeat)
            found.time = found.time.scaled(by: 1 + max(0, loss.value))
        }
        return found
    }

    /// Standard deviations to spare, as a word; nil below an even chance.
    static func word(_ z: Double) -> RecordCall.Chance? {
        guard z.isFinite else { return nil }
        if z >= 0.85 { return .strong }
        if z >= 0.3 { return .good }
        return z >= -0.05 ? .even : nil
    }

    private static func body(_ i: Input) -> RecordCall.Why {
        if case .on = i.lastHard { return .freshLegs }
        return .rested
    }

    // MARK: Lifts

    private static func liftDays(_ i: Input) -> [String: Set<String>] {
        Dictionary(grouping: i.sets.filter { within($0.day, liftWindow, i) }, by: \.exerciseId).mapValues { Set($0.map(\.day)) }
    }

    private static func within(_ day: String, _ days: Int, _ i: Input) -> Bool {
        StudioDay.days(from: day, to: i.today).map { (0...days).contains($0) } ?? false
    }

    static func liftCalls(_ i: Input) -> [RecordCall] {
        guard i.limited != .strength, allowed(.strength, i) else { return [] }
        let days = liftDays(i)
        let ready = days.filter { id, d in
            guard d.count >= leastLiftDays, !i.heldExercises.contains(id), !triedLately("lift-\(id)", i), let last = d.max(),
                  let ago = StudioDay.days(from: last, to: i.today) else { return false }
            return (liftAfterDays...lastLiftWithin).contains(ago)
        }
        // The lift done most often first: it is the one the wearer cares about and knows best.
        let order = ready.sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }.map(\.key)
        return order.compactMap { liftCall($0, i) }
    }

    static func liftCall(_ id: String, _ i: Input) -> RecordCall? {
        let own = i.sets.filter { $0.exerciseId == id && $0.reps > 0 }
        let recent = own.filter { within($0.day, recentLift, i) }
        func made(_ goal: RecordGoal, best: LoggedSet, _ c: RecordCall.Chance, _ day: String) -> RecordCall {
            RecordCall(day: i.today, goal: goal, best: Double(best.reps), bestDay: best.day, chance: c, why: [.recentSet, body(i)],
                       evidenceDay: day, madeAt: i.now)
        }
        func first(_ a: LoggedSet, _ b: LoggedSet) -> Bool { (a.reps, b.day) < (b.reps, a.day) }

        let loaded = recent.filter { ($0.weightKg ?? 0) > 0 }
        if loaded.isEmpty {
            // One's own body: only a set the wearer rated can say there was more in it.
            let free = own.filter { ($0.weightKg ?? 0) <= 0 }
            guard let best = free.max(by: first), best.reps >= leastReps, best.reps < mostBodyweightReps else { return nil }
            let could = recent.compactMap { s in s.left.map { (Double(s.reps) + min(3, max(0, $0)), s.day) } }.max { $0.0 < $1.0 }
            guard let could, let c = repsWord(could.0 - Double(best.reps + 1)) else { return nil }
            return made(.bodyweight(exerciseId: id, reps: best.reps + 1), best: best, c, could.1)
        }

        var found: (call: RecordCall, weight: Double)?
        for w in Set(loaded.compactMap(\.weightKg)) {
            // A heavier set with as many repetitions holds the record for the lighter weight too.
            guard let best = own.filter({ ($0.weightKg ?? 0) >= w - 0.01 }).max(by: first) else { continue }
            let target = best.reps + 1
            guard (leastReps...mostReps).contains(target) else { continue }
            let could = loaded.compactMap { s -> (reps: Double, day: String)? in
                guard let kg = s.weightKg else { return nil }
                let left = min(3, max(0, s.left ?? 0))
                // The same weight: count what was left. Another weight: the estimate both share, on its careful side.
                if abs(kg - w) < 0.01 { return (Double(s.reps) + left, s.day) }
                guard abs(kg / w - 1) <= 0.15, let r = OneRepMaxRange(weightKg: kg, reps: s.reps + Int(left.rounded(.down))), !r.isRough else { return nil }
                return (30 * ((r.lowKg + r.middleKg) / 2 / w - 1), s.day)
            }.max { $0.reps < $1.reps }
            guard let could, let c = repsWord(could.reps - Double(target)) else { continue }
            let call = made(.lift(exerciseId: id, weightKg: w, reps: target), best: best, c, could.day)
            if found.map({ (c, w) > ($0.call.chance, $0.weight) }) ?? true { found = (call, w) }
        }
        return found?.call
    }

    /// Repetitions to spare over the goal, as a word.
    static func repsWord(_ spare: Double) -> RecordCall.Chance? {
        if spare >= 1.5 { return .strong }
        if spare >= 0.5 { return .good }
        return spare >= -0.05 ? .even : nil
    }

    // MARK: Afterwards

    /// What became of a call. `runs`: the fastest time of each session of that day over the distance. `sets`: the sets of that
    /// day. Nil while the day still runs and nothing was tried.
    public static func outcome(_ c: RecordCall, runs: [Double], sets: [LoggedSet], today: String) -> (RecordCall.Outcome, Double?)? {
        var result: (RecordCall.Outcome, Double?)?
        switch c.goal {
        case .run(_, let under):
            if let t = runs.filter({ $0.isFinite && $0 > 0 }).min() {
                // Shown and judged in whole seconds. A jog over the distance was no attempt.
                if t.rounded() < under { result = (.reached, t) }
                else if t <= under * 1.02 { result = (.close, t) }
                else if t <= under * 1.08 { result = (.notToday, t) }
            }
        case .lift(let id, let kg, let reps):
            let tries = sets.filter { $0.exerciseId == id && ($0.weightKg ?? 0) >= kg - 0.01 }
            result = verdict(tries.map(\.reps).max(), of: reps)
        case .bodyweight(let id, let reps):
            result = verdict(sets.filter { $0.exerciseId == id }.map(\.reps).max(), of: reps)
        }
        if let result { return result }
        return c.day < today ? (.notTried, nil) : nil
    }

    private static func verdict(_ done: Int?, of goal: Int) -> (RecordCall.Outcome, Double?)? {
        guard let done else { return nil }
        if done >= goal { return (.reached, Double(done)) }
        if done == goal - 1 { return (.close, Double(done)) }
        // Far fewer were a warm-up or an ordinary set.
        return Double(done) >= Double(goal) * 0.6 ? (.notToday, Double(done)) : nil
    }

    /// How often it held, over the calls somebody tried.
    public static func tally(_ calls: [RecordCall]) -> (reached: Int, tried: Int) {
        let tried = calls.filter { $0.outcome != nil && $0.outcome != .notTried }
        return (tried.filter { $0.outcome == .reached }.count, tried.count)
    }

    // MARK: The session

    /// The run or the lift, ready to start: a warm-up, the record at an even pace, a cool-down.
    public static func session(_ c: RecordCall, title: String, weekday: TrainingWeekday) -> StudioSession {
        switch c.goal {
        case .run(let meters, let under):
            let pace = under / (meters / 1_000)
            var steps = [StudioStep(role: .warmup, length: .seconds(meters < 2_000 ? 900 : 720), target: .effort(.easy))]
            let fast = StudioStep(role: .strides, length: .seconds(20), target: .effort(.sprint))
            let easy = StudioStep(role: .recover, length: .seconds(70), target: .effort(.recovery))
            steps.append(StudioStep(role: .strides, length: .seconds(90), children: [fast, easy], repeats: 3))
            steps.append(StudioStep(role: .recover, length: .seconds(120), target: .effort(.recovery)))
            // Just inside the goal to a little faster: an even pace, not a race against the first kilometre.
            let quick = Int((pace * 0.98).rounded(.down)), slow = max(quick, Int(pace.rounded(.down)))
            steps.append(StudioStep(role: .work, length: .meters(meters), target: .pace(fastS: quick, slowS: slow)))
            steps.append(StudioStep(role: .cooldown, length: .seconds(600), target: .effort(.recovery)))
            let seconds = steps.flatMap(\.flattened).reduce(0.0) { sum, s in
                switch s.length { case .seconds(let x): return sum + Double(x); case .meters: return sum + under; default: return sum }
            }
            return StudioSession(id: "record-\(c.day)", family: .running, effort: .hard, title: title, weekday: weekday,
                                 minutes: Int((seconds / 60).rounded(.up)), content: .endurance(StudioEndurance(steps: steps)))
        case .lift(let id, let kg, let reps):
            let ramp: [(Double, Int)] = [(0.5, 8), (0.7, 5), (0.85, 2)]
            var sets = ramp.map { StudioSet(kind: .warmup, repsMin: $0.1, weightKg: kg * $0.0) }
            sets.append(StudioSet(kind: .top, repsMin: reps, rir: 0, weightKg: kg))
            return lifting(c, id, sets, rest: 180, title, weekday)
        case .bodyweight(let id, let reps):
            let sets = [StudioSet(kind: .warmup, repsMin: max(1, reps / 3)), StudioSet(kind: .top, repsMin: reps, rir: 0)]
            return lifting(c, id, sets, rest: 180, title, weekday)
        }
    }

    private static func lifting(_ c: RecordCall, _ id: String, _ sets: [StudioSet], rest: Int, _ title: String, _ weekday: TrainingWeekday) -> StudioSession {
        let exercise = StudioExercise(exerciseId: id, sets: sets, restSeconds: rest)
        return StudioSession(id: "record-\(c.day)", family: .strength, effort: .hard, title: title, weekday: weekday, minutes: 20,
                             content: .strength(StudioStrength(exercises: [exercise], progression: .off)))
    }
}
