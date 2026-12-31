import XCTest
@testable import StrandTraining

final class WorkoutUndoTests: XCTestCase {
    private func exercise(_ id: String, done: Int, of count: Int, group: UUID? = nil) -> NativeWorkoutExercise {
        NativeWorkoutExercise(exerciseId: id, sets: (0..<count).map { NativeWorkoutSet(index: $0, isCompleted: $0 < done) },
                              supersetId: group)
    }

    private func draft(_ exercises: [NativeWorkoutExercise]) -> WorkoutDraft {
        WorkoutDraft(title: "Push", startedAt: 0, plannedDay: "2026-12-31", exercises: exercises)
    }

    func testARemovedExerciseComesBackInItsPlaceWithItsSets() throws {
        let before = draft([exercise("a", done: 1, of: 2), exercise("b", done: 2, of: 3), exercise("c", done: 0, of: 1)])
        var d = before
        let undo = try XCTUnwrap(NativeWorkoutEngine.undoPoint(for: d.exercises[1].id, in: d))
        try NativeWorkoutEngine.removeExercise(d.exercises[1].id, from: &d)
        XCTAssertEqual(d.exercises.count, 2)
        NativeWorkoutEngine.restore(undo, in: &d)
        XCTAssertEqual(d.exercises, before.exercises)
        XCTAssertEqual(d.cursor?.exerciseId, before.exercises[1].id)
    }

    func testTheSupersetIsWholeAgain() throws {
        let group = UUID()
        let before = draft([exercise("a", done: 0, of: 2, group: group), exercise("b", done: 0, of: 2, group: group)])
        var d = before
        let undo = try XCTUnwrap(NativeWorkoutEngine.undoPoint(for: d.exercises[0].id, in: d))
        try NativeWorkoutEngine.removeExercise(d.exercises[0].id, from: &d)
        XCTAssertNil(d.exercises[0].supersetId)
        NativeWorkoutEngine.restore(undo, in: &d)
        XCTAssertEqual(d.exercises, before.exercises)
    }

    func testSkippedSetsComeBackAndLaterChangesStay() throws {
        var d = draft([exercise("a", done: 1, of: 3)])
        let ids = d.exercises[0].sets.map(\.id)
        let undo = try XCTUnwrap(NativeWorkoutEngine.undoPoint(for: d.exercises[0].id, in: d))
        try NativeWorkoutEngine.skipRemainingSets(of: d.exercises[0].id, in: &d)
        d.exercises[0].sets[0].reps = 11
        NativeWorkoutEngine.restore(undo, in: &d)
        XCTAssertEqual(d.exercises[0].sets.map(\.id), ids)
        XCTAssertEqual(d.exercises[0].sets.map(\.index), [0, 1, 2])
        XCTAssertEqual(d.exercises[0].sets[0].reps, 11)
        XCTAssertFalse(d.exercises[0].sets[2].isCompleted)
    }

    func testItSurvivesTheWayThroughJSON() throws {
        let d = draft([exercise("a", done: 1, of: 2)])
        let undo = try XCTUnwrap(NativeWorkoutEngine.undoPoint(for: d.exercises[0].id, in: d))
        XCTAssertEqual(try JSONDecoder().decode(WorkoutUndo.self, from: JSONEncoder().encode(undo)), undo)
    }

    func testTheLastSetOfTheWorkoutStartsNoRest() {
        var d = draft([exercise("a", done: 2, of: 2)])
        d.exercises[0].restSeconds = 90
        XCTAssertNil(NativeWorkoutEngine.restTimer(afterSet: 1, ofExercise: 0, in: d, restPauseSeconds: 20, now: 0))
        d.exercises.append(exercise("b", done: 0, of: 1))
        XCTAssertNotNil(NativeWorkoutEngine.restTimer(afterSet: 1, ofExercise: 0, in: d, restPauseSeconds: 20, now: 0))
    }

    func testAHeldSetCountsOnPastItsGoal() throws {
        let timer = try XCTUnwrap(WorkoutTimerCoordinator.start(kind: .timedSet, seconds: 30, now: 0))
        XCTAssertEqual(RestTimerRules().reading(timer, now: 42).over, 12)
        XCTAssertEqual(RestTimerRules().reading(timer, now: 20).remaining, 10)
    }
}
