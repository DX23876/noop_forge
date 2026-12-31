import XCTest
import GRDB
import WhoopProtocol
@testable import WhoopStore

/// A store that no longer opens: what is said about it, and what a rescue carries over. The files are damaged for
/// real; nothing here pretends to be SQLite.
final class StoreRescueTests: XCTestCase {
    private var dir: URL!
    private var path: String { dir.appendingPathComponent("whoop.sqlite").path }
    private let start = 1_760_000_000

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("store-rescue-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        StoreOpenStatus.forget(path: path)
        try? FileManager.default.removeItem(at: dir)
    }

    /// A store with `seconds` of pulse, a weigh-in and a workout with one set, closed and with an empty WAL.
    private func makeStore(seconds: Int) async throws {
        do {
            let store = try await WhoopStore(path: path)
            let hr = (0..<seconds).map { HRSample(ts: start + $0, bpm: 60 + $0 % 40) }
            _ = try await store.insert(Streams(hr: hr), deviceId: "strap-1")
            try await store.checkpointWAL()
        }
        let queue = try DatabaseQueue(path: path)
        try await queue.write { db in
            try db.execute(sql: "INSERT INTO journal (deviceId, day, question, answeredYes) VALUES ('d', '2026-10-01', 'Coffee', 1)")
            try db.execute(sql: """
                INSERT INTO trainingWorkoutNative (id, title, startedAtTs, endedAtTs, plannedDay, routineIdsJSON, source)
                VALUES ('w', 'Legs', 1, 2, '2026-10-01', '[]', 'forge')
                """)
            try db.execute(sql: """
                INSERT INTO trainingWorkoutExercise (id, workoutId, idx, exerciseId, restSeconds, excludeFromProgression)
                VALUES ('e', 'w', 0, 'squat', 90, 0)
                """)
        }
        try await queue.writeWithoutTransaction { db in _ = try db.execute(sql: "PRAGMA wal_checkpoint(TRUNCATE)") }
        try queue.close()
        StoreOpenStatus.forget(path: path)   // the next open is the next launch
    }

    private func edit(_ sql: String...) throws {
        let queue = try DatabaseQueue(path: path)
        try queue.inDatabase { db in for one in sql { try db.execute(sql: one) } }
        try queue.close()
    }

    /// The problem the next launch would meet.
    @discardableResult
    private func openFails(file: StaticString = #filePath, line: UInt = #line) async -> StoreOpenProblem? {
        do {
            _ = try await WhoopStore(path: path)
            XCTFail("the store opened", file: file, line: line)
        } catch {}
        return StoreOpenStatus.state(path: path).problem
    }

    private func count(_ table: String, at path: String) throws -> Int {
        let queue = try DatabaseQueue(path: path)
        defer { try? queue.close() }
        return try queue.inDatabase { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)") ?? 0 }
    }

    private var names: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).sorted() }

    /// Overwrites the pages that hold the middle of the pulse with a byte no page may start with.
    private func damagePulse() throws -> Int {
        let queue = try DatabaseQueue(path: path)
        let page = try queue.inDatabase { db -> (size: Int, root: Int) in
            (try Int.fetchOne(db, sql: "PRAGMA page_size") ?? 4096,
             try Int.fetchOne(db, sql: "SELECT rootpage FROM sqlite_master WHERE name = 'hrSample'") ?? 0)
        }
        try queue.close()
        let file = try FileHandle(forUpdating: URL(fileURLWithPath: path))
        defer { try? file.close() }
        // The first child of the root's interior page: a leaf full of pulse, or an interior page above some.
        try file.seek(toOffset: UInt64((page.root - 1) * page.size))
        let root = [UInt8](try file.read(upToCount: page.size) ?? Data())
        guard root[0] == 2 || root[0] == 5 else { return 0 }
        let cells = Int(root[3]) << 8 | Int(root[4])
        let pointer = 12 + (cells / 2) * 2
        let cell = Int(root[pointer]) << 8 | Int(root[pointer + 1])
        let child = root[cell..<(cell + 4)].reduce(0) { $0 << 8 | Int($1) }
        try file.seek(toOffset: UInt64((child - 1) * page.size))
        try file.write(contentsOf: Data(repeating: 0xFF, count: page.size))
        return child
    }

    // MARK: - What the error shows

    func testOnlyWhatTheErrorShowsIsClaimed() {
        func kind(_ code: ResultCode, migrating: Bool = false, unknown: Bool = false, free: Int64? = nil) -> StoreOpenProblem.Kind {
            StoreOpenProblem.classify(DatabaseError(resultCode: code), migrating: migrating, unknownSteps: unknown, freeBytes: free).kind
        }
        for code in [ResultCode.SQLITE_BUSY, .SQLITE_CANTOPEN, .SQLITE_AUTH, .SQLITE_IOERR, .SQLITE_READONLY, .SQLITE_NOMEM] {
            XCTAssertEqual(kind(code), .unreadable)
            XCTAssertEqual(kind(code, migrating: true, unknown: true), .unreadable, "a locked file is never called broken")
        }
        XCTAssertEqual(kind(.SQLITE_IOERR, free: 1_000), .diskFull)
        XCTAssertEqual(kind(.SQLITE_FULL), .diskFull)
        XCTAssertEqual(kind(.SQLITE_CORRUPT, migrating: true, unknown: true), .damaged)
        XCTAssertEqual(kind(.SQLITE_NOTADB), .damaged)
        XCTAssertEqual(kind(.SQLITE_ERROR, migrating: true), .migrationFailed)
        XCTAssertEqual(kind(.SQLITE_ERROR, migrating: true, unknown: true), .newer)
        XCTAssertEqual(kind(.SQLITE_ERROR), .unreadable, "nothing known, nothing claimed")
        XCTAssertEqual(StoreOpenProblem.classify(CocoaError(.fileWriteOutOfSpace), migrating: false).kind, .diskFull)
        XCTAssertEqual(StoreOpenProblem.classify(CocoaError(.fileReadNoPermission), migrating: false).kind, .unreadable)
        for kind in StoreOpenProblem.Kind.allCases {
            let problem = StoreOpenProblem(kind: kind)
            XCTAssertEqual(problem.canRebuild, ![.unreadable, .diskFull].contains(kind))
        }
    }

    func testAPassingProblemShowsOnlyAfterAWhileAndNeverForAnOpenStore() {
        let error = DatabaseError(resultCode: .SQLITE_BUSY)
        for _ in 0..<3 { StoreOpenStatus.failed(StoreOpenProblem(kind: .unreadable), error: error, path: path) }
        XCTAssertNil(StoreOpenStatus.problemToShow(path: path, seenFor: 5))
        XCTAssertNotNil(StoreOpenStatus.problemToShow(path: path, seenFor: StoreOpenStatus.patience))
        XCTAssertNil(StoreOpenStatus.settledError(path: path), "a locked file is tried again every time")
        StoreOpenStatus.succeeded(path: path)
        StoreOpenStatus.failed(StoreOpenProblem(kind: .damaged), error: error, path: path)
        XCTAssertNil(StoreOpenStatus.problemToShow(path: path, seenFor: 999), "a second handle's trouble closes no store")
    }

    // MARK: - Rescue

    func testAFailedUpdateKeepsEveryRow() async throws {
        try await makeStore(seconds: 5_000)
        // A step recorded as not done although its tables are there fails on every launch.
        try edit("CREATE TABLE leftover (x INTEGER)", "INSERT INTO leftover VALUES (1), (2)",
                 "DELETE FROM grdb_migrations WHERE identifier = 'v145-day-plan'")
        let problem = await openFails()
        XCTAssertEqual(problem?.kind, .migrationFailed)
        XCTAssertEqual(problem?.step, "v145-day-plan")

        let report = try await WhoopStore.rescue(path: path)
        XCTAssertEqual(report.carried["hrSample"], 5_000)
        XCTAssertEqual(report.carried["journal"], 1)
        XCTAssertEqual(report.carried["trainingWorkoutExercise"], 1)
        XCTAssertEqual(report.unknown, ["leftover": 2])
        XCTAssertEqual(report.left.filter { $0.value != 0 }, [:])
        XCTAssertFalse(report.complete, "what this version has no place for is said")

        let kept = dir.appendingPathComponent(report.keptFile).path
        XCTAssertEqual(try count("hrSample", at: kept), 5_000, "the old file is still there, whole")
        XCTAssertEqual(StoreRescue.unreadReport(path: path), report)

        let store = try await WhoopStore(path: path)
        let pulse = try await store.hrSamples(deviceId: "strap-1", from: start, to: start + 10_000, limit: 10_000)
        XCTAssertEqual(pulse.count, 5_000)
        // The triggers are back and the counter goes on where it was.
        _ = try await store.insert(Streams(hr: [HRSample(ts: start + 9_000, bpm: 70)]), deviceId: "strap-1")
        let inserted = try await store.dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT inserted FROM rawStreamCounter WHERE tableName = 'hrSample'")
        }
        XCTAssertEqual(inserted, 5_001)
        StoreRescue.acknowledge(path: path)
        XCTAssertNil(StoreRescue.unreadReport(path: path))
        XCTAssertFalse(names.contains { $0.contains("rescue") }, "no work file stays: \(names)")
    }

    /// A file from an older version is filled at its own stage first, so the steps it still lacked run over its rows.
    func testAnOlderFileGoesThroughItsMissingSteps() async throws {
        try await makeStore(seconds: 100)
        try edit("DROP TABLE dayPlanTick", "DROP TABLE dayPlan", "DROP TABLE quickSet",
                 "ALTER TABLE sleepSession DROP COLUMN stageCorrection",
                 "DELETE FROM grdb_migrations WHERE identifier IN ('v145-day-plan', 'v146-quick-sets', 'v147-sleep-stage-correction')")
        StoreOpenStatus.failed(StoreOpenProblem(kind: .migrationFailed), error: DatabaseError(resultCode: .SQLITE_ERROR), path: path)
        let report = try await WhoopStore.rescue(path: path)
        XCTAssertTrue(report.complete, report.logLine)
        XCTAssertEqual(report.carried["hrSample"], 100)
        let store = try await WhoopStore(path: path)
        let tables = try await store.tableNames()
        XCTAssertTrue(tables.isSuperset(of: ["dayPlan", "quickSet"]))
    }

    func testADamagedFileGivesBackWhatCanBeRead() async throws {
        try await makeStore(seconds: 20_000)
        XCTAssertGreaterThan(try damagePulse(), 0, "precondition: a page in the middle is gone")
        // Healthy enough to open, so the open is made to meet the damage as an update would.
        StoreOpenStatus.failed(StoreOpenProblem(kind: .damaged, code: 11),
                               error: DatabaseError(resultCode: .SQLITE_CORRUPT), path: path)

        let report = try await WhoopStore.rescue(path: path)
        let pulse = try XCTUnwrap(report.carried["hrSample"])
        XCTAssertGreaterThan(pulse, 15_000, "one page costs its rows, not the table")
        XCTAssertLessThan(pulse, 20_000)
        XCTAssertEqual(report.unreadable, ["hrSample"])
        XCTAssertEqual(report.carried["journal"], 1)
        XCTAssertEqual(report.lines.first { $0.group == .readings }?.incomplete, true)
        let ends = try await WhoopStore(path: path)
        let first = try await ends.hrSamples(deviceId: "strap-1", from: start, to: start, limit: 1)
        let last = try await ends.hrSamples(deviceId: "strap-1", from: start + 19_999, to: start + 19_999, limit: 1)
        XCTAssertEqual(first.count + last.count, 2, "both sides of the damage are there")
    }

    func testAFileCutShortGivesBackItsFirstPart() async throws {
        try await makeStore(seconds: 20_000)
        let size = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: path)[.size] as? Int)
        let file = try FileHandle(forUpdating: URL(fileURLWithPath: path))
        try file.truncate(atOffset: UInt64(size - 40 * 4_096))
        try file.close()
        let problem = await openFails()
        XCTAssertEqual(problem?.kind, .damaged)
        let report = try await WhoopStore.rescue(path: path)
        XCTAssertGreaterThan(report.carriedTotal, 0)
        _ = try await WhoopStore(path: path)
    }

    func testAFileThatIsNoDatabaseIsReplacedOnlyOnASecondWord() async throws {
        let junk = Data(repeating: 0x5A, count: 20_000)
        try junk.write(to: URL(fileURLWithPath: path))
        let problem = await openFails()
        XCTAssertEqual(problem?.kind, .damaged)
        do {
            _ = try await WhoopStore.rescue(path: path)
            XCTFail("an empty store must not replace anything unasked")
        } catch { XCTAssertEqual(error as? StoreRescueError, .nothingReadable) }
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), junk)
        XCTAssertEqual(names.filter { !$0.hasSuffix("-wal") && !$0.hasSuffix("-shm") }, ["whoop.sqlite"])

        let report = try await WhoopStore.rescue(path: path, allowEmpty: true)
        XCTAssertTrue(report.startedEmpty)
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent(report.keptFile)), junk)
        _ = try await WhoopStore(path: path)
    }

    func testANewerFileIsNamedAndItsNewStepsAreNotTakenOver() async throws {
        try await makeStore(seconds: 100)
        try edit("DELETE FROM grdb_migrations WHERE identifier = 'v145-day-plan'",
                 "INSERT INTO grdb_migrations (identifier) VALUES ('v999-from-tomorrow')",
                 "CREATE TABLE tomorrow (x INTEGER)", "INSERT INTO tomorrow VALUES (1)")
        let problem = await openFails()
        XCTAssertEqual(problem?.kind, .newer)
        let report = try await WhoopStore.rescue(path: path)
        XCTAssertEqual(report.carried["hrSample"], 100)
        XCTAssertEqual(report.unknown, ["tomorrow": 1])
        // Marked as done, the next version would skip a step whose table is not there.
        let marks = try count("grdb_migrations WHERE identifier = 'v999-from-tomorrow'", at: path)
        XCTAssertEqual(marks, 0)
    }

    func testARescueKilledBeforeItFinishedLeavesTheOriginal() async throws {
        try await makeStore(seconds: 100)
        try edit("DELETE FROM grdb_migrations WHERE identifier = 'v145-day-plan'")
        await openFails()
        let before = try Data(contentsOf: URL(fileURLWithPath: path))
        // What a process killed in the middle of the copy leaves behind.
        try Data(repeating: 1, count: 5_000).write(to: URL(fileURLWithPath: StoreRescue.workPath(path)))
        try Data(repeating: 2, count: 5_000).write(to: URL(fileURLWithPath: StoreRescue.copyPath(path)))

        StoreOpenStatus.forget(path: path)
        let problem = await openFails()
        XCTAssertEqual(problem?.kind, .migrationFailed, "the next launch meets the same file and says so")
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)).count, before.count)
        XCTAssertNil(StoreRescue.unreadReport(path: path))
        let report = try await WhoopStore.rescue(path: path)
        XCTAssertEqual(report.carried["hrSample"], 100)
    }

    func testARescueKilledBeforeTheSwapIsFinishedByTheNextOpen() async throws {
        try await makeStore(seconds: 100)
        try edit("DELETE FROM grdb_migrations WHERE identifier = 'v145-day-plan'")
        await openFails()
        let report = try StoreRescue.run(path: path, allowEmpty: false, stopBeforeSwap: true)
        XCTAssertNil(StoreRescue.unreadReport(path: path), "nothing is announced before it is in place")
        // Killed again between the second name and the new file.
        try FileManager.default.linkItem(atPath: path, toPath: dir.appendingPathComponent(report.keptFile).path)

        StoreOpenStatus.forget(path: path)
        let store = try await WhoopStore(path: path)
        let pulse = try await store.hrSamples(deviceId: "strap-1", from: start, to: start + 1_000, limit: 1_000)
        XCTAssertEqual(pulse.count, 100)
        XCTAssertEqual(StoreRescue.unreadReport(path: path), report)
        XCTAssertEqual(try count("hrSample", at: dir.appendingPathComponent(report.keptFile).path), 100)
    }

    // MARK: - The kept files

    private func put(_ name: String, bytes: Int = 10) throws {
        try Data(repeating: 7, count: bytes).write(to: dir.appendingPathComponent(name))
    }

    func testOnlyFilesARebuildKeptAreListed() throws {
        let store = (path as NSString).lastPathComponent
        try put(store)
        try put(store + "-wal")
        let kept = store + ".kept-1790000000"
        try put(kept, bytes: 1_000)
        try put(kept + "-wal", bytes: 200)
        try put(kept + "-shm", bytes: 30)
        try put(store + ".kept-1790000000-2")
        try put(store + ".kept-1790000100")
        let others = [".kept-", ".kept-abc", ".kept-12x", ".kept-1-2-3", ".kept--5", ".kept-5-", ".rescued-x", ".rescue-new", ".bak"]
        for other in others { try put(store + other) }
        try put("other.sqlite.kept-1790000000")
        try put("x" + kept)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent(store + ".kept-77"), withIntermediateDirectories: true)

        let list = StoreRescue.keptFiles(path: path)
        XCTAssertEqual(list.map(\.name), [store + ".kept-1790000100", kept + "-2", kept])
        XCTAssertEqual(list.last, KeptStoreFile(name: kept, keptAt: Date(timeIntervalSince1970: 1_790_000_000), bytes: 1_230))

        let before = names
        let wrong = others.map { store + $0 } + [store, store + "-wal", kept + "-wal", store + ".kept-77", store + ".kept-1",
                                                 "other.sqlite.kept-1790000000", "../" + kept, "", dir.appendingPathComponent(kept).path]
        for name in wrong {
            XCTAssertThrowsError(try StoreRescue.deleteKept(named: name, path: path), name) {
                XCTAssertEqual($0 as? StoreRescueError, .notNow)
            }
        }
        XCTAssertEqual(names, before)

        try StoreRescue.deleteKept(named: kept, path: path)
        XCTAssertEqual(Set(before).subtracting(names), [kept, kept + "-wal", kept + "-shm"])
    }

    func testAKeptFileStaysWhileARescueIsUnfinishedAndWithoutAStore() async throws {
        try await makeStore(seconds: 100)
        let earlier = (path as NSString).lastPathComponent + ".kept-1790000000"
        try put(earlier)
        try edit("DELETE FROM grdb_migrations WHERE identifier = 'v145-day-plan'")
        await openFails()
        let report = try StoreRescue.run(path: path, allowEmpty: false, stopBeforeSwap: true)
        XCTAssertThrowsError(try StoreRescue.deleteKept(named: earlier, path: path), "a new store waits for its place")

        StoreOpenStatus.forget(path: path)
        _ = try await WhoopStore(path: path)
        XCTAssertEqual(Set(StoreRescue.keptFiles(path: path).map(\.name)), [earlier, report.keptFile])
        #if canImport(Darwin)
        let values = try dir.appendingPathComponent(report.keptFile).resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
        let live = try URL(fileURLWithPath: path).resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertNotEqual(live.isExcludedFromBackup, true, "the store itself stays in the device's backup")
        #endif
        try StoreRescue.deleteKept(named: report.keptFile, path: path)
        XCTAssertEqual(try count("hrSample", at: path), 100)

        try FileManager.default.removeItem(atPath: path)
        XCTAssertThrowsError(try StoreRescue.deleteKept(named: earlier, path: path), "it may be all there is")
        XCTAssertTrue(names.contains(earlier))
    }

    func testNoRescueWithoutRoomOrWithoutALastingProblem() async throws {
        try await makeStore(seconds: 100)
        XCTAssertThrowsError(try StoreRescue.run(path: path, allowEmpty: false)) {
            XCTAssertEqual($0 as? StoreRescueError, .notNow)
        }
        StoreOpenStatus.failed(StoreOpenProblem(kind: .unreadable), error: DatabaseError(resultCode: .SQLITE_BUSY), path: path)
        XCTAssertThrowsError(try StoreRescue.run(path: path, allowEmpty: false)) {
            XCTAssertEqual($0 as? StoreRescueError, .notNow, "a locked file is never touched")
        }
        StoreOpenStatus.failed(StoreOpenProblem(kind: .damaged), error: DatabaseError(resultCode: .SQLITE_CORRUPT), path: path)
        XCTAssertThrowsError(try StoreRescue.run(path: path, allowEmpty: false, freeBytes: 1_000)) {
            XCTAssertEqual($0 as? StoreRescueError, .notEnoughSpace(needed: StoreRescue.bytesNeeded(path: path), free: 1_000))
        }
        XCTAssertEqual(names.filter { $0.contains("rescue") || $0.contains("kept") }, [])
    }

    func testALineCountsEntriesAndNotTheirParts() {
        let report = StoreRescueReport(carried: ["workout": 3, "trainingWorkoutSet": 40, "hrSample": 9], left: ["trainingWorkoutSet": 2])
        let workouts = report.lines.first { $0.group == .workouts }
        let readings = report.lines.first { $0.group == .readings }
        XCTAssertEqual(readings?.carried, 9)
        XCTAssertEqual(workouts?.carried, 3)
        XCTAssertEqual(workouts?.left, 0)
    }

    func testEveryTableOfTheStoreHasAGroupOrIsBookkeeping() async throws {
        let store = try await WhoopStore.inMemory()
        let tables = try await store.tableNames()
        let grouped = tables.filter { StoreRescueReport.group(of: $0) != nil && StoreRescueReport.group(of: $0) != .other }
        XCTAssertGreaterThan(grouped.count, tables.count / 2)
        XCTAssertEqual(StoreRescueReport.group(of: "hrSample"), .readings)
        XCTAssertNil(StoreRescueReport.group(of: "cursors"))
    }
}
