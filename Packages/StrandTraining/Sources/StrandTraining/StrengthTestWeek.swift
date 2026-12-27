import Foundation

// MARK: - A test week for strength (running package, science.md topic 53)
//
// For somebody who does not know their weights. Three days, each exercise once: sets of eight that start light and climb,
// and after each set one question, how many more would have been possible. As soon as two or three are left the exercise is
// done. Nobody lifts a maximum and nobody is asked to go to failure.
//
// What comes out is a weight to start with, by the same estimate as the question "did the weights fit?" (`TestWeekCheck`),
// rounded down to a weight that can be loaded. It is a suggestion until the wearer confirms it.
//
// Analysis migration required: no. The answers are the wearer's input.

/// What can be put on for one exercise.
public enum Loadable: Codable, Equatable, Sendable {
    /// A bar and the plates there are pairs of.
    case bar(barKg: Double, platePairsKg: [Double])
    /// A fixed list of weights, such as the dumbbells at home.
    case list([Double])
    /// A stack or anything else that goes up in even steps.
    case steps(Double)

    /// The heaviest weight that can be loaded and is not above `kg`; the lightest there is when all are above it.
    public func down(to kg: Double) -> Double {
        switch self {
        case .bar(let bar, let pairs):
            return PlateCalculator.loading(totalKg: max(bar, kg + 0.001), barKg: bar, availablePairsKg: pairs)?.achievableTotalKg ?? bar
        case .list(let l): return l.filter { $0 <= kg + 0.001 }.max() ?? l.min() ?? 0
        case .steps(let s): return max(s, ((kg + 0.001) / s).rounded(.down) * s)
        }
    }

    /// The next heavier one, nil when there is none.
    public func next(above kg: Double) -> Double? {
        switch self {
        case .bar(_, let pairs):
            guard let small = pairs.filter({ $0 > 0 }).min() else { return nil }
            return down(to: kg + 2 * small)
        case .list(let l): return l.filter { $0 > kg + 0.001 }.min()
        case .steps(let s): return down(to: kg + s)
        }
    }

    public var lightest: Double { down(to: 0) }

    /// `kg` with the weights there are below and above it, lightest first: what a minus and a plus step through.
    public func around(_ kg: Double, below: Int = 6, above: Int = 10) -> [Double] {
        var out = [kg]
        for _ in 0..<below {
            let lighter = down(to: out[0] - 0.01)
            guard lighter > 0, lighter < out[0] - 0.001 else { break }
            out.insert(lighter, at: 0)
        }
        for _ in 0..<above {
            guard let last = out.last, let heavier = next(above: last), heavier > last + 0.001 else { break }
            out.append(heavier)
        }
        return out
    }

    /// The plates on each side, for a bar.
    public func platesPerSide(_ kg: Double) -> [Double]? {
        guard case .bar(let bar, let pairs) = self else { return nil }
        return PlateCalculator.loading(totalKg: kg + 0.001, barKg: bar, availablePairsKg: pairs)?.platesPerSideKg
    }
}

public struct StrengthTestWeek: Codable, Equatable, Sendable {
    /// "How many more could you have done?"
    public enum Left: String, Codable, CaseIterable, Sendable {
        case none, one, twoOrThree, fourOrFive, more
        /// Read at its lower end: people new to lifting are off by a repetition or more, and too light costs nothing.
        var reps: Int { switch self { case .none: return 0; case .one: return 1; case .twoOrThree: return 2; case .fourOrFive: return 4; case .more: return 6 } }
    }

    public struct Lift: Codable, Equatable, Hashable, Sendable {
        public var exerciseId: String
        /// Legs and back take larger steps than arms and shoulders.
        public var large: Bool
        public init(exerciseId: String, large: Bool) { self.exerciseId = exerciseId; self.large = large }
    }

    public struct TestSet: Codable, Equatable, Hashable, Sendable {
        public var weightKg: Double
        public var reps: Int
        public var left: Left
        public init(weightKg: Double, reps: Int, left: Left) { self.weightKg = weightKg; self.reps = reps; self.left = left }
    }

    public struct Record: Codable, Equatable, Sendable {
        public var exerciseId: String
        public var day: String
        public var sets: [TestSet]
        /// It hurt: the exercise ends at once and gets no weight.
        public var pain: Bool
    }

    /// Weekdays in order, each with the lifts of its day.
    public struct Day: Codable, Equatable, Sendable {
        public var day: String
        public var lifts: [Lift]
    }

    public var startedOn: String
    public var days: [Day]
    public var records: [Record]
    /// New to lifting: a repetition more stays in reserve.
    public var beginner: Bool
    /// Weights the wearer confirmed, kilograms by exercise.
    public var confirmed: [String: Double]
    /// The repetitions each of them was confirmed for. Absent in weeks from before it was kept.
    public var confirmedReps: [String: Int]?

    // Assumptions, all on the careful side.
    public static let reps = 8
    static let maxSets = 5
    static let liftsADay = 4
    /// After "many more" the next weight may be at most this much heavier: eight repetitions with six left put the maximum at 1.47 times the
    /// weight, and with the answer one repetition off at 1.43. For the legs and the back a step of 2.5 kg is always all right, or a machine
    /// that begins at 2.5 kg would end the exercise with its first set.
    static let mostStep = 1.4, smallestStepKg = 2.5
    /// How much heavier the next set is, large lifts first.
    static let bigStep = (large: 0.30, small: 0.20), littleStep = (large: 0.10, small: 0.05)

    /// A week from the exercises a plan or a solved week holds, in their order; nil without one that takes a weight. The same
    /// muscle stands on different days where the lifts allow it.
    public static func make(lifts: [(lift: Lift, muscle: String?)], days: [String], beginner: Bool) -> StrengthTestWeek? {
        let days = Array(Set(days)).sorted()
        guard !lifts.isEmpty, !days.isEmpty else { return nil }
        var out = days.map { Day(day: $0, lifts: []) }, muscles = days.map { _ in Set<String>() }, seen = Set<String>()
        for (lift, muscle) in lifts where seen.insert(lift.exerciseId).inserted {
            let open = out.indices.filter { out[$0].lifts.count < liftsADay }
            let free = open.filter { i in muscle.map { !muscles[i].contains($0) } ?? true }
            guard let i = (free.isEmpty ? open : free).min(by: { (out[$0].lifts.count, $0) < (out[$1].lifts.count, $1) }) else { break }
            out[i].lifts.append(lift)
            if let muscle { muscles[i].insert(muscle) }
        }
        return StrengthTestWeek(startedOn: days[0], days: out.filter { !$0.lifts.isEmpty }, records: [], beginner: beginner, confirmed: [:])
    }

    /// One workout for each day of the week: the same id again when a set is added or taken back.
    public func workoutId(day: String) -> UUID { TrainingCSVImporter.deterministicUUID("strength-test:\(startedOn):\(day)") }

    public enum Step: Equatable, Sendable {
        /// Lift this. `first`: the wearer may pick another light weight to begin with.
        case set(weightKg: Double, reps: Int, number: Int, first: Bool)
        case done
        case stoppedForPain
    }

    /// What comes next in one exercise.
    public func step(_ lift: Lift, gear: Loadable) -> Step {
        guard let r = records.first(where: { $0.exerciseId == lift.exerciseId }), let last = r.sets.last else {
            if records.contains(where: { $0.exerciseId == lift.exerciseId && $0.pain }) { return .stoppedForPain }
            return .set(weightKg: gear.lightest, reps: Self.reps, number: 1, first: true)
        }
        if r.pain { return .stoppedForPain }
        guard r.sets.count < Self.maxSets, last.reps >= Self.reps, last.left == .more || last.left == .fourOrFive else { return .done }
        let share = last.left == .more ? (lift.large ? Self.bigStep.large : Self.bigStep.small) : (lift.large ? Self.littleStep.large : Self.littleStep.small)
        // The next weight there is can lie far above, as with a few dumbbells. Never one that this set does not support for eight
        // repetitions with one left.
        let ceiling = last.left == .more ? max(last.weightKg * Self.mostStep, lift.large ? last.weightKg + Self.smallestStepKg : 0)
            : TestWeekCheck.working(weightKg: last.weightKg, reps: last.reps, reserve: last.left.reps, target: Self.reps, spare: 1)
        guard let next = gear.next(above: last.weightKg), next <= ceiling + 0.001 else { return .done }
        return .set(weightKg: max(next, gear.down(to: min(last.weightKg * (1 + share), ceiling))), reps: Self.reps, number: r.sets.count + 1, first: false)
    }

    /// Takes one set. False for one that cannot be right.
    public mutating func add(_ set: TestSet, to exerciseId: String, day: String) -> Bool {
        guard set.weightKg.isFinite, (0.5...500).contains(set.weightKg), (1...30).contains(set.reps),
              days.contains(where: { $0.lifts.contains { $0.exerciseId == exerciseId } }) else { return false }
        if let i = records.firstIndex(where: { $0.exerciseId == exerciseId }) {
            guard !records[i].pain, records[i].sets.count < Self.maxSets else { return false }
            records[i].sets.append(set)
        } else { records.append(Record(exerciseId: exerciseId, day: day, sets: [set], pain: false)) }
        return true
    }

    public mutating func hurt(_ exerciseId: String, day: String) {
        if let i = records.firstIndex(where: { $0.exerciseId == exerciseId }) { records[i].pain = true }
        else { records.append(Record(exerciseId: exerciseId, day: day, sets: [], pain: true)) }
        confirmed[exerciseId] = nil
    }

    /// Takes the last set of an exercise back.
    public mutating func undo(_ exerciseId: String) {
        guard let i = records.firstIndex(where: { $0.exerciseId == exerciseId }) else { return }
        if records[i].pain { records[i].pain = false } else if !records[i].sets.isEmpty { records[i].sets.removeLast() }
        if records[i].sets.isEmpty { records.remove(at: i) }
    }

    public struct Suggestion: Codable, Equatable, Sendable {
        public var exerciseId: String
        public var weightKg: Double
        /// For these repetitions, with two or three left.
        public var reps: Int
        /// The last set was still easy: more would have been possible, and there was no weight to show it.
        public var atLeast: Bool
        /// Even the lightest weight there is was too much for these repetitions.
        public var tooHeavy: Bool
        public var platesPerSideKg: [Double]?
    }

    /// The weight to start with for `reps` repetitions (the top of the range in the plan). nil before the exercise is done, or
    /// when it hurt.
    public func suggestion(_ exerciseId: String, reps: Int, gear: Loadable) -> Suggestion? {
        guard let lift = days.lazy.flatMap(\.lifts).first(where: { $0.exerciseId == exerciseId }), step(lift, gear: gear) == .done,
              let r = records.first(where: { $0.exerciseId == exerciseId }) else { return nil }
        let raw = r.sets.map { TestWeekCheck.working(weightKg: $0.weightKg, reps: $0.reps, reserve: $0.left.reps, target: reps, spare: beginner ? 3 : 2) }.max() ?? 0
        // Never heavier than what was lifted, unless that was easy.
        let top = r.sets.map(\.weightKg).max() ?? 0, last = r.sets[r.sets.count - 1]
        let limit = reps >= Self.reps ? top : top * 1.1
        let weight = gear.down(to: min(raw, limit))
        return Suggestion(exerciseId: exerciseId, weightKg: weight, reps: reps, atLeast: last.left == .more || last.left == .fourOrFive, tooHeavy: raw < weight * 0.95,
                          platesPerSideKg: gear.platesPerSide(weight))
    }

    public enum Standing: Equatable, Sendable {
        case today(Day)
        /// The next day that has something open.
        case next(day: String)
        case finished
    }

    /// Why nobody is asked to lift today, whatever the week says. The open day stays open.
    public enum Wait: String, Codable, CaseIterable, Sendable {
        /// A warning sign is open, or weights are not to go up at the moment.
        case limits
        /// The training is paused, or the first easier days after it are running.
        case paused
        /// This morning's advice is to rest.
        case rest
    }

    public func isDone(_ lift: Lift, gear: Loadable) -> Bool { if case .set = step(lift, gear: gear) { return false } else { return true } }

    /// Where the week stands. A day that was missed simply waits: its lifts are offered today.
    public func standing(today: String, gear: (String) -> Loadable) -> Standing {
        let open = days.compactMap { d -> Day? in
            let left = d.lifts.filter { !isDone($0, gear: gear($0.exerciseId)) }
            return left.isEmpty ? nil : Day(day: d.day, lifts: left)
        }
        guard let first = open.first else { return .finished }
        // One day at a time: nothing further today when a day was already done today.
        let begun = Set(records.filter { $0.day == today }.map(\.exerciseId))
        if !begun.isEmpty, !first.lifts.contains(where: { begun.contains($0.exerciseId) }), !days.contains(where: { d in
            d.day == first.day && d.lifts.contains { begun.contains($0.exerciseId) } }) {
            return .next(day: max(first.day, StudioDay.add(today, 1)))
        }
        return first.day <= today ? .today(first) : .next(day: first.day)
    }

    /// The sets as an ordinary workout, so the history, the volume and the next weights know them.
    public func workout(day: String, title: String, id: UUID, startedAt: Int, endedAt: Int) -> NativeWorkout? {
        let mine = records.filter { $0.day == day && !$0.sets.isEmpty }
        guard !mine.isEmpty else { return nil }
        return NativeWorkout(id: id, title: title, startedAt: startedAt, endedAt: max(startedAt + 60, endedAt), plannedDay: day, routineIds: [],
                             exercises: mine.map { r in
            NativeWorkoutExercise(exerciseId: r.exerciseId, sets: r.sets.enumerated().map { i, s in
                NativeWorkoutSet(index: i, weightKg: s.weightKg, reps: s.reps, effort: TrainingEffortRating(scale: .rir, value: Double(s.left.reps)), isCompleted: true)
            })
        }, tracker: nil)
    }

    /// The weight for a working set of `reps`, from the confirmed one: more repetitions take less, fewer take more, and never above
    /// what was lifted here except a little for short sets.
    func weight(_ exerciseId: String, reps: Int, gear: Loadable) -> Double? {
        guard let kg = confirmed[exerciseId] else { return nil }
        guard let at = confirmedReps?[exerciseId], at != reps else { return kg }
        let spare = beginner ? 3 : 2
        let top = max(kg, records.first { $0.exerciseId == exerciseId }?.sets.map(\.weightKg).max() ?? kg)
        let raw = TestWeekCheck.working(weightKg: kg, reps: at, reserve: spare, target: reps, spare: spare)
        return gear.down(to: min(raw, reps >= Self.reps ? top : top * 1.1))
    }

    /// The confirmed weights written into the working sets of a plan, from `today` on. Each set gets the weight for its own
    /// repetitions: a heavy and a light day of one week are not the same. Weeks gone by stay as they were trained.
    public func applied(to plan: StudioPlan, today: String, now: Int, gear: (String) -> Loadable) -> StudioPlan {
        guard !confirmed.isEmpty else { return plan }
        func fit(_ s: StudioSession) -> StudioSession {
            guard case .strength(var c) = s.content else { return s }
            c.exercises = c.exercises.map { e in
                guard confirmed[e.exerciseId] != nil else { return e }
                var e = e
                e.sets = e.sets.map { set in
                    guard set.kind != .warmup, set.kind != .backoff, let kg = weight(e.exerciseId, reps: set.repsMax ?? set.repsMin ?? 10, gear: gear(e.exerciseId)) else { return set }
                    var set = set; set.weightKg = kg; return set
                }
                return e
            }
            var s = s; s.content = .strength(c); return s
        }
        var p = plan
        let current = plan.weekIndexOrNext(of: today)
        p.phases = p.phases.map { var x = $0; x.template = $0.template.map(fit); return x }
        p.overrides = p.overrides.mapValues { $0.map(fit) }
        for week in 0..<max(0, min(current + 1, plan.totalWeeks)) {
            let old = plan.dated(plan.plainWeek(week), week: week)
            let kept = old.map { week == current && $0.day >= today ? fit($0.session) : $0.session }
            // Written out only where the new weights would otherwise reach back.
            if plan.overrides[week] != nil || p.plainWeek(week) != kept { p.overrides[week] = kept }
        }
        if p != plan { p.updatedAt = max(now, plan.updatedAt + 1) }
        return p
    }
}
