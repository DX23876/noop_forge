import XCTest
import GRDB
import StrandTraining
@testable import WhoopStore

final class DataRevisionsTests: XCTestCase {
    private func queue() throws -> (DatabaseQueue, DataRevisionObserver) {
        let db = try DatabaseQueue()
        try db.write { db in
            for table in ["sleepSession", "hrSample", "foodLogEntry", "hevyWorkout", "muscleRecoveryFeedback"] {
                try db.execute(sql: "CREATE TABLE \(table) (id INTEGER PRIMARY KEY, v INTEGER)")
            }
        }
        let observer = DataRevisionObserver()
        db.add(transactionObserver: observer, extent: .databaseLifetime)
        return (db, observer)
    }

    func testACommitBumpsOnlyTheKindsItWrote() throws {
        let (db, observer) = try queue()
        try db.write { db in
            try db.execute(sql: "INSERT INTO sleepSession (v) VALUES (1)")
            try db.execute(sql: "INSERT INTO sleepSession (v) VALUES (2)")
            try db.execute(sql: "INSERT INTO foodLogEntry (v) VALUES (3)")
        }
        var expected = DataRevisions()
        expected.sleep = 1
        expected.food = 1
        XCTAssertEqual(observer.revisions, expected, "one bump per kind and commit, however many rows")
    }

    func testRawStreamsAndRollbacksCountNothing() throws {
        let (db, observer) = try queue()
        try db.write { db in try db.execute(sql: "INSERT INTO hrSample (v) VALUES (1)") }
        XCTAssertEqual(observer.revisions, DataRevisions())
        try? db.write { db in
            try db.execute(sql: "INSERT INTO hevyWorkout (v) VALUES (1)")
            throw DatabaseError(resultCode: .SQLITE_ABORT)
        }
        XCTAssertEqual(observer.revisions, DataRevisions())
    }

    func testAKeyMovesOnlyWithItsOwnKinds() throws {
        let (db, observer) = try queue()
        let before = observer.revisions.key(.strength, .soreness)
        try db.write { db in try db.execute(sql: "INSERT INTO sleepSession (v) VALUES (1)") }
        XCTAssertEqual(observer.revisions.key(.strength, .soreness), before)
        try db.write { db in try db.execute(sql: "INSERT INTO muscleRecoveryFeedback (v) VALUES (1)") }
        XCTAssertNotEqual(observer.revisions.key(.strength, .soreness), before)
    }

    func testDerivedJournalTablesCountAndRawSleepStatesDoNot() {
        XCTAssertEqual(DataRevisions.kind(ofTable: "behaviourEffect"), .journal)
        XCTAssertEqual(DataRevisions.kind(ofTable: "hiddenPattern"), .journal)
        XCTAssertEqual(DataRevisions.kind(ofTable: "patternExperiment"), .journal)
        XCTAssertNil(DataRevisions.kind(ofTable: "sleepStateSample"))
    }

    func testTableKinds() {
        XCTAssertEqual(DataRevisions.kind(ofTable: "foodMealItem"), .food)
        for table in ["foodPlan", "foodChoice", "supplement", "supplementIntake"] { XCTAssertEqual(DataRevisions.kind(ofTable: table), .food, table) }
        XCTAssertEqual(DataRevisions.kind(ofTable: "liftSet"), .strength)
        XCTAssertEqual(DataRevisions.kind(ofTable: "trainingWorkoutSet"), .strength)
        XCTAssertEqual(DataRevisions.kind(ofTable: "workoutSourceMetadata"), .workouts)
        XCTAssertEqual(DataRevisions.kind(ofTable: "whoopEnergyBucket"), .energy)
        XCTAssertEqual(DataRevisions.kind(ofTable: "dailyMetric"), .daily)
        XCTAssertNil(DataRevisions.kind(ofTable: "rrInterval"))
        XCTAssertNil(DataRevisions.kind(ofTable: "cursors"))
    }

    /// Typing a set saves the running workout again and again; the training pages must not reload for it.
    func testEditingTheRunningWorkoutCountsOnlyItsStartAndEnd() async throws {
        let store = try await WhoopStore.inMemory()
        let before = store.dataRevisions.strength
        var draft = WorkoutDraft(title: "Push", startedAt: 1_000, plannedDay: "2026-12-28")
        try await store.saveWorkoutDraft(draft)
        XCTAssertEqual(store.dataRevisions.strength, before + 1, "a session started")
        for second in 1...5 {
            draft.updatedAt += second
            try await store.saveWorkoutDraft(draft)
        }
        XCTAssertEqual(store.dataRevisions.strength, before + 1, "its edits are nobody else's news")
        let stored = try await store.workoutDraft()
        XCTAssertEqual(stored?.updatedAt, draft.updatedAt, "and they are still saved")
        try await store.deleteWorkoutDraft(id: draft.id)
        XCTAssertEqual(store.dataRevisions.strength, before + 2, "the session is gone")
    }

    func testTheHealthRecordOfAFoodEntryIsNoNewFood() async throws {
        let store = try await WhoopStore.inMemory()
        let totals: FoodNutrientValues = ["energy_kcal": 100]
        let entries = ["a", "b"].map {
            FoodLogEntry(id: $0, loggedAt: 1_000, day: "2026-12-28", foodId: "bls:X", name: $0, grams: 100, per100g: totals,
                         totals: totals, origin: .search, createdAt: 0, updatedAt: 0)
        }
        _ = try await store.saveFoodLogEntries(entries)
        let shown = store.dataRevisions.food
        _ = try await store.foodLogEntries(from: "2026-12-28", to: "2026-12-28")
        try await store.setFoodLogHealthIds(["a": "h1", "b": "h2"])
        try await store.setFoodLogHealthId(entryId: "b", healthId: "h3")
        XCTAssertEqual(store.dataRevisions.food, shown)
        let stored = try await store.foodLogEntries(from: "2026-12-28", to: "2026-12-28")
        XCTAssertEqual(stored.map(\.healthId), ["h1", "h3"], "a later read still sees the ids")
    }

    func testTheStoreCountsItsOwnWrites() async throws {
        let store = try await WhoopStore.inMemory()
        let before = store.dataRevisions
        try await store.saveMuscleRecoveryFeedback(.init(muscleGroup: .chest, ts: 1_000, feeling: 1))
        XCTAssertEqual(store.dataRevisions.soreness, before.soreness + 1)
        XCTAssertEqual(store.dataRevisions.sleep, before.sleep)
    }
}
