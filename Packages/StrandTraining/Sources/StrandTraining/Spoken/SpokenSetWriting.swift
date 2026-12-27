import Foundation

// From a spoken set to the workout that is running: what stands open while somebody speaks, a value typed for a part that was
// not said, and the row the set goes into. Both phones use these, so a spoken set lands in the same row on each.
//
// Analysis migration required: no. The wearer's input, stored as if it had been typed into the row.

extension SpokenSet {
    /// The set a spoken one can repeat or correct: the last one ticked off in the exercise the session is at, else in the last
    /// exercise that has one. `exerciseId` narrows it to an exercise that was named.
    public static func lastDone(in draft: WorkoutDraft, of exerciseId: String? = nil) -> (exercise: Int, set: Int)? {
        func last(_ e: Int) -> (exercise: Int, set: Int)? {
            draft.exercises[e].sets.lastIndex { $0.isCompleted && !$0.isClusterSegment }.map { (e, $0) }
        }
        let entries = draft.exercises.indices.filter { exerciseId == nil || draft.exercises[$0].exerciseId == exerciseId }
        if let e = entries.first(where: { draft.exercises[$0].id == draft.cursor?.exerciseId }), let found = last(e) { return found }
        return entries.reversed().lazy.compactMap(last).first
    }

    /// What is open while somebody speaks at the row of `entry`. `chosen` is the exercise the wearer picked when a name fitted
    /// several.
    public static func context(draft: WorkoutDraft, entry: UUID?, chosen: String? = nil, exercises: [TrainingExercise], language: String,
                               unit: WeightUnit) -> Context {
        // An exercise done with added weight today takes a weight, whatever the catalogue says.
        let library = exercises.map { exercise -> TrainingExercise in
            guard let kept = draft.exercises.last(where: { $0.exerciseId == exercise.id })?.equipmentSnapshot?.loadSemantics else { return exercise }
            var own = exercise
            own.loadSemantics = kept
            return own
        }
        let here = draft.exercises.first { $0.id == entry }?.exerciseId
        // The last set speaks for the exercise it was done on: the one in front of the wearer first.
        let last = (chosen ?? here).flatMap { lastDone(in: draft, of: $0) } ?? lastDone(in: draft)
        return Context(language: language, unit: unit, exercises: library, currentExerciseId: chosen ?? here,
                       lastSet: last.map { draft.exercises[$0.exercise].sets[$0.set] },
                       lastSetExerciseId: last.map { draft.exercises[$0.exercise].exerciseId },
                       recentExerciseIds: Set(draft.exercises.map(\.exerciseId)))
    }
}

extension SpokenSet.Proposal {
    /// Everything the exercise needs was said or typed.
    public var isComplete: Bool { exercise != nil && missing.isEmpty }

    /// The proposal with a number the wearer typed for a part that was missing; nil when it is none a set can have.
    public func filled(_ field: SpokenSet.Field, typed: String, unit: SpokenSet.WeightUnit) -> Self? {
        let text = String(typed.trimmingCharacters(in: .whitespaces).map { c -> Character in
            if let digit = c.wholeNumberValue, (0...9).contains(digit) { return Character(String(digit)) }
            return c == "," || c == "\u{066B}" ? "." : c
        })
        guard text.allSatisfy({ $0.isNumber || $0 == "." }), let value = Double(text), value.isFinite, value > 0 else { return nil }
        func count(_ limit: Int) -> SpokenSet.Count? {
            value == value.rounded() && value <= Double(limit) ? SpokenSet.Count(value: Int(value), origin: .said) : nil
        }
        var next = self
        switch field {
        case .weight:
            let kg = value * unit.kilograms
            guard kg <= 700 else { return nil }
            next.weight = .init(kg: kg, amount: value, unit: unit, origin: .said)
        case .reps: guard let c = count(1000) else { return nil }; next.reps = c
        case .left: guard let c = count(1000) else { return nil }; next.leftReps = c
        case .right: guard let c = count(1000) else { return nil }; next.rightReps = c
        case .seconds: guard let c = count(21_600) else { return nil }; next.seconds = c
        case .distance: guard value <= 100_000 else { return nil }; next.metres = value
        case .exercise, .effort: return nil
        }
        next.missing.removeAll { $0 == field }
        return next
    }
}

extension NativeWorkoutEngine {
    /// Puts a confirmed proposal into the workout and says which row it is; a new set is not ticked off yet, that is the logger's
    /// own step with its rest and its next weight. Nil when the exercise is not in the workout or there is no set to correct.
    ///
    /// Only what was said, typed or taken from the last set is written. A number the row still carried from the plan or the last
    /// session goes, since the wearer never confirmed it.
    public static func write(_ proposal: SpokenSet.Proposal, near entry: UUID?, definition: TrainingExercise?,
                             in draft: inout WorkoutDraft) -> (exercise: Int, set: Int)? {
        guard let id = proposal.exercise?.id else { return nil }
        func inputs(_ e: Int) -> [TrainingSetColumns.Input] {
            TrainingSetColumns.inputs(mode: definition?.mode ?? .weightReps, semantics: draft.exercises[e].equipmentSnapshot?.loadSemantics ?? definition?.loadSemantics,
                                      unilateral: definition?.isUnilateral == true)
        }
        if proposal.kind == .correctsLast {
            guard let at = SpokenSet.lastDone(in: draft, of: id) else { return nil }
            let columns = inputs(at.exercise)
            editSet(at.set, ofExercise: at.exercise, in: &draft) { correct(&$0, proposal, columns) }
            return at
        }
        guard proposal.isComplete else { return nil }
        let phase: TrainingSetPhase = proposal.warmup ? .warmup : .work
        func open(_ e: Int) -> Int? { draft.exercises[e].sets.firstIndex { !$0.isCompleted && !$0.isClusterSegment && $0.phase == phase } }
        let entries = draft.exercises.indices.filter { draft.exercises[$0].exerciseId == id }
        guard let e = entries.first(where: { draft.exercises[$0].id == entry }) ?? entries.first(where: { open($0) != nil }) ?? entries.last else { return nil }
        let s: Int
        if let found = open(e) { s = found } else {
            guard (try? appendSet(to: draft.exercises[e].id, in: &draft)) != nil, let added = draft.exercises[e].sets.indices.last else { return nil }
            draft.exercises[e].sets[added].phase = phase
            s = added
        }
        let columns = inputs(e)
        editSet(s, ofExercise: e, in: &draft) { fill(&$0, proposal, columns) }
        return (e, s)
    }

    /// The set as the proposal says it, for the sentence before the yes: a correction on top of the set it corrects.
    public static func preview(_ proposal: SpokenSet.Proposal, over last: NativeWorkoutSet?, definition: TrainingExercise?,
                               semantics: ExerciseLoadSemantics?) -> NativeWorkoutSet {
        let columns = TrainingSetColumns.inputs(mode: definition?.mode ?? .weightReps, semantics: semantics ?? definition?.loadSemantics,
                                                unilateral: definition?.isUnilateral == true)
        var set = proposal.kind == .correctsLast ? last ?? NativeWorkoutSet(index: 0) : NativeWorkoutSet(index: 0)
        if proposal.kind == .correctsLast { correct(&set, proposal, columns) } else { fill(&set, proposal, columns) }
        return set
    }

    private static func fill(_ set: inout NativeWorkoutSet, _ p: SpokenSet.Proposal, _ columns: [TrainingSetColumns.Input]) {
        if columns.contains(.weight) { set.weightKg = p.weight?.kg }
        if columns.contains(.reps) { set.reps = p.reps?.value }
        if columns.contains(.left) {
            set.leftReps = (p.leftReps ?? p.reps)?.value
            set.rightReps = (p.rightReps ?? p.reps)?.value
            set.reps = nil
        }
        if columns.contains(.seconds) { set.durationS = p.seconds?.value }
        if columns.contains(.distance) { set.distanceM = p.metres }
        set.effort = p.effort
    }

    private static func correct(_ set: inout NativeWorkoutSet, _ p: SpokenSet.Proposal, _ columns: [TrainingSetColumns.Input]) {
        if columns.contains(.weight) {
            if let weight = p.weight { set.weightKg = weight.kg } else if p.bodyweightOnly { set.weightKg = nil }
        }
        if columns.contains(.reps), let reps = p.reps { set.reps = reps.value }
        if columns.contains(.left) {
            if let left = p.leftReps ?? p.reps { set.leftReps = left.value; set.reps = nil }
            if let right = p.rightReps ?? p.reps { set.rightReps = right.value; set.reps = nil }
        }
        if columns.contains(.seconds), let time = p.seconds { set.durationS = time.value }
        if columns.contains(.distance), let metres = p.metres { set.distanceM = metres }
        if let effort = p.effort { set.effort = effort }
    }
}
