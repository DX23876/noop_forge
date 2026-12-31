import XCTest
@testable import StrandTraining

final class SessionRatingSuggestionTests: XCTestCase {
    private func draft(_ sets: [NativeWorkoutSet]) -> WorkoutDraft {
        WorkoutDraft(title: "Push", startedAt: 1_000, plannedDay: "1970-01-01",
                     exercises: [NativeWorkoutExercise(exerciseId: "bench", sets: sets)])
    }

    private func set(_ index: Int, _ effort: TrainingEffortRating?, done: Bool = true,
                     phase: TrainingSetPhase = .work) -> NativeWorkoutSet {
        var s = NativeWorkoutSet(index: index, phase: phase, weightKg: 60, reps: 8)
        s.effort = effort
        s.isCompleted = done
        return s
    }

    private func rpe(_ value: Double) -> TrainingEffortRating? { TrainingEffortRating(scale: .rpe, value: value) }

    func testTheMeanOfTheRatedWorkingSets() {
        XCTAssertEqual(SessionRatingSuggestion.rpe(for: draft([set(0, rpe(7)), set(1, rpe(8)), set(2, rpe(9))])), 8)
        // Reps in reserve say the same on the other scale.
        let rir = TrainingEffortRating(scale: .rir, value: 1)
        XCTAssertEqual(SessionRatingSuggestion.rpe(for: draft([set(0, rir), set(1, rir)])), 9)
    }

    func testTooFewRatedSetsSuggestNothing() {
        XCTAssertNil(SessionRatingSuggestion.rpe(for: draft([set(0, nil), set(1, nil)])))
        XCTAssertNil(SessionRatingSuggestion.rpe(for: draft([set(0, rpe(9)), set(1, nil), set(2, nil)])))
        XCTAssertEqual(SessionRatingSuggestion.rpe(for: draft([set(0, rpe(9)), set(1, nil)])), 9)
    }

    func testWarmupsAndOpenSetsDoNotCount() {
        let sets = [set(0, rpe(2), phase: .warmup), set(1, rpe(8)), set(2, rpe(10), done: false)]
        XCTAssertEqual(SessionRatingSuggestion.rpe(for: draft(sets)), 8)
        XCTAssertNil(SessionRatingSuggestion.rpe(for: draft([])))
    }
}
