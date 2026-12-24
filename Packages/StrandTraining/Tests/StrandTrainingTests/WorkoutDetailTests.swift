import XCTest
@testable import StrandTraining

final class WorkoutDetailTests: XCTestCase {
    func testWithoutAChoiceEverythingStaysAsItWas() {
        XCTAssertEqual(WorkoutDetail.resolve(nil), .full)
        XCTAssertEqual(WorkoutDetail.resolve("nonsense"), .full)
        XCTAssertEqual(WorkoutDetail.resolve("guided"), .guided)
    }

    func testALevelIsOfferedOnceAndOnlyWhereItFits() {
        XCTAssertEqual(WorkoutDetail.offer(stored: nil, offered: nil, sessions: 0), .guided)
        XCTAssertNil(WorkoutDetail.offer(stored: nil, offered: "guided", sessions: 0), "asked before")
        XCTAssertNil(WorkoutDetail.offer(stored: nil, offered: nil, sessions: 40), "a settled lifter is not asked")
        XCTAssertNil(WorkoutDetail.offer(stored: "full", offered: nil, sessions: 0), "chosen")
        XCTAssertNil(WorkoutDetail.offer(stored: "guided", offered: "guided", sessions: 3))
        XCTAssertEqual(WorkoutDetail.offer(stored: "guided", offered: "guided", sessions: 8), .normal)
        XCTAssertNil(WorkoutDetail.offer(stored: "guided", offered: WorkoutDetail.adding(.normal, to: "guided"), sessions: 9))
        XCTAssertNil(WorkoutDetail.offer(stored: "normal", offered: nil, sessions: 90))
    }

    private func draft(_ done: [[Bool]], warmup: Bool = false) -> WorkoutDraft {
        var d = WorkoutDraft(title: "A", startedAt: 1, plannedDay: "2026-12-24")
        d.exercises = done.enumerated().map { i, sets in
            var e = NativeWorkoutExercise(exerciseId: "e\(i)", sets: sets.enumerated().map { k, isDone in
                var s = NativeWorkoutSet(index: k, phase: warmup && i == 0 && k == 0 ? .warmup : .work, reps: 8)
                s.isCompleted = isDone
                return s
            })
            e.restSeconds = 60
            return e
        }
        return d
    }

    func testTheStepIsTheNextOpenSetAndNamesWhatFollows() throws {
        let first = try XCTUnwrap(GuidedLogStep(draft([[true, false, false], [false]])))
        XCTAssertEqual([first.exerciseIndex, first.setIndex, first.number, first.of], [0, 1, 2, 3])
        XCTAssertEqual([first.done, first.total, first.next], [1, 4, 1])
        let last = try XCTUnwrap(GuidedLogStep(draft([[true], [true, false]])))
        XCTAssertEqual([last.exerciseIndex, last.setIndex, last.next], [1, 1, nil])
        XCTAssertNil(GuidedLogStep(draft([[true], [true]])), "nothing left")
        XCTAssertTrue(GuidedLogStep.leads(draft([[true], [true]])))
        XCTAssertFalse(GuidedLogStep.leads(draft([])), "an empty workout is not a finished one")
    }

    func testAWarmUpHasNoNumberAndIsNotCounted() throws {
        let step = try XCTUnwrap(GuidedLogStep(draft([[false, false, false]], warmup: true)))
        XCTAssertNil(step.number)
        XCTAssertEqual(step.of, 2)
    }
}
