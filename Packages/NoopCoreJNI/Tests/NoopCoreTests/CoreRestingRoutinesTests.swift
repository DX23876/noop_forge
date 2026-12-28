import Foundation
import XCTest
import StrandCore
import StrandTraining
import WhoopStore
@testable import NoopCore

/// The routines of plans nobody follows right now: the training page lists them, so what was saved can be opened.
@MainActor
final class CoreRestingRoutinesTests: XCTestCase {
    private func storeWithARestingPlan() async throws -> (WhoopStore, TrainingRoutine) {
        let store = try await WhoopStore.inMemory()
        var plan = try await store.trainingPrograms()[0]
        plan.title = "Winter block"
        try await store.upsertTrainingProgram(plan)
        let push = TrainingRoutine(title: "Push", programId: plan.id)
        try await store.upsertTrainingRoutine(push)
        try await store.replaceTrainingSchedule([.monday: [push.id]], programId: plan.id)
        _ = try await store.deactivateTrainingProgram(id: plan.id, day: "2026-12-28", now: 100)
        return (store, push)
    }

    func testTheSnapshotNamesTheRoutinesOfARestingPlan() async throws {
        let (store, push) = try await storeWithARestingPlan()
        // A Studio plan's own holder stays out of every list.
        let carrier = TrainingProgram(title: "Half marathon", origin: .init(kind: .builder, name: "studio:abc"))
        try await store.upsertTrainingProgram(carrier)
        try await store.upsertTrainingRoutine(TrainingRoutine(title: "Studio day", programId: carrier.id))

        let snapshot = await CoreTraining.snapshot(reader: StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []), days: 30, weekStartsOn: .monday,
                                                   dismissedWorkoutSpans: [])
        XCTAssertTrue(snapshot.plan.routines.isEmpty)
        XCTAssertEqual(snapshot.resting.map(\.routine.title), ["Push"])
        XCTAssertEqual(snapshot.resting.map(\.planTitle), ["Winter block"])
        XCTAssertEqual(snapshot.routineWeekdays[push.id.uuidString], [1])
        XCTAssertNotNil(snapshot.routineMuscles[push.id.uuidString])
    }

    func testARoutineMadeWithoutAFollowedPlanIsInTheList() async throws {
        let (store, _) = try await storeWithARestingPlan()
        let id = await CorePlans.createRoutine(store: store, title: "Pull", planId: nil)
        let snapshot = await CoreTraining.snapshot(reader: StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []), days: 30, weekStartsOn: .monday,
                                                   dismissedWorkoutSpans: [])
        XCTAssertEqual(snapshot.plan.routines.map(\.id.uuidString), [try XCTUnwrap(id)])
        XCTAssertEqual(snapshot.resting.map(\.routine.title), ["Push"])
    }

    func testARestingRoutineCanBeDuplicated() async throws {
        let (store, push) = try await storeWithARestingPlan()
        let copied = await CoreTraining.duplicateRoutine(store: store, id: push.id.uuidString, title: "Push copy")
        XCTAssertTrue(copied)
        let titles = try await store.trainingRoutines().map(\.title)
        XCTAssertEqual(Set(titles), ["Push", "Push copy"])
    }

    /// Whichever way a routine is saved, and whatever plan is followed, it stands on the training page afterwards.
    func testEveryWayToSaveARoutineEndsWhereItCanBeSeen() async throws {
        let now = Int(Date().timeIntervalSince1970)
        let ways: [(String, (WhoopStore, TrainingRoutine) async throws -> Void)] = [
            ("editor", { store, _ in _ = await CorePlans.editRoutine(store: store, args: ["op": "create", "title": "New"]) }),
            ("editor with exercises", { store, _ in _ = await CorePlans.createRoutine(store: store, title: "New", planId: nil) }),
            ("exercise library", { store, _ in _ = await CoreTraining.createRoutine(store: store, id: nil, title: "New", exerciseIds: []) }),
            ("starter", { store, _ in _ = await CoreTraining.addStarter(store: store, index: 0) }),
            ("copy", { store, old in _ = await CoreTraining.duplicateRoutine(store: store, id: old.id.uuidString, title: "New") }),
            ("import", { store, _ in
                var plan = TrainingPlan()
                plan.routines = [TrainingRoutine(title: "New")]
                try await store.mergeTrainingPlan(TrainingPlanArchive(plan: plan, exercises: []), nowTs: now)
            }),
        ]
        for (name, save) in ways {
            let (store, old) = try await storeWithARestingPlan()
            try await save(store, old)
            let snapshot = await CoreTraining.snapshot(reader: StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []),
                                                       days: 30, weekStartsOn: .monday, dismissedWorkoutSpans: [])
            let shown = Set((snapshot.plan.routines + snapshot.resting.map(\.routine)).map(\.id))
            let stored = Set(try await store.trainingRoutines().map(\.id))
            XCTAssertEqual(stored.count, 2, name)
            XCTAssertEqual(shown, stored, name)
        }
    }
}
