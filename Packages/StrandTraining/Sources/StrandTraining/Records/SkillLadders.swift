import Foundation

// MARK: - Skill ladders: step by step to the first pull-up, push-up, dip, pistol squat and handstand
//
// Every step is an exercise of the catalogue with a mark for moving on: so many sets of so many repetitions, on two
// different days. The way is read from the sets the wearer logs anyway, so nothing has to be ticked and a step done in an
// ordinary workout counts. Whoever already does a harder step has passed the ones before it. The ladders and their marks
// are this app's own; they borrow no named programme.
//
// Analysis migration required: no. Computed when shown; only the chosen ladder is kept.

public struct SkillStep: Equatable, Sendable, Identifiable {
    /// The catalogue exercise.
    public let id: String
    /// Other catalogue entries of the same movement, whose sets count too.
    public let also: [String]
    public let sets: Int
    public let reps: Int
    /// Seconds each repetition is held, for the handstand: one hold is one repetition, and the log keeps no other measure of it.
    public let holdS: Int?

    init(_ id: String, _ sets: Int, _ reps: Int, also: [String] = [], holdS: Int? = nil) {
        self.id = id; self.sets = sets; self.reps = reps; self.also = also; self.holdS = holdS
    }

    public func holds(_ exerciseId: String) -> Bool { exerciseId == id || also.contains(exerciseId) }
}

public enum SkillLadder: String, Codable, CaseIterable, Sendable, Identifiable {
    case pullUp, pushUp, dip, pistol, handstand

    public var id: String { rawValue }

    /// The last step is the skill itself.
    public var steps: [SkillStep] {
        switch self {
        case .pullUp: return [
            SkillStep("exdb:0688", 3, 8),
            SkillStep("exdb:2300", 3, 10),
            SkillStep("exdb:0499", 3, 10, also: ["exdb:0497", "exdb:0498", "exdb:2298"]),
            SkillStep("exdb:0970", 3, 6, also: ["exdb:0017", "exdb:1432", "exdb:1431", "exdb:0015"]),
            SkillStep("noop:pull-up", 1, 1, also: ["exdb:0652", "exdb:1326", "exdb:0651", "exdb:0674", "exdb:1429", "noop:weighted-pull-up", "exdb:0841"])]
        case .pushUp: return [
            SkillStep("exdb:0659", 3, 15, also: ["exdb:0658"]),
            SkillStep("exdb:0493", 3, 12, also: ["exdb:3785"]),
            SkillStep("exdb:3211", 3, 10, also: ["exdb:2398"]),
            SkillStep("noop:push-up", 1, 1, also: ["exdb:0662", "exdb:0279", "exdb:0283", "exdb:1311", "exdb:0259"])]
        case .dip: return [
            SkillStep("exdb:0129", 3, 12, also: ["exdb:1399", "exdb:0815"]),
            SkillStep("exdb:3012", 3, 8),
            SkillStep("exdb:0009", 3, 8, also: ["exdb:0019", "exdb:2364"]),
            SkillStep("exdb:0251", 1, 1, also: ["exdb:0814", "exdb:1430", "exdb:2462", "exdb:1755", "exdb:0677"])]
        case .pistol: return [
            SkillStep("exdb:3132", 3, 12),
            SkillStep("exdb:2368", 3, 12, also: ["noop:bulgarian-split-squat", "exdb:0410"]),
            SkillStep("exdb:0809", 3, 10),
            SkillStep("exdb:1476", 3, 5, also: ["exdb:0411"]),
            SkillStep("exdb:1759", 1, 1, also: ["exdb:0544"])]
        case .handstand: return [
            SkillStep("exdb:3021", 3, 10),
            SkillStep("exdb:0699", 3, 8),
            SkillStep("exdb:0279", 3, 10),
            SkillStep("exdb:3302", 1, 1, also: ["exdb:0471"], holdS: 10)]
        }
    }

    public static func of(exerciseId: String) -> [(ladder: SkillLadder, step: Int)] {
        allCases.flatMap { l in
            l.steps.enumerated().filter { $0.element.id == exerciseId }.map { (ladder: l, step: $0.offset) }
        }
    }
}

public enum SkillLadders {
    /// Different days on which a step has to meet its mark. The skill itself counts from the first clean repetition.
    public static let daysPerStep = 2

    /// One logged working set. Left and right are counted as the weaker side.
    public struct LoggedSet: Equatable, Sendable {
        public var exerciseId: String, day: String, reps: Int
        public init(exerciseId: String, day: String, reps: Int) { self.exerciseId = exerciseId; self.day = day; self.reps = reps }
    }

    public struct StepState: Equatable, Sendable, Codable {
        public var exerciseId: String
        public var sets: Int, reps: Int
        public var holdS: Int?
        /// Days that met the mark, `needed` at most.
        public var days: Int, needed: Int
        public var passed: Bool
        /// The best session so far: how many of its sets met the repetitions, and its longest set.
        public var bestSets: Int, bestReps: Int
        public var lastDay: String?
    }

    public struct Progress: Equatable, Sendable, Codable {
        public var ladder: SkillLadder
        public var steps: [StepState]
        /// The step to work on, `steps.count - 1` while and after the skill is reached.
        public var current: Int
        public var reached: Bool
        /// The day of the first repetition of the skill.
        public var reachedOn: String?
        /// Any set of any step was logged.
        public var started: Bool

        /// 0 to 1 along the ladder, half a step for the first of two days.
        public var share: Double {
            guard !reached, !steps.isEmpty else { return reached ? 1 : 0 }
            let s = steps[current]
            let part = s.needed > 0 ? Double(s.days) / Double(s.needed) : 0
            return (Double(current) + part) / Double(steps.count)
        }
    }

    public static func progress(_ ladder: SkillLadder, sets: [LoggedSet]) -> Progress {
        let steps = ladder.steps
        var states: [StepState] = []
        for (n, step) in steps.enumerated() {
            let own = sets.filter { step.holds($0.exerciseId) && $0.reps > 0 }
            let needed = n == steps.count - 1 ? 1 : daysPerStep
            var met: [String] = []
            var bestSets = 0
            for (day, list) in Dictionary(grouping: own, by: \.day) {
                let good = list.filter { $0.reps >= step.reps }.count
                bestSets = max(bestSets, min(good, step.sets))
                if good >= step.sets { met.append(day) }
            }
            states.append(StepState(exerciseId: step.id, sets: step.sets, reps: step.reps, holdS: step.holdS, days: min(needed, met.count),
                                    needed: needed, passed: met.count >= needed, bestSets: bestSets, bestReps: own.map(\.reps).max() ?? 0,
                                    lastDay: own.map(\.day).max()))
        }
        // A harder step passed carries the ones before it.
        let top = states.lastIndex { $0.passed }
        if let top { for n in 0...top { states[n].passed = true } }
        let reached = top == steps.count - 1
        let skill = steps[steps.count - 1]
        let first = sets.filter { skill.holds($0.exerciseId) && $0.reps >= skill.reps }.map(\.day).min()
        return Progress(ladder: ladder, steps: states, current: min(steps.count - 1, (top ?? -1) + 1), reached: reached,
                        reachedOn: reached ? first : nil, started: states.contains { $0.lastDay != nil })
    }

    /// The ladder to show first: the one worked on last that is not finished.
    public static func latest(_ all: [Progress]) -> Progress? {
        func last(_ p: Progress) -> String { p.steps.compactMap(\.lastDay).max() ?? "" }
        return all.filter { $0.started && !$0.reached }.max { last($0) < last($1) }
    }

    // MARK: In a plan

    /// The sets a step asks for in a routine. The skill itself is tried in a few single repetitions.
    public static func sets(_ step: SkillStep) -> [RoutineSetPlan] {
        let single = step.reps == 1
        return (0..<(single ? 3 : step.sets)).map { _ in
            RoutineSetPlan(repsMin: single ? 1 : max(1, step.reps - 4), repsMax: single ? 3 : step.reps, holdPerRepS: step.holdS)
        }
    }

    public static func exercise(_ step: SkillStep) -> RoutineExercise {
        RoutineExercise(exerciseId: step.id, sets: sets(step), restSeconds: 120, progression: progression(step))
    }

    /// One repetition more each time it worked, up to the step's mark and no further set after it: a fourth set would
    /// send the wearer back to the fewest repetitions on the day the mark has to be met a second time.
    public static func progression(_ step: SkillStep) -> ProgressionConfiguration {
        let plan = sets(step)
        return ProgressionConfiguration(policy: .doubleProgression, repsMin: plan[0].repsMin ?? 1, repsMax: plan[0].repsMax ?? step.reps,
                                        bodyweightMaxSets: plan.count)
    }

    /// The entry stands as `exercise` wrote it. Once the wearer gave it sets, a weight, a rest or a note of their own, or put
    /// it there themselves, it is theirs.
    static func isOwn(_ e: RoutineExercise, _ step: SkillStep) -> Bool {
        guard e.exerciseId == step.id, e.restSeconds == 120, e.warmupRestSeconds == nil,
              e.progression == nil || e.progression == progression(step) else { return false }
        guard e.barWeightKg == nil, (e.note ?? "").isEmpty, e.warmupSteps == nil else { return false }
        let plan = sets(step)
        guard e.sets.count == plan.count else { return false }
        return zip(e.sets, plan).allSatisfy { mine, written in
            // The ids differ, everything else has to be the same.
            let same = RoutineSetPlan(id: mine.id, repsMin: written.repsMin, repsMax: written.repsMax, holdPerRepS: written.holdPerRepS)
            return mine == same
        }
    }

    /// Puts a step into a routine: in the place of the step this ladder put there before, else at the start, where the strength
    /// is fresh. An exercise the wearer planned with their own sets is never replaced; the step is added to it. Nil when the
    /// routine holds that step already, whoever put it there.
    public static func placed(_ ladder: SkillLadder, step n: Int, in routine: TrainingRoutine) -> TrainingRoutine? {
        guard ladder.steps.indices.contains(n) else { return nil }
        let step = ladder.steps[n]
        guard !routine.exercises.contains(where: { step.holds($0.exerciseId) }) else { return nil }
        var out = routine
        if let at = out.exercises.firstIndex(where: { e in ladder.steps.contains { isOwn(e, $0) } }) {
            var new = exercise(step)
            new.supersetId = out.exercises[at].supersetId
            out.exercises[at] = new
        } else {
            out.exercises.insert(exercise(step), at: 0)
        }
        return out
    }

    /// One short session of a step, for a day without a plan: the step, then the one before it for more work.
    public static func session(_ p: Progress, title: String, weekday: TrainingWeekday) -> StudioSession {
        let steps = p.ladder.steps
        func plan(_ step: SkillStep) -> StudioExercise {
            let sets = Self.sets(step).map { StudioSet(repsMin: $0.repsMin, repsMax: $0.repsMax, rir: 2, durationS: nil) }
            return StudioExercise(exerciseId: step.id, sets: sets, restSeconds: 120)
        }
        var list = [plan(steps[p.current])]
        if p.current > 0 { list.append(plan(steps[p.current - 1])) }
        return StudioSession(id: "skill-\(p.ladder.rawValue)", family: .strength, effort: .steady, title: title, weekday: weekday,
                             minutes: 10 * list.count, content: .strength(StudioStrength(exercises: list, progression: .doubleProgression)))
    }
}
