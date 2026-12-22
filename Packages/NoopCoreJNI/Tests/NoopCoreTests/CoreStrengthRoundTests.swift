import XCTest
@testable import NoopCore
import StrandCore
import StrandTraining
import WhoopStore

/// The second strength round through the operations Kotlin calls (`training.round.*` and the new draft changes). The
/// rules have their own tests in the packages; these pin arguments, answers and what is stored.
final class CoreStrengthRoundTests: XCTestCase {
    private var saved: [String: Any] = [:]
    private let keys = CorePrefs.strengthKeys + [EquipmentProfiles.settingsKey]

    override func setUp() {
        super.setUp()
        for key in keys { saved[key] = UserDefaults.standard.object(forKey: key); UserDefaults.standard.removeObject(forKey: key) }
    }
    override func tearDown() {
        for key in keys { UserDefaults.standard.set(saved[key], forKey: key) }
        super.tearDown()
    }

    private func session() async throws -> (WhoopStore, StoreReader, WorkoutDraft) {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "active", registeredWhoopIds: [])
        var ids: [String] = []
        for title in ["Synthetic press", "Synthetic row"] {
            let id = await CoreTrainingLibrary.create(store: store, title: title, mode: "weight_reps",
                primary: "chest", equipment: "", instruction: "", unilateral: false)
            ids.append(try XCTUnwrap(id))
        }
        _ = await CoreTraining.startDraft(reader: reader, routineIds: [], dismissedWorkoutSpans: [])
        var draft: WorkoutDraft?
        for id in ids { draft = await CoreTraining.changeDraft(store: store, args: ["change": "addExercise", "exerciseId": id]) }
        return (store, reader, try XCTUnwrap(draft))
    }

    private func call(_ op: String, _ args: [String: Any] = [:], _ store: WhoopStore, _ reader: StoreReader) async throws -> Any {
        let answer = await CoreStrengthRound.perform("training.round." + op, args, store: store, reader: reader)
        return try JSONSerialization.jsonObject(with: Data(try XCTUnwrap(answer).utf8), options: .fragmentsAllowed)
    }
    private func ok(_ value: Any) -> Bool { (value as? [String: Any])?["ok"] as? Bool == true }

    func testTheOffersReadOnAnEmptyStoreAndAnswersAreKept() async throws {
        let (store, reader, _) = try await session()
        let empty = try await call("offers", [:], store, reader) as? [String: Any]
        XCTAssertNil(empty?["day"])
        XCTAssertEqual((empty?["stalls"] as? [Any])?.count, 0)

        let took = try await call("takeDay", ["choice": "both", "offerId": "strengthDay:x"], store, reader)
        XCTAssertTrue(ok(took))
        let after = try await call("offers", [:], store, reader) as? [String: Any]
        XCTAssertEqual(after?["dayTaken"] as? String, "both")
        _ = try await call("takeDayBack", [:], store, reader)
        XCTAssertTrue(TrainingPreferences.strengthAdjustments.days.isEmpty)

        let bad = try await call("takeDay", ["choice": "nothing"], store, reader)
        XCTAssertFalse(ok(bad))
        _ = try await call("ease", ["exerciseId": "bench"], store, reader)
        XCTAssertEqual(TrainingPreferences.strengthAdjustments.easedExercises.map(\.exerciseId), ["bench"])
        _ = try await call("stopEasing", ["exerciseId": "bench"], store, reader)
        XCTAssertTrue(TrainingPreferences.strengthAdjustments.easedExercises.isEmpty)
    }

    func testASessionsQuestionsAreAskedAndAnswered() async throws {
        let (store, reader, draft) = try await session()
        for (e, exercise) in draft.exercises.enumerated() {
            for set in exercise.sets {
                _ = await CoreTraining.changeDraft(store: store, args: ["change": "set", "exercise": exercise.id.uuidString,
                    "set": set.id.uuidString, "weightKg": 50 + e, "reps": 8, "done": true])
            }
        }
        // Finished later than it started, as a session is.
        let finished = await CoreTraining.finishDraft(store: store, sessionRPE: nil, now: Date().addingTimeInterval(1_800))
        let workout = try XCTUnwrap(finished.workout)
        let questions = try await call("questions", ["workoutId": workout.id.uuidString], store, reader) as? [[String: Any]]
        XCTAssertEqual(questions?.map { $0["muscleId"] as? String }, ["chest"])

        let answer: [String: Any] = ["workoutId": workout.id.uuidString, "day": StrengthDraftBuilder.day(workout),
                                     "muscleId": "chest", "load": "right", "jointPain": "none"]
        let stored = try await call("answerQuestion", ["answer": answer], store, reader)
        XCTAssertTrue(ok(stored))
        let again = try await call("questions", ["workoutId": workout.id.uuidString], store, reader) as? [[String: Any]]
        XCTAssertEqual((again?.first?["answer"] as? [String: Any])?["load"] as? String, "right")
    }

    func testAStructureChangeIsAppliedAndTakenBack() async throws {
        let (store, reader, first) = try await session()
        let kept = first.exercises[0]
        let routine = TrainingRoutine(title: "A", exercises: [RoutineExercise(exerciseId: kept.exerciseId, sets: [
            RoutineSetPlan(targetWeightKg: 50, repsMin: 8, repsMax: 8)])])
        try await store.upsertTrainingRoutine(routine)
        try await store.deleteWorkoutDraft(id: first.id)
        let started = await CoreTraining.startDraft(reader: reader, routineIds: [routine.id.uuidString], dismissedWorkoutSpans: [])
        XCTAssertEqual(started?.exercises.count, 1)
        let grown = await CoreTraining.changeDraft(store: store, args: ["change": "addExercise",
                                                                       "exerciseId": first.exercises[1].exerciseId])
        for exercise in try XCTUnwrap(grown).exercises {
            for set in exercise.sets {
                _ = await CoreTraining.changeDraft(store: store, args: ["change": "set", "exercise": exercise.id.uuidString,
                    "set": set.id.uuidString, "weightKg": 50, "reps": 8, "done": true])
            }
        }
        let finished = await CoreTraining.finishDraft(store: store, sessionRPE: nil, now: Date().addingTimeInterval(1_800))
        let workout = try XCTUnwrap(finished.workout)
        let update = try await call("structure", ["workoutId": workout.id.uuidString], store, reader) as? [String: Any]
        let changes = try XCTUnwrap(update?["changes"] as? [[String: Any]])
        XCTAssertEqual(changes.map { $0["kind"] as? String }, ["added"])
        let applied = try await call("applyStructure", ["workoutId": workout.id.uuidString,
                                                        "changes": changes.compactMap { $0["id"] as? String }], store, reader)
        let id = try XCTUnwrap((applied as? [String: Any])?["changeId"] as? String)
        var routines = try await store.trainingRoutines()
        XCTAssertEqual(routines.first?.exercises.count, 2)
        let list = try await call("changes", [:], store, reader) as? [[String: Any]]
        XCTAssertEqual(list?.map { $0["id"] as? String }, [id])
        let undone = try await call("undoChange", ["id": id], store, reader)
        XCTAssertTrue(ok(undone))
        routines = try await store.trainingRoutines()
        XCTAssertEqual(routines.first?.exercises.map(\.exerciseId), [kept.exerciseId])
    }

    func testACircuitRunsThroughTheDraftChanges() async throws {
        let (store, reader, draft) = try await session()
        func change(_ args: [String: Any]) async -> WorkoutDraft? { await CoreTraining.changeDraft(store: store, args: args) }
        let joined = await change(["change": "formSuperset", "exercises": draft.exercises.map(\.id.uuidString)])
        let group = try XCTUnwrap(joined?.exercises.first?.supersetId)
        let circuit = CoreRead.json(CircuitPlan(groupId: group, kind: .roundsForTime, rounds: 3))
        let set = await change(["change": "setCircuit", "circuit": circuit])
        XCTAssertEqual(set?.circuits?.count, 1)
        _ = await change(["change": "startCircuit", "group": group.uuidString])
        let clock = try await call("clock", [:], store, reader) as? [String: Any]
        let shown = (clock?["circuits"] as? [[String: Any]])?.first
        XCTAssertEqual(shown?["groupId"] as? String, group.uuidString)
        XCTAssertNotNil(shown?["moment"])
        let logged = await change(["change": "logRound", "group": group.uuidString])
        XCTAssertEqual(logged?.circuits?.first?.roundsDone, 1)
        XCTAssertEqual(logged?.exercises.map { $0.sets.filter(\.isCompleted).count }, [1, 1])
        let back = await change(["change": "undoRound", "group": group.uuidString])
        XCTAssertEqual(back?.circuits?.first?.roundsDone, 0)
        let unknown = await change(["change": "logRound", "group": UUID().uuidString])
        XCTAssertEqual(unknown?.circuits?.first?.roundsDone, 0)
    }

    func testATimedSetStartsAndStops() async throws {
        let (store, _, draft) = try await session()
        let exercise = draft.exercises[0], set = exercise.sets[0]
        let ids = ["exercise": exercise.id.uuidString, "set": set.id.uuidString]
        _ = await CoreTraining.changeDraft(store: store, args: ids.merging(["change": "set"]) { a, _ in a }
            .merging(["durationS": 30] as [String: Any]) { a, _ in a })
        let running = await CoreTraining.changeDraft(store: store, args: ids.merging(["change": "startTimedSet"]) { a, _ in a })
        XCTAssertEqual(running?.timer?.kind, .timedSet)
        let done = await CoreTraining.changeDraft(store: store, args: ["change": "finishTimedSet"])
        XCTAssertNil(done?.timer)
        XCTAssertEqual(done?.exercises[0].sets[0].isCompleted, true)
    }

    func testOwnWarmupStepsReachTheDraft() async throws {
        let (store, _, draft) = try await session()
        let exercise = draft.exercises[0]
        let wrote = await CorePrefs.write(key: WarmupSteps.settingsKey, value: #"[{"share":0.5,"reps":5}]"#, store: store)
        XCTAssertTrue(wrote)
        _ = await CoreTraining.changeDraft(store: store, args: ["change": "set", "exercise": exercise.id.uuidString,
            "set": exercise.sets[0].id.uuidString, "weightKg": 100, "reps": 5])
        let out = await CoreTraining.changeDraft(store: store, args: ["change": "addWarmup", "exercise": exercise.id.uuidString])
        XCTAssertEqual(out?.exercises[0].sets.filter { $0.phase == .warmup }.map(\.weightKg), [50])
    }

    func testOnlyReadableSettingsAreTaken() async throws {
        let bad = await CorePrefs.write(key: RestTimerRules.settingsKey, value: "loud", store: nil)
        XCTAssertFalse(bad)
        let good = await CorePrefs.write(key: RestTimerRules.settingsKey, value: #"{"countPastZero":true}"#, store: nil)
        XCTAssertTrue(good)
        XCTAssertTrue(TrainingPreferences.restRules.countPastZero)
    }

    /// Android's backup takes the settings the core holds, and a restore gives them back to it.
    func testTheStrengthSettingsTravelInTheBackup() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("core-strength-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("source.sqlite").path
        let store = try await WhoopStore(path: path)
        let owned = OwnedWeights(places: ["usual": ["dumbbell": [10, 12.5, 20]]])
        UserDefaults.standard.set(owned.encode(), forKey: OwnedWeights.settingsKey)
        let backup = dir.appendingPathComponent("noop.noopbak").path
        let exported = await CoreBackup.export(store: store, dbPath: path, to: backup, scratch: dir.path,
                                               appVersion: "13.2.0", appBuild: "1")
        XCTAssertEqual(exported, .done)
        UserDefaults.standard.removeObject(forKey: OwnedWeights.settingsKey)
        let target = dir.appendingPathComponent("target.sqlite").path
        _ = try await WhoopStore(path: target)
        XCTAssertEqual(CoreBackup.restore(from: backup, toDatabaseAt: target, scratch: dir.path), .imported)
        XCTAssertEqual(OwnedWeights.decode(UserDefaults.standard.string(forKey: OwnedWeights.settingsKey)), owned)
    }

    func testStrengthForARunnerIsPreviewedAndCreated() async throws {
        let (store, reader, _) = try await session()
        let before = try await store.trainingRoutines().count
        let args: [String: Any] = ["sport": "running", "daysToRace": 100, "gear": "gym", "titles": ["Lauf 1", "Lauf 2"]]
        let preview = try await call("endurance", args, store, reader) as? [String: Any]
        XCTAssertEqual(preview?["phase"] as? String, "build")
        XCTAssertEqual((preview?["routines"] as? [[String: Any]])?.count, 2)
        let untouched = try await store.trainingRoutines().count
        XCTAssertEqual(untouched, before)
        _ = try await call("endurance", args.merging(["create": true]) { a, _ in a }, store, reader)
        let after = try await store.trainingRoutines()
        XCTAssertEqual(after.count, before + 2)
        XCTAssertTrue(after.contains { $0.title == "Lauf 1" && !$0.exercises.isEmpty })
    }

    func testTheSearchFindsATypo() async throws {
        let (store, reader, _) = try await session()
        let ids = try await call("search", ["query": "synthetc pres"], store, reader) as? [String]
        let library = try await store.trainingExercises()
        XCTAssertEqual(library.first { $0.id == ids?.first }?.title, "Synthetic press")
    }

    func testAnUnknownTrainingMaxShowsNoStateAndARangeNeedsHistory() async throws {
        let (store, reader, draft) = try await session()
        let view = try await call("trainingMax", ["exerciseId": draft.exercises[0].exerciseId,
                                                  "plan": ["trainingMaxKg": 100, "from": "2026-12-01"]], store, reader) as? [String: Any]
        XCTAssertNil(view?["range"])
        XCTAssertEqual((view?["state"] as? [String: Any])?["week"] as? Int, 1)
        XCTAssertEqual((view?["sets"] as? [[String: Any]])?.count, 3)
    }
}
