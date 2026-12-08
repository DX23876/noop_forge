import XCTest
import ZIPFoundation
import GRDB
import StrandCore
import WhoopProtocol
import WhoopStore

/// A `.noopbak` written by the core restores through the core, on every platform the core runs on: the archive
/// verifies after writing, the restore keeps the previous store beside the new one, and a settings entry reaches
/// the caller only after the swap.
final class BackupArchiveTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("backup-archive-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func store(at name: String, day: String) async throws -> URL {
        let url = dir.appendingPathComponent(name)
        let store = try await WhoopStore(path: url.path)
        _ = try await store.upsertDailyMetrics([
            DailyMetric(day: day, totalSleepMin: 420, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                        disturbances: nil, restingHr: 50, avgHrv: 70, recovery: 80, strain: nil,
                        exerciseCount: nil)
        ], deviceId: "my-whoop")
        try await store.checkpointWAL()
        return url
    }

    func testAWrittenBackupVerifiesAndRestoresOverAnotherStore() async throws {
        let source = try await store(at: "source.sqlite", day: "2026-10-01")
        let live = try await store(at: "live.sqlite", day: "2026-09-01")
        let backup = dir.appendingPathComponent("NOOP.noopbak")
        try BackupArchive.writeVerified(dbURL: source, to: backup, settingsJSON: Data("{}".utf8),
                                        manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                                platform: "test"),
                                        scratchRoot: dir)
        XCTAssertEqual(BackupArchive.verifyWritten(at: backup), .intact)

        var appliedSettings: Data?
        var replacedBeforeSwap: Bool?
        let outcome = BackupArchive.restore(from: backup, toDatabaseAt: live.path, scratchRoot: dir,
                                            willReplaceDatabase: {
                                                // Called while the live file is still the old store.
                                                replacedBeforeSwap = FileManager.default.fileExists(atPath: live.path)
                                            },
                                            applySettings: { appliedSettings = $0 })
        XCTAssertEqual(replacedBeforeSwap, true, "an open store hears of the swap before its file goes")
        guard case .imported(let sidecar) = outcome else { return XCTFail("restore failed: \(outcome)") }
        XCTAssertTrue(FileManager.default.fileExists(atPath: sidecar.path), "the previous store is kept beside")
        XCTAssertEqual(appliedSettings, Data("{}".utf8))

        let restored = try await WhoopStore(path: live.path)
        let days = try await restored.dailyMetrics(deviceId: "my-whoop", from: "2026-01-01", to: "2026-12-31")
        XCTAssertEqual(days.map(\.day), ["2026-10-01"], "the backup's rows replaced the live store's")
    }

    /// #2885: a backup written while the app keeps writing holds a database that opens.
    ///
    /// The exporter used to stream the LIVE file into the archive with the pool open, so a WAL checkpoint
    /// could rewrite pages under the reader and the archive ended up around a torn database — complete ZIP,
    /// passing container check, failing `quick_check` at restore. Nothing looked inside the archive, which is
    /// why two daily backups were lost before anyone noticed. The write now archives a consistent snapshot,
    /// and this pins the promise that failed: a backup that finishes restores.
    func testABackupWrittenWhileTheStoreIsBusyRestores() async throws {
        let source = try await store(at: "busy.sqlite", day: "2026-09-01")
        let store = try await WhoopStore(path: source.path)
        // Writes land all through the archive write, exactly as a strap sync does during a daily backup.
        let writing = Task {
            for second in 0..<400 {
                _ = try? await store.insert(Streams(hr: [HRSample(ts: 1_760_000_000 + second, bpm: 60)]),
                                            deviceId: "my-whoop")
            }
        }
        let backup = dir.appendingPathComponent("busy.noopbak")
        try BackupArchive.writeVerified(dbURL: source, to: backup, settingsJSON: nil,
                                        manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                                 platform: "test"),
                                        scratchRoot: dir)
        await writing.value

        XCTAssertEqual(BackupArchive.verifyWritten(at: backup), .intact)
        // The point: the database INSIDE the archive, which is what nobody checked before.
        let live = dir.appendingPathComponent("restored.sqlite")
        let outcome = BackupArchive.restore(from: backup, toDatabaseAt: live.path, scratchRoot: dir,
                                            willReplaceDatabase: {}, applySettings: { _ in })
        guard case .imported = outcome else { return XCTFail("restore failed: \(outcome)") }
        XCTAssertNil(DatabaseIntegrity.quickCheckFailure(atPath: live.path),
                     "the archived database is whole, not a mix of pages from before and after a checkpoint")
        let restored = try await WhoopStore(path: live.path)
        let days = try await restored.dailyMetrics(deviceId: "my-whoop", from: "2026-01-01", to: "2026-12-31")
        XCTAssertEqual(days.map(\.day), ["2026-09-01"], "the snapshot holds what was committed before the write began")
    }

    /// No snapshot is left behind in the scratch directory once the archive is written: a copy of the whole
    /// store sitting around would cost as much room again, on a device that just needed it.
    func testTheSnapshotIsRemovedAfterTheWrite() async throws {
        let source = try await store(at: "tidy.sqlite", day: "2026-10-02")
        let backup = dir.appendingPathComponent("tidy.noopbak")
        try BackupArchive.writeVerified(dbURL: source, to: backup, settingsJSON: nil,
                                        manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                                 platform: "test"),
                                        scratchRoot: dir)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("backup-snapshot-") }
        XCTAssertEqual(leftovers, [], "the snapshot is cleaned up: \(leftovers)")
    }

    /// The rollback copy kept beside a restore holds the live store as it stood, including rows committed into
    /// the WAL but not yet checkpointed into the main file while the store is open.
    func testTheRollbackCopyIncludesRowsStillInTheWAL() async throws {
        let source = try await store(at: "source.sqlite", day: "2026-10-01")
        let liveURL = dir.appendingPathComponent("live.sqlite")
        let live = try await WhoopStore(path: liveURL.path)
        _ = try await live.upsertDailyMetrics([
            DailyMetric(day: "2026-09-02", totalSleepMin: 400, efficiency: nil, deepMin: nil, remMin: nil,
                        lightMin: nil, disturbances: nil, restingHr: 52, avgHrv: 65, recovery: 70, strain: nil,
                        exerciseCount: nil)
        ], deviceId: "my-whoop")
        XCTAssertTrue(FileManager.default.fileExists(atPath: liveURL.path + "-wal"), "precondition: a WAL is open")
        let backup = dir.appendingPathComponent("NOOP.noopbak")
        try BackupArchive.writeVerified(dbURL: source, to: backup, settingsJSON: Data("{}".utf8),
                                        manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                                platform: "test"),
                                        scratchRoot: dir)
        let outcome = BackupArchive.restore(from: backup, toDatabaseAt: liveURL.path, scratchRoot: dir,
                                            applySettings: { _ in })
        guard case .imported(let sidecar) = outcome else { return XCTFail("restore failed: \(outcome)") }
        _ = live
        let kept = try await WhoopStore(path: sidecar.path)
        let days = try await kept.dailyMetrics(deviceId: "my-whoop", from: "2026-01-01", to: "2026-12-31")
        XCTAssertEqual(days.map(\.day), ["2026-09-02"], "the rollback copy holds the row that was only in the WAL")
    }

    func testAFileThatIsNotABackupLeavesTheStoreAlone() async throws {
        let live = try await store(at: "live.sqlite", day: "2026-09-01")
        let junk = dir.appendingPathComponent("junk.noopbak")
        try Data("not a backup".utf8).write(to: junk)
        let outcome = BackupArchive.restore(from: junk, toDatabaseAt: live.path, scratchRoot: dir,
                                            willReplaceDatabase: { XCTFail("a refused file never swaps the store") },
                                            applySettings: { _ in XCTFail("no settings from a failed restore") })
        guard case .failure(.notSQLite) = outcome else { return XCTFail("expected notSQLite, got \(outcome)") }
    }

    /// A Room store zipped as an Android `.noopbak`: Room's bookkeeping and one heart-rate second.
    private func roomBackup() throws -> URL {
        let room = dir.appendingPathComponent("room.sqlite")
        let queue = try DatabaseQueue(path: room.path)
        try queue.write { db in
            try db.execute(sql: """
                CREATE TABLE room_master_table (id INTEGER PRIMARY KEY, identity_hash TEXT);
                CREATE TABLE hrSample (deviceId TEXT NOT NULL, ts INTEGER NOT NULL, bpm INTEGER NOT NULL,
                    synced INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (deviceId, ts));
                CREATE TABLE dismissedWorkout (deviceId TEXT NOT NULL, startTs INTEGER NOT NULL,
                    endTs INTEGER NOT NULL, PRIMARY KEY (deviceId, startTs));
                INSERT INTO hrSample VALUES ('aa:bb', 1760054400, 61, 0);
                INSERT INTO dismissedWorkout VALUES ('aa:bb-noop', 10, 20);
                """)
        }
        try queue.close()
        let backup = dir.appendingPathComponent("android.noopbak")
        try BackupArchive.writeZip(dbURL: room, to: backup, settingsJSON: nil,
                                   manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                           platform: "android"),
                                   scratchRoot: dir)
        return backup
    }

    func testARoomBackupIsRefusedWithoutAConverterAndRestoresThroughOne() async throws {
        let live = try await store(at: "live.sqlite", day: "2026-09-01")
        let backup = try roomBackup()
        let refused = BackupArchive.restore(from: backup, toDatabaseAt: live.path, scratchRoot: dir,
                                            applySettings: { _ in })
        guard case .failure(.foreignBackup) = refused else { return XCTFail("expected foreignBackup, got \(refused)") }

        var report: RoomStoreAdoption.Report?
        let outcome = BackupArchive.restore(from: backup, toDatabaseAt: live.path, scratchRoot: dir,
                                            adoptRoomStore: { room, destination in
                                                report = try RoomStoreAdoption.convert(roomPath: room.path,
                                                                                       toStoreAt: destination.path)
                                            },
                                            applySettings: { _ in })
        guard case .imported = outcome else { return XCTFail("restore failed: \(outcome)") }
        XCTAssertEqual(report?.copiedRows["hrSample"], 1)
        XCTAssertEqual(report?.dismissedWorkoutTokens, ["10:20"])

        let restored = try await WhoopStore(path: live.path)
        let samples = try await restored.hrSamples(deviceId: "aa:bb", from: 0, to: Int.max, limit: 10)
        XCTAssertEqual(samples.map(\.bpm), [61], "the Room backup's history is the store now")
        let recipe = try await restored.cursor("noopai:analysisRecipeVersion")
        XCTAssertEqual(recipe, 0)
    }

    private func fileBytes(_ url: URL) throws -> Int64 {
        (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
    }

    private func databaseEntryBytes(in backup: URL) throws -> Int64 {
        let archive = try Archive(url: backup, accessMode: .read)
        let entry = try XCTUnwrap(archive.first { $0.path == BackupArchive.entryName })
        return Int64(entry.uncompressedSize)
    }

    /// The database inside a backup is the compacted store: a store whose rows were mostly deleted keeps
    /// their pages as free pages, and those no longer travel. The archive still verifies against its
    /// fingerprint, restores, opens at this build's newest migration and holds every row the store held.
    func testABackupCarriesTheCompactedStoreAndRestoresEveryRow() async throws {
        let source = try await store(at: "source.sqlite", day: "2026-10-01")
        let live = try await WhoopStore(path: source.path)
        let payload = Data(repeating: 0x5A, count: 4_096)
        try await live.registryWriter.write { db in
            try db.execute(sql: "CREATE TABLE padding (id INTEGER PRIMARY KEY, blob BLOB)")
            for _ in 0..<2_000 { try db.execute(sql: "INSERT INTO padding (blob) VALUES (?)", arguments: [payload]) }
        }
        try await live.registryWriter.write { db in try db.execute(sql: "DELETE FROM padding WHERE id % 4 != 0") }
        _ = try await live.insert(Streams(hr: (0..<600).map { HRSample(ts: 1_760_000_000 + $0, bpm: 55 + $0 % 40) }),
                                  deviceId: "my-whoop")
        try await live.checkpointWAL()
        let liveBytes = try fileBytes(source)
        let liveMigrations = try await live.registryWriter.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY 1")
        }
        XCTAssertTrue(liveMigrations.contains("v103-compact-stepSample"), "precondition: the store is at v103")

        let backup = dir.appendingPathComponent("compact.noopbak")
        try BackupArchive.writeVerified(dbURL: source, to: backup, settingsJSON: nil,
                                        manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                                 platform: "test"),
                                        scratchRoot: dir)

        let stored = try databaseEntryBytes(in: backup)
        XCTAssertLessThan(stored, liveBytes / 2,
                          "the backup holds the compacted store (\(stored) bytes), not the live file (\(liveBytes))")
        XCTAssertEqual(BackupArchive.verifyContents(at: backup), .verified,
                       "the fingerprint is the one of the bytes the archive holds")

        let target = dir.appendingPathComponent("restored.sqlite")
        let outcome = BackupArchive.restore(from: backup, toDatabaseAt: target.path, scratchRoot: dir,
                                            applySettings: { _ in })
        guard case .imported = outcome else { return XCTFail("restore failed: \(outcome)") }
        let restored = try await WhoopStore(path: target.path)
        XCTAssertNil(DatabaseIntegrity.quickCheckFailure(atPath: target.path))
        let (padding, migrations) = try await restored.registryWriter.read { db in
            (try Int.fetchAll(db, sql: "SELECT id FROM padding ORDER BY id"),
             try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY 1"))
        }
        XCTAssertEqual(padding, Array(stride(from: 4, through: 2_000, by: 4)), "the same rows, ids unchanged")
        XCTAssertEqual(migrations, liveMigrations, "the restored store is at the migration it was written at")
        let liveHR = try await live.hrSamples(deviceId: "my-whoop", from: 0, to: Int.max, limit: 1_000)
        let restoredHR = try await restored.hrSamples(deviceId: "my-whoop", from: 0, to: Int.max, limit: 1_000)
        XCTAssertEqual(restoredHR.count, 600)
        XCTAssertEqual(restoredHR.map(\.ts), liveHR.map(\.ts))
        XCTAssertEqual(restoredHR.map(\.bpm), liveHR.map(\.bpm))
        let days = try await restored.dailyMetrics(deviceId: "my-whoop", from: "2026-01-01", to: "2026-12-31")
        XCTAssertEqual(days.map(\.day), ["2026-10-01"])
    }

    /// Whether a restore asks before it extracts depends on the database INSIDE the backup (the decompressed
    /// entry, `maxSQLiteBytes`), and since that copy is compacted it can be well under the live file. The export
    /// that warns "restoring it will ask you to confirm" reads the same figure from the archive it wrote, so
    /// the warning and the restore cannot disagree.
    func testTheRestoreCeilingIsReadFromTheDatabaseTheBackupHolds() async throws {
        let source = try await store(at: "ceiling.sqlite", day: "2026-10-05")
        let live = try await WhoopStore(path: source.path)
        let payload = Data(repeating: 0x5A, count: 4_096)
        try await live.registryWriter.write { db in
            try db.execute(sql: "CREATE TABLE padding (id INTEGER PRIMARY KEY, blob BLOB)")
            for _ in 0..<1_000 { try db.execute(sql: "INSERT INTO padding (blob) VALUES (?)", arguments: [payload]) }
            try db.execute(sql: "DELETE FROM padding")
        }
        try await live.checkpointWAL()
        let backup = dir.appendingPathComponent("ceiling.noopbak")
        try BackupArchive.writeVerified(dbURL: source, to: backup, settingsJSON: nil,
                                        manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                                 platform: "test"),
                                        scratchRoot: dir)

        let measured = try XCTUnwrap(BackupArchive.databaseBytes(inBackupAt: backup))
        XCTAssertEqual(measured, try databaseEntryBytes(in: backup), "the figure is the entry the restore counts")
        XCTAssertLessThan(measured, try fileBytes(source), "the compacted entry, not the live file")

        let junk = dir.appendingPathComponent("junk.noopbak")
        try Data("not a backup".utf8).write(to: junk)
        XCTAssertNil(BackupArchive.databaseBytes(inBackupAt: junk))
        XCTAssertNil(BackupArchive.databaseBytes(inBackupAt: dir.appendingPathComponent("missing.noopbak")))
    }

    /// A backup written before the copy was compacted holds the store page for page, free pages included.
    /// Such a file still verifies against its fingerprint and restores as it always did.
    func testABackupWrittenPageForPageStillVerifiesAndRestores() async throws {
        let source = try await store(at: "older.sqlite", day: "2026-10-03")
        // The copy the backup used to make: SQLite's online backup API, every page of the file.
        let pageForPage = dir.appendingPathComponent("page-for-page.sqlite")
        let from = try DatabaseQueue(path: source.path)
        let into = try DatabaseQueue(path: pageForPage.path)
        try from.backup(to: into)
        try await into.writeWithoutTransaction { db in _ = try db.checkpoint(.truncate) }
        try into.close()
        try from.close()
        let backup = dir.appendingPathComponent("older.noopbak")
        try BackupArchive.writeZip(dbURL: pageForPage, to: backup, settingsJSON: nil,
                                   manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1",
                                                                           platform: "apple"),
                                   scratchRoot: dir)
        XCTAssertEqual(BackupArchive.verifyContents(at: backup), .verified)

        let live = try await store(at: "live.sqlite", day: "2026-09-01")
        let outcome = BackupArchive.restore(from: backup, toDatabaseAt: live.path, scratchRoot: dir,
                                            applySettings: { _ in })
        guard case .imported = outcome else { return XCTFail("an older backup restores as before, got \(outcome)") }
        let restored = try await WhoopStore(path: live.path)
        let days = try await restored.dailyMetrics(deviceId: "my-whoop", from: "2026-01-01", to: "2026-12-31")
        XCTAssertEqual(days.map(\.day), ["2026-10-03"])
    }

    func testTheOriginOfABackupComesFromItsMigratorTable() {
        XCTAssertEqual(BackupArchive.backupOrigin(of: ["grdb_migrations", "device"]), .mac)
        XCTAssertEqual(BackupArchive.backupOrigin(of: ["room_master_table"]), .android)
        XCTAssertEqual(BackupArchive.backupOrigin(of: ["android_metadata", "sqlite_sequence"]), .android)
        XCTAssertEqual(BackupArchive.backupOrigin(of: []), .unknown)
    }
}
