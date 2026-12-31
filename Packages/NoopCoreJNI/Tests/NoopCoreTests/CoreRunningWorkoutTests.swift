import Foundation
import XCTest
@testable import NoopCore
import StrandCore
import StrandTraining
import WhoopStore

/// One strength workout at a time: every start on Android ends in `training.startDraft`, which used to store the new
/// workout over the running one and take its logged sets with it.
@MainActor
final class CoreRunningWorkoutTests: XCTestCase {
    private func reader() async throws -> StoreReader {
        let r = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
        try await r.store.upsertTrainingExercises(TrainingStarterCatalog.exercises + BundledExerciseCatalog.exercises, nowTs: 1)
        return r
    }

    private func call(_ op: String, _ args: [String: Any], _ r: StoreReader) async throws -> [String: Any] {
        let text = await CoreStudio.run(op, args, reader: r)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    /// A workout with one ticked set, last changed `ago` seconds ago.
    @discardableResult
    private func running(_ r: StoreReader, done: Bool = true, ago: Int = 0, title: String = "Push") async throws -> WorkoutDraft {
        var set = NativeWorkoutSet(index: 0, weightKg: 60, reps: 8)
        set.isCompleted = done
        let last = Int(Date().timeIntervalSince1970) - ago
        var draft = WorkoutDraft(title: title, startedAt: last - 900, plannedDay: LogicalDay.key(Date()),
                                 exercises: [NativeWorkoutExercise(exerciseId: "noop:barbell-bench-press", sets: [set])])
        draft.updatedAt = last
        try await r.store.saveWorkoutDraft(draft)
        return draft
    }

    private func start(_ r: StoreReader, _ ids: [String], _ answer: CoreTraining.RunningAnswer? = nil) async -> CoreTraining.StartResult {
        await CoreTraining.start(reader: r, routineIds: ids, dismissedWorkoutSpans: [], answer: answer)
    }

    /// The start is refused, names the running workout and leaves it as it was; without one it starts.
    private func assertRefused(_ ids: [String], _ r: StoreReader, _ path: String, line: UInt = #line) async throws {
        let mine = try await running(r)
        let result = await start(r, ids)
        guard case .running(let other) = result else { return XCTFail("\(path) started over a running workout", line: line) }
        XCTAssertEqual(other.title, "Push", path, line: line)
        XCTAssertEqual(other.id, mine.id.uuidString, path, line: line)
        XCTAssertEqual(other.doneSets, 1, path, line: line)
        let kept = try await r.store.workoutDraft()
        XCTAssertEqual(kept, mine, path, line: line)

        _ = try await r.store.deleteWorkoutDraft(id: mine.id)
        guard case .started(let draft) = await start(r, ids) else { return XCTFail("\(path) does not start", line: line) }
        XCTAssertEqual(draft.routineIds.map(\.uuidString), ids, path, line: line)
    }

    private func routine(_ r: StoreReader) async throws -> TrainingRoutine {
        let routine = TrainingRoutine(title: "Pull", exercises: [
            RoutineExercise(exerciseId: "noop:back-squat", sets: [RoutineSetPlan(phase: .work, targetWeightKg: 60, repsMin: 5, repsMax: 5)])])
        try await r.store.upsertTrainingRoutine(routine)
        return routine
    }

    // MARK: Every way to start

    /// The Training tab, the Today card, the Strength hub and the Studio's home hand over a routine's id.
    func testARoutine() async throws {
        let r = try await reader()
        try await assertRefused([try await routine(r).id.uuidString], r, "routine")
    }

    /// The free workout of the start sheet, the plus and the quick tile.
    func testAFreeWorkout() async throws {
        let r = try await reader()
        try await assertRefused([], r, "free workout")
    }

    func testTheSessionOfTheDay() async throws {
        let r = try await reader()
        let session = StudioSession(id: "d", family: .strength, effort: .steady, title: "Strength", weekday: .monday, minutes: 40,
                                    content: .strength(StudioStrength(exercises: [
                                        StudioExercise(exerciseId: "noop:back-squat", sets: [StudioSet(repsMin: 8)])])))
        let answer = try await call("studio.day.start", ["session": try XCTUnwrap(CoreStudio.encode(session))], r)
        try await assertRefused([try XCTUnwrap(answer["routineId"] as? String, "\(answer)")], r, "day session")
    }

    func testARecordDay() async throws {
        let r = try await reader()
        let answer = try await call("studio.record.start", ["day": StoreReader.localDayKey(Date()), "demo": "lift"], r)
        try await assertRefused([try XCTUnwrap(answer["routineId"] as? String, "\(answer)")], r, "record day")
    }

    func testASkillLadder() async throws {
        let r = try await reader()
        let answer = try await call("studio.skills.start", ["ladder": "pullUp"], r)
        try await assertRefused([try XCTUnwrap(answer["routineId"] as? String, "\(answer)")], r, "skill ladder")
    }

    func testTheFirstWorkoutOfTheStudio() async throws {
        let r = try await reader()
        _ = try await call("studio.load", [:], r)
        let found = try await call("studio.first.workout", ["wish": "strength", "minutes": 30, "place": "gym"], r)
        let answer = try await call("studio.first.start", ["plan": try XCTUnwrap(found["plan"])], r)
        try await assertRefused([try XCTUnwrap(answer["routineId"] as? String, "\(answer)")], r, "first workout")
    }

    func testAReadyStrengthProgramme() async throws {
        let r = try await reader()
        let library = try await r.store.trainingExercises()
        let template = try XCTUnwrap(TrainingProgramCatalog.templates(exercises: library).first)
        let made = await CorePlans.useTemplate(store: r.store, id: template.id, weightStepKg: 2.5)
        XCTAssertNotNil(made)
        let routines = try await r.store.trainingRoutines()
        try await assertRefused([try XCTUnwrap(routines.first).id.uuidString], r, "programme")
    }

    /// A tile, Siri or the app icon asks the core first: a running workout means back to it, whatever was asked for.
    func testAQuickTileLeadsBackToTheRunningWorkout() throws {
        let text = CoreQuickAction.workout(["running": true, "recent": ["Strength"], "asked": "Strength"])
        XCTAssertTrue(text.contains("backToRunning"), text)
    }

    // MARK: The answers

    func testSavingTheRunningOneKeepsItsDoneSetsAndStartsTheNewOne() async throws {
        let r = try await reader()
        let mine = try await running(r)
        let next = try await routine(r)
        let result = await start(r, [next.id.uuidString], .init(choice: .save, id: mine.id.uuidString))
        guard case .started(let draft) = result else { return XCTFail("\(result)") }
        XCTAssertEqual(draft.routineIds, [next.id])
        let history = try await r.store.nativeWorkouts(from: 0, to: Int.max)
        XCTAssertEqual(history.map(\.id), [mine.id])
        XCTAssertEqual(history.first?.exercises.first?.sets.count, 1)
    }

    /// Through the phone's own changes: ticking a set lets the page move on again after every exercise.
    func testThePageMovesOnAfterEveryExercise() async throws {
        let r = try await reader()
        let exercises = ["noop:barbell-bench-press", "noop:back-squat", "noop:barbell-row"].map {
            NativeWorkoutExercise(exerciseId: $0, sets: [NativeWorkoutSet(index: 0, weightKg: 60, reps: 8)])
        }
        let draft = WorkoutDraft(title: "Push", startedAt: Int(Date().timeIntervalSince1970), plannedDay: LogicalDay.key(Date()), exercises: exercises)
        try await r.store.saveWorkoutDraft(draft)
        let early = await CoreTraining.changeDraft(store: r.store, args: ["change": "moveOn"])
        XCTAssertNil(early?.cursor, "nothing is done yet")
        for at in 0..<2 {
            let tick: [String: Any] = ["change": "set", "exercise": exercises[at].id.uuidString, "set": exercises[at].sets[0].id.uuidString, "done": true]
            _ = await CoreTraining.changeDraft(store: r.store, args: tick)
            let moved = await CoreTraining.changeDraft(store: r.store, args: ["change": "moveOn"])
            XCTAssertEqual(moved?.cursor?.exerciseId, exercises[at + 1].id)
        }
    }

    func testDroppingTheRunningOneLeavesNoHistory() async throws {
        let r = try await reader()
        let mine = try await running(r)
        guard case .started = await start(r, [], .init(choice: .discard, id: mine.id.uuidString)) else { return XCTFail("not started") }
        let history = try await r.store.nativeWorkouts(from: 0, to: Int.max)
        XCTAssertTrue(history.isEmpty)
    }

    /// The answer counts for the workout it was given about, not for one that took its place meanwhile.
    func testAnAnswerAboutAnotherWorkoutAsksAgain() async throws {
        let r = try await reader()
        let mine = try await running(r)
        guard case .running(let other) = await start(r, [], .init(choice: .discard, id: UUID().uuidString)) else {
            return XCTFail("an answer about another workout dropped this one")
        }
        XCTAssertEqual(other.id, mine.id.uuidString)
    }

    func testAWorkoutWithoutADoneSetIsNamedButCannotBeSaved() async throws {
        let r = try await reader()
        let mine = try await running(r, done: false)
        guard case .running(let other) = await start(r, []) else { return XCTFail("started over it") }
        XCTAssertFalse(other.holdsWork)
        guard case .running(let still) = await start(r, [], .init(choice: .save, id: mine.id.uuidString)) else { return XCTFail("saved nothing") }
        XCTAssertEqual(still.problem, "noCompletedWork")
    }

    // MARK: The store

    func testADraftWithDoneSetsIsNeverReplaced() async throws {
        let r = try await reader()
        let mine = try await running(r)
        let other = WorkoutDraft(title: "Other", startedAt: mine.updatedAt + 60, plannedDay: mine.plannedDay)
        do {
            try await r.store.saveWorkoutDraft(other)
            XCTFail("another workout was stored over the running one")
        } catch { XCTAssertEqual(error as? WhoopStore.WorkoutDraftError, .otherRunning(mine.id)) }
        var changed = mine
        changed.note = "still mine"
        try await r.store.saveWorkoutDraft(changed)
        let kept = try await r.store.workoutDraft()
        XCTAssertEqual(kept?.note, "still mine")
    }

    // MARK: Forgotten

    func testAForgottenWorkoutIsAskedAboutAndEndsAtItsLastChange() async throws {
        let r = try await reader()
        try await running(r, ago: 3 * 3_600)
        let early = await CoreTraining.forgotten(store: r.store)
        XCTAssertNil(early, "three hours are a long workout")
        let kept = try await r.store.workoutDraft()
        _ = try await r.store.deleteWorkoutDraft(id: try XCTUnwrap(kept).id)

        let mine = try await running(r, ago: 5 * 3_600)
        let asked = await CoreTraining.forgotten(store: r.store)
        XCTAssertEqual(asked?.title, "Push")
        let saved = await CoreTraining.settleForgotten(store: r.store, id: mine.id.uuidString, choice: .save)
        XCTAssertEqual(saved.workout?.endedAt, mine.updatedAt)
    }

    /// Started anew hours later, the old one is saved with its own end and not with the new start.
    func testStartingOverAForgottenOneSavesItWithItsLastChange() async throws {
        let r = try await reader()
        let mine = try await running(r, ago: 6 * 3_600)
        guard case .started = await start(r, [], .init(choice: .save, id: mine.id.uuidString)) else { return XCTFail("not started") }
        let history = try await r.store.nativeWorkouts(from: 0, to: Int.max)
        XCTAssertEqual(history.first?.endedAt, mine.updatedAt)
    }

    func testGoingOnWithAForgottenOneDoesNotAskAgainAtOnce() async throws {
        let r = try await reader()
        let mine = try await running(r, ago: 5 * 3_600)
        let result = await CoreTraining.settleForgotten(store: r.store, id: mine.id.uuidString, choice: .resume)
        XCTAssertEqual(result.outcome, .saved)
        let again = await CoreTraining.forgotten(store: r.store)
        XCTAssertNil(again)
        let kept = try await r.store.workoutDraft()
        XCTAssertEqual(kept?.id, mine.id)
    }

    func testAForgottenOneWithoutADoneSetGoesWithoutAQuestion() async throws {
        let r = try await reader()
        try await running(r, done: false, ago: 5 * 3_600)
        let asked = await CoreTraining.forgotten(store: r.store)
        XCTAssertNil(asked)
        let left = try await r.store.workoutDraft()
        XCTAssertNil(left)
    }

    // MARK: The bridge

    func testTheBridgeNamesTheRunningWorkout() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("running-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock {
            ShadowSession.stop()
            try? FileManager.default.removeItem(at: dir)
        }
        XCTAssertEqual(ShadowSession.start(path: dir.appendingPathComponent("core.sqlite").path, deviceId: "my-whoop"), 0)
        func json(_ op: String, _ args: String) async throws -> [String: Any] {
            let text = await CoreCall.run(op, args)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
        }
        let first = try await json("training.startDraft", #"{"routineIds":[]}"#)
        let id = try XCTUnwrap(first["id"] as? String)
        let second = try await json("training.startDraft", #"{"routineIds":[]}"#)
        XCTAssertNil(second["id"])
        let other = try XCTUnwrap(second["running"] as? [String: Any], "\(second)")
        XCTAssertEqual(other["id"] as? String, id)
        XCTAssertEqual(other["title"] as? String, first["title"] as? String)
        let third = try await json("training.startDraft", "{\"routineIds\":[],\"answer\":\"discard\",\"running\":\"\(id)\"}")
        XCTAssertNotNil(third["id"])
        XCTAssertNotEqual(third["id"] as? String, id)
    }
}
