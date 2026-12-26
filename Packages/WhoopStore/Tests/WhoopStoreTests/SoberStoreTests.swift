import XCTest
import GRDB
@testable import WhoopStore

/// The rows of the sober counter (migration v134): written together, read back oldest first, gone with their habit.
final class SoberStoreTests: XCTestCase {

    func testAHabitIsWrittenWithItsStretchesAndEntriesAndUpdatedInPlace() async throws {
        let store = try await WhoopStore.inMemory()
        var habit = SoberHabit(id: "h", kind: "caffeine", goal: "less", moneyPerWeek: 14.5, currency: "EUR",
                               minutesPerWeek: 60, usualPerWeek: 21, limitPerWeek: 7, createdTs: 100)
        let stretch = SoberStretch(id: "s", habitId: "h", startTs: 90)
        let use = SoberEntry(id: "u", habitId: "h", kind: "use", ts: 120, tzOffsetSeconds: 3600, amount: 2)
        let urge = SoberEntry(id: "e", habitId: "h", kind: "urge", ts: 110, tzOffsetSeconds: 3600, strength: 4,
                              trigger: "stress", helped: "walk", note: "n")
        try await store.saveSober(habit: habit, stretches: [stretch], entries: [use, urge])

        habit.limitPerWeek = 5
        try await store.saveSober(habit: habit)
        let habits = try await store.soberHabits()
        XCTAssertEqual(habits, [habit])
        let stretches = try await store.soberStretches(habitId: "h")
        XCTAssertEqual(stretches, [stretch], "changing the habit keeps its history")
        let entries = try await store.soberEntries(habitId: "h")
        XCTAssertEqual(entries, [urge, use])
    }

    func testDeletingAHabitTakesItsRowsAndNoOthers() async throws {
        let store = try await WhoopStore.inMemory()
        for id in ["a", "b"] {
            try await store.saveSober(habit: SoberHabit(id: id, kind: "sugar", createdTs: 1),
                                      stretches: [SoberStretch(id: "s\(id)", habitId: id, startTs: 1)],
                                      entries: [SoberEntry(id: "e\(id)", habitId: id, kind: "urge", ts: 2, tzOffsetSeconds: 0)])
        }
        let gone = try await store.deleteSoberHabit(id: "a")
        XCTAssertTrue(gone)
        let again = try await store.deleteSoberHabit(id: "a")
        XCTAssertFalse(again)
        let left = try await store.registryWriter.read { db in
            try ["soberHabit", "soberStretch", "soberEntry"].map { try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \($0)") ?? 0 }
        }
        XCTAssertEqual(left, [1, 1, 1])
    }

    func testAStoreFromBeforeTheCounterGetsTheTablesAndKeepsItsRows() async throws {
        let queue = try DatabaseQueue()
        try WhoopStore.makeMigrator().migrate(queue, upTo: "v133-spo2-pct-durable")
        try await queue.write { db in
            XCTAssertFalse(try db.tableExists("soberHabit"))
            try db.execute(sql: """
                INSERT INTO fastingWindow (id, startTs, endAsked, createdTs) VALUES ('f', 1, 0, 1)
                """)
        }
        try WhoopStore.makeMigrator().migrate(queue)
        try await queue.read { db in
            for table in ["soberHabit", "soberStretch", "soberEntry"] { XCTAssertTrue(try db.tableExists(table), table) }
            XCTAssertEqual(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM fastingWindow"), 1)
        }
    }
}
