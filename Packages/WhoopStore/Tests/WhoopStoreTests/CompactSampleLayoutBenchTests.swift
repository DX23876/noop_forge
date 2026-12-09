import XCTest
import GRDB
@testable import WhoopStore

/// Opt-in measurement of the v100 to v103 conversion on a COPY of a real store, never on a live one.
/// Skipped unless `NOOP_COMPACT_BENCH_DB` names a database file; the file is migrated in place, so point
/// it at a throwaway copy. Prints the open (migration) time, the file size before, after the migration and
/// after a VACUUM, and the row counts, so the numbers in the layout decision can be re-measured on any
/// machine with any copy:
///
///     NOOP_COMPACT_BENCH_DB=/path/to/copy.sqlite swift test --filter CompactSampleLayoutBenchTests
final class CompactSampleLayoutBenchTests: XCTestCase {
    func testMeasureConversionOnACopy() async throws {
        guard let path = ProcessInfo.processInfo.environment["NOOP_COMPACT_BENCH_DB"], !path.isEmpty else {
            throw XCTSkip("set NOOP_COMPACT_BENCH_DB to a throwaway copy of a store to measure the conversion")
        }
        func bytes() -> Int {
            ["", "-wal"].reduce(0) { total, suffix in
                total + ((try? FileManager.default.attributesOfItem(atPath: path + suffix)[.size] as? Int) ?? 0)
            }
        }
        let before = bytes()
        let counts: [String: Int] = try await DatabaseQueue(path: path).read { db in
            var out: [String: Int] = [:]
            for table in CompactSampleLayout.tables { out[table] = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)") }
            return out
        }
        let start = Date()
        let store = try await WhoopStore(path: path)
        let openSeconds = Date().timeIntervalSince(start)
        let afterMigration = bytes()
        try await store.registryWriter.writeWithoutTransaction { db in
            try db.execute(sql: "PRAGMA wal_checkpoint(TRUNCATE)")
        }
        let vacuumStart = Date()
        try await store.registryWriter.vacuum()
        let vacuumSeconds = Date().timeIntervalSince(vacuumStart)
        try await store.registryWriter.writeWithoutTransaction { db in
            try db.execute(sql: "PRAGMA wal_checkpoint(TRUNCATE)")
        }
        let afterVacuum = bytes()
        try await store.registryWriter.read { db in
            for (table, count) in counts {
                XCTAssertEqual(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)"), count, table)
                XCTAssertTrue(try CompactSampleLayout.isWithoutRowid(db, table: table), table)
            }
        }
        print("compact-bench rows=\(counts) open+migrate=\(String(format: "%.2f", openSeconds))s "
              + "bytes before=\(before) afterMigration=\(afterMigration) "
              + "vacuum=\(String(format: "%.2f", vacuumSeconds))s afterVacuum=\(afterVacuum)")
    }
}
