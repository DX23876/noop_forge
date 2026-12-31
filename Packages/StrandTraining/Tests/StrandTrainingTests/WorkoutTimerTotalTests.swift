import XCTest
@testable import StrandTraining

final class WorkoutTimerTotalTests: XCTestCase {
    /// The rest bar began again at zero after a pause or ±15 seconds, since both start the running stretch anew.
    func testTheLengthSurvivesAPauseAndFollowsAChange() throws {
        let start = try XCTUnwrap(WorkoutTimerCoordinator.start(kind: .rest, seconds: 150, now: 1_000))
        XCTAssertEqual(WorkoutTimerCoordinator.total(start), 150)
        let paused = WorkoutTimerCoordinator.pause(start, now: 1_075)
        XCTAssertEqual(WorkoutTimerCoordinator.total(paused), 150)
        let resumed = WorkoutTimerCoordinator.resume(paused, now: 1_500)
        XCTAssertEqual(WorkoutTimerCoordinator.total(resumed), 150)
        XCTAssertEqual(WorkoutTimerCoordinator.remaining(resumed, now: 1_510), 65)
        let longer = WorkoutTimerCoordinator.adjust(resumed, by: 15, now: 1_510)
        XCTAssertEqual(WorkoutTimerCoordinator.total(longer), 165)
        let shorterInPause = WorkoutTimerCoordinator.adjust(paused, by: -15, now: 1_200)
        XCTAssertEqual(WorkoutTimerCoordinator.total(shorterInPause), 135)
    }
}

final class WorkoutMoveOnTests: XCTestCase {
    private func draft(_ sets: [Int], superset: Bool = false) -> WorkoutDraft {
        let group = superset ? UUID() : nil
        let exercises = sets.enumerated().map { i, n in
            NativeWorkoutExercise(exerciseId: "e\(i)",
                                  sets: (0..<n).map { NativeWorkoutSet(index: $0, phase: .work, weightKg: 20, reps: 8) },
                                  supersetId: group)
        }
        return WorkoutDraft(title: "T", startedAt: 1_000, plannedDay: "2026-12-31", exercises: exercises)
    }

    private func complete(_ e: Int, _ s: Int, in draft: inout WorkoutDraft) {
        draft.exercises[e].sets[s].isCompleted = true
        draft.cursor = .init(exerciseId: draft.exercises[e].id, setId: draft.exercises[e].sets.first { !$0.isCompleted }?.id)
    }

    func testTheNextExerciseOpensAfterTheLastSet() {
        var d = draft([2, 1])
        complete(0, 0, in: &d)
        XCTAssertFalse(NativeWorkoutEngine.moveOn(in: &d))
        complete(0, 1, in: &d)
        XCTAssertTrue(NativeWorkoutEngine.moveOn(in: &d))
        XCTAssertEqual(d.cursor?.exerciseId, d.exercises[1].id)
        XCTAssertFalse(NativeWorkoutEngine.moveOn(in: &d))
        complete(1, 0, in: &d)
        XCTAssertFalse(NativeWorkoutEngine.moveOn(in: &d), "nothing is open any more")
    }

    /// Moving the cursor must not change whose turn it is: a tie went to the member after the active one.
    func testASupersetAlternatesAndKeepsTheTurn() {
        var d = draft([2, 2], superset: true)
        for (e, s) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
            let turn = NativeWorkoutEngine.nextOpenSet(in: d)
            if d.cursor != nil { XCTAssertEqual(turn?.exercise, e); XCTAssertEqual(turn?.set, s) }
            complete(e, s, in: &d)
            let before = NativeWorkoutEngine.nextOpenSet(in: d)
            NativeWorkoutEngine.moveOn(in: &d)
            let after = NativeWorkoutEngine.nextOpenSet(in: d)
            XCTAssertEqual(before?.exercise, after?.exercise)
            XCTAssertEqual(before?.set, after?.set)
        }
        XCTAssertNil(NativeWorkoutEngine.nextOpenSet(in: d))
    }

    func testAnExerciseOpenedByHandStays() {
        var d = draft([1, 1])
        complete(0, 0, in: &d)
        d.cursor = .init(exerciseId: d.exercises[0].id, isAhead: true)
        XCTAssertFalse(NativeWorkoutEngine.moveOn(in: &d))
    }
}
