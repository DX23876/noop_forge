import Foundation
import StrandTraining

/// The next set selected by the same flow that handles a hands-free step. Both the logger and the
/// Lock Screen read this value, so a superset cannot show one set while a tap completes another.
struct StrengthNextSet: Equatable {
    let sessionId: UUID
    let setId: UUID
    let exercise: String
    /// The working-set number, nil for a warm-up or a drop or rest-pause segment, which have none.
    let number: Int?
    let label: String
    let heading: String
    let target: String?
    let canCompleteWithoutOpening: Bool

    static func setToComplete(in draft: WorkoutDraft, sessionId: UUID, setId: UUID,
                              modes: [String: TrainingMeasurementMode]) -> (exercise: Int, set: Int)? {
        NativeWorkoutEngine.setToComplete(in: draft, sessionId: sessionId, setId: setId, modes: modes)
    }

    /// What a surface that names one set calls it: "Set 2", "Warm-up", "Drop set" or "Rest-pause". Numbered
    /// as the logger's set column numbers it, so a segment never borrows the next set's number.
    static func label(of setIndex: Int, in sets: [NativeWorkoutSet]) -> String {
        switch WorkoutSetLabel.of(setIndex, in: sets) {
        case .warmup: return String(localized: "Warm-up")
        case .restPause: return String(localized: "Rest-pause")
        case .dropSet: return String(localized: "Drop set")
        case .working(let number): return String(localized: "Set \(number)")
        }
    }

    static func resolve(in draft: WorkoutDraft, titles: [String: String],
                        modes: [String: TrainingMeasurementMode],
                        unit: TrainingWeightUnit) -> StrengthNextSet? {
        guard let next = NativeWorkoutEngine.nextOpenSet(in: draft) else { return nil }
        let exercise = draft.exercises[next.exercise]
        let set = exercise.sets[next.set]
        let mode = modes[exercise.exerciseId]
        let target: String?
        switch mode {
        case .weightReps, .weightedBodyweight, .assistedBodyweight:
            if let weight = set.weightKg, let reps = set.reps {
                let sign = mode == .weightedBodyweight ? "+" : (mode == .assistedBodyweight ? "−" : "")
                target = "\(sign)\(TrainingPreferences.formattedWeight(weight, unit: unit)) × \(reps)"
            } else { target = nil }
        case .bodyweightReps, .repetitions:
            target = set.reps.map { String(localized: "\($0) reps") }
        case .weightDuration, .distanceWeight:
            // Loaded carries and holds: the weight is what the Lock Screen can say; time and distance are logged.
            target = set.weightKg.map { TrainingPreferences.formattedWeight($0, unit: unit) }
        case .duration, .distanceDuration, nil:
            target = nil
        }
        return StrengthNextSet(
            sessionId: draft.id, setId: set.id,
            exercise: titles[exercise.exerciseId] ?? exercise.exerciseId,
            number: NativeWorkoutEngine.workingSetNumber(of: next.set, in: exercise.sets),
            label: label(of: next.set, in: exercise.sets),
            heading: String(localized: "Up next"), target: target,
            canCompleteWithoutOpening: setToComplete(in: draft, sessionId: draft.id,
                                                     setId: set.id, modes: modes) != nil)
    }
}

extension StrengthNextSet {
    /// "Bench Press · Set 2 · 80 kg × 8", as the notification at the end of a rest says it on both phones.
    var line: String { [exercise, label, target].compactMap { $0 }.joined(separator: " · ") }
}
