import XCTest
@testable import NoopCore
import StrandCore
import StrandTraining
import WhoopStore

final class CoreTrainingExchangeTests: XCTestCase {
    private func seeded() async throws -> (WhoopStore, TrainingRoutine) {
        let store = try await WhoopStore.inMemory()
        try await store.upsertTrainingExercises([TrainingExercise(id: "qa-press", title: "QA Press", mode: .weightReps, primaryMuscleId: "chest")], nowTs: 1)
        let routine = TrainingRoutine(title: "Push day", exercises: [
            RoutineExercise(exerciseId: "qa-press", sets: [.init(phase: .warmup, repsMin: 10), .init(targetWeightKg: 80, repsMin: 8, repsMax: 10)], restSeconds: 90)])
        try await store.upsertTrainingRoutine(routine)
        let owner = try await store.trainingRoutines().first?.programId
        try await store.replaceTrainingSchedule([.monday: [routine.id]], programId: owner)
        return (store, routine)
    }

    /// A shared plan read on another phone brings its routine, its exercise and its day.
    func testASharedPlanArrivesWhole() async throws {
        let (store, routine) = try await seeded()
        let text = try await CoreTrainingExchange.planFile(store: store, weekStartsOn: .monday)
        let other = try await WhoopStore.inMemory()
        let answer = await CoreTrainingExchange.importPlan(store: other, data: Data(text.utf8))
        XCTAssertEqual(answer, "ok")
        let plan = try await other.trainingPlan(weekStartsOn: .monday)
        XCTAssertEqual(plan.routines.map(\.title), ["Push day"])
        XCTAssertEqual(plan.schedule[.monday], [routine.id])
        let titles = try await other.trainingExercises().map(\.title)
        XCTAssertTrue(titles.contains("QA Press"))
        let openGym = await CoreTrainingExchange.importPlan(store: other, data: Data(#"{"opengym_plan":1}"#.utf8))
        let broken = await CoreTrainingExchange.importPlan(store: other, data: Data("no plan".utf8))
        XCTAssertEqual([openGym, broken], ["openGym", "invalid"])
    }

    func testThePrintedPlanNamesTheWeekAndTheSets() async throws {
        let (store, _) = try await seeded()
        let sheet = try await CoreTrainingExchange.planSheet(store: store, weekStartsOn: .sunday, generatedOn: "today")
        XCTAssertEqual(sheet.days.map(\.routines), ["Rest day", "Push day", "Rest day", "Rest day", "Rest day", "Rest day", "Rest day"], "Sunday first")
        XCTAssertNil(sheet.empty)
        let exercise = try XCTUnwrap(sheet.routines.first?.exercises.first)
        XCTAssertEqual(exercise.name, "QA Press")
        XCTAssertTrue(exercise.sets.contains("8–10"), exercise.sets)
        XCTAssertTrue(exercise.sets.contains("80"), exercise.sets)
    }

    /// The history is stored only after the review, once, and importing the file again adds nothing.
    func testAStrongHistoryIsReviewedThenStoredOnce() async throws {
        let (store, _) = try await seeded()
        let csv = Data("""
        Date,Workout Name,Exercise Name,Set Order,Weight,Reps,Distance,Seconds
        2026-09-12 18:00:00,Push,QA Press,1,80,5,0,0
        2026-09-12 18:00:00,Push,QA Press,2,80,5,0,0
        2026-09-14 18:00:00,Odd,Thing nobody knows,1,10,5,0,0
        """.utf8)
        for _ in 0..<2 {
            let preview = try await CoreTrainingExchange.shared.previewHistory(store: store, data: csv)
            XCTAssertEqual([preview.workouts, preview.exercises, preview.sets, preview.mapped, preview.skipped], [2, 2, 3, 1, 0])
            XCTAssertNotNil(preview.assumedUnit)
            let wrong = await CoreTrainingExchange.shared.importHistory(store: store, token: "other")
            let done = await CoreTrainingExchange.shared.importHistory(store: store, token: preview.token)
            let again = await CoreTrainingExchange.shared.importHistory(store: store, token: preview.token)
            XCTAssertEqual([wrong != nil, done != nil, again != nil], [false, true, false])
        }
        let stored = try await store.nativeWorkouts(from: 0, to: Int(Date().timeIntervalSince1970) * 2)
        XCTAssertEqual(stored.count, 2)
    }
}
