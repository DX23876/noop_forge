import GRDB
import XCTest
@testable import WhoopStore

/// The migrations of round B over a store that ended at v133, as every phone has it before the update.
final class RoundBMigrationTests: XCTestCase {
    private let round = ["v134-sober-counter", "v135-medications", "v136-meal-plan", "v137-medals", "v138-route-digests",
                         "v139-removed-entries", "v140-food-recipe-cooked-weight", "v141-food-choice", "v142-supplements", "v143-food-plan",
                         "v144-rebuild-day-scan", "v145-day-plan", "v149-quick-sets", "v150-sleep-stage-correction"]

    func testTheyStandOnceAndInOrderAfterV133() {
        let all = WhoopStore.makeMigrator().migrations
        XCTAssertEqual(all.firstIndex(of: "v133-spo2-pct-durable").map { Array(all[($0 + 1)...]) }, round)
        XCTAssertEqual(Set(all).count, all.count)
        XCTAssertEqual(all.filter { $0.hasPrefix("v150-") }.count, 1)
        for n in 134...145 { XCTAssertEqual(all.filter { $0.hasPrefix("v\(n)-") }.count, 1, "v\(n)") }
    }

    /// GRDB runs a migration whenever it arrives, also on a store that already has a later one: here one with a hole at v138.
    func testAMigrationThatArrivesBeforeAnAppliedOneStillRuns() throws {
        let queue = try DatabaseQueue()
        try WhoopStore.makeMigrator().migrate(queue)
        try queue.write { db in
            try db.execute(sql: "DROP TABLE routeDigest; DELETE FROM grdb_migrations WHERE identifier = 'v138-route-digests'")
            try db.execute(sql: "INSERT INTO removedEntry (kind, key, removedAt) VALUES ('food', 'id:a', 1)")
        }
        try StoreMigrationStatus.migrate(WhoopStore.makeMigrator(), queue)
        XCTAssertTrue(try queue.read { try $0.tableExists("routeDigest") })
        XCTAssertEqual(try queue.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM removedEntry") }, 1)
    }

    /// Back to the build before: a store with migrations it has never heard of opens and keeps its rows.
    func testAnOlderBuildOpensTheStore() throws {
        let queue = try DatabaseQueue()
        try WhoopStore.makeMigrator().migrate(queue)
        try queue.write { try $0.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('v999-from-a-newer-build')") }
        XCTAssertNoThrow(try StoreMigrationStatus.migrate(WhoopStore.makeMigrator(), queue))
    }

    func testAStoreFromBeforeKeepsEveryRowAndGetsEveryTable() async throws {
        let old = try DatabaseQueue(), fresh = try DatabaseQueue()
        try WhoopStore.makeMigrator().migrate(old, upTo: "v133-spo2-pct-durable")
        try await old.write { db in
            try db.execute(sql: "INSERT INTO workout (deviceId, startTs, endTs, sport, source) VALUES ('strap', 1000, 4600, 'Running', 'manual')")
            try db.execute(sql: "INSERT INTO raceRecord (kind, id, json, updatedAt) VALUES ('race', 'r', '{}', 1)")
            try db.execute(sql: "INSERT INTO fastingWindow (id, startTs, endAsked, createdTs) VALUES ('f', 1, 0, 1)")
        }
        func counts(_ q: DatabaseQueue) async throws -> [String: Int] {
            try await q.read { db in
                let names = try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name <> 'grdb_migrations'")
                return try Dictionary(uniqueKeysWithValues: names.map { ($0, try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \"\($0)\"") ?? 0) })
            }
        }
        let before = try await counts(old)
        // One after the other, as an interrupted update may leave them.
        for name in round { try WhoopStore.makeMigrator().migrate(old, upTo: name) }
        let after = try await counts(old)
        for (table, n) in before { XCTAssertEqual(after[table], n, table) }
        let new = Set(after.keys).subtracting(before.keys)
        XCTAssertTrue(new.isSuperset(of: ["soberHabit", "soberStretch", "soberEntry", "routeDigest", "removedEntry", "foodChoice", "supplement", "supplementIntake", "foodPlan", "quickSet"]), "\(new)")
        XCTAssertTrue(new.allSatisfy { after[$0] == 0 })
        // The same store as one that never knew v133.
        try WhoopStore.makeMigrator().migrate(fresh)
        func schema(_ q: DatabaseQueue) async throws -> [String] {
            try await q.read { try String.fetchAll($0, sql: "SELECT type || name || COALESCE(sql, '') FROM sqlite_master ORDER BY 1") }
        }
        let a = try await schema(old), b = try await schema(fresh)
        XCTAssertEqual(a, b)
        let ok = try await old.read { try String.fetchOne($0, sql: "PRAGMA integrity_check") }
        XCTAssertEqual(ok, "ok")
    }
}
