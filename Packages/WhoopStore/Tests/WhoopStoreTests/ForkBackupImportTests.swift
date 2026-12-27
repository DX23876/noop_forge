import XCTest
import GRDB
@testable import WhoopStore

/// Adding a fork's backup to a store that is in use. The backup is built from `sibling_v12_2_1_store.sql` (the schema
/// of that app's store with a few made-up rows), the later columns and tables of its public migrations, and made-up
/// rows per test. No real person's data.
final class ForkBackupImportTests: XCTestCase {
    private typealias Report = ForkBackupReport
    private let base = 1_780_000_000
    private lazy var day0 = base / 86_400 * 86_400
    private lazy var options = WhoopStore.ForkBackupOptions(now: Date(timeIntervalSince1970: TimeInterval(base + 90 * 86_400)))

    private func backup(_ sql: String = "", wal: Bool = false) throws -> String {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "sibling_v12_2_1_store", withExtension: "sql"))
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("fork-\(UUID().uuidString).sqlite").path
        addTeardownBlock { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        let queue = try DatabaseQueue(path: path)
        try queue.inDatabase { db in
            try db.execute(sql: try String(contentsOf: url, encoding: .utf8))
            // Its v58 to v71, as far as they hold data.
            try db.execute(sql: """
                ALTER TABLE workout ADD COLUMN kcalTyped INTEGER;
                ALTER TABLE bodyMeasurement ADD COLUMN waterNote TEXT;
                ALTER TABLE sleepSession ADD COLUMN stagesHandSet INTEGER;
                ALTER TABLE foodLog ADD COLUMN makeup TEXT;
                CREATE TABLE foodDayMark (deviceId TEXT NOT NULL, day TEXT NOT NULL, complete INTEGER NOT NULL, PRIMARY KEY (deviceId, day));
                CREATE TABLE mealPlanDay (deviceId TEXT NOT NULL, day TEXT NOT NULL, plan TEXT NOT NULL, PRIMARY KEY (deviceId, day));
                """)
            try db.execute(sql: sql)
        }
        if wal { try queue.writeWithoutTransaction { db in _ = try String.fetchOne(db, sql: "PRAGMA journal_mode = WAL") } }
        try queue.close()
        return path
    }

    private func ownStore() async throws -> WhoopStore {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("own-\(UUID().uuidString).sqlite").path
        addTeardownBlock { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) } }
        return try await WhoopStore(path: path)
    }

    private func int(_ store: WhoopStore, _ sql: String) async throws -> Int? {
        try await store.asyncRead { db in try Int.fetchOne(db, sql: sql) }
    }

    /// Every row of every table except bookkeeping, as text.
    private func contents(_ store: WhoopStore) async throws -> [String: [String]] {
        try await store.asyncRead { db in
            var out: [String: [String]] = [:]
            for table in try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'") {
                out[table] = try Row.fetchAll(db, sql: "SELECT * FROM \"\(table)\"").map(\.description).sorted()
            }
            return out
        }
    }

    // MARK: nights the wearer corrected

    private struct Night: Equatable, CustomStringConvertible {
        var lane = "my-whoop-noop", key: Int, from: Int, to: Int, edited = false, stages: String? = nil
        var description: String { "\(lane) \(key): \(from)-\(to) \(edited ? "corrected" : "") \(stages ?? "-")" }
    }

    /// Hours after `base`, a time in the evening of the first day.
    private func at(_ hours: Double) -> Int { base + Int(hours * 3600) }

    private func insert(_ nights: [Night]) -> String {
        nights.map { night in
            "INSERT INTO sleepSession (deviceId, startTs, endTs, efficiency, stagesJSON, userEdited, startTsAdjusted) VALUES "
                + "('\(night.lane)', \(night.key), \(night.to), 0.9, \(night.stages.map { "'\($0)'" } ?? "NULL"), \(night.edited ? 1 : 0), \(night.from == night.key ? "NULL" : String(night.from)));"
        }.joined(separator: "\n")
    }

    private func nights(_ store: WhoopStore) async throws -> [Night] {
        try await store.asyncRead { db in
            try Row.fetchAll(db, sql: "SELECT * FROM sleepSession ORDER BY startTs, deviceId").map {
                Night(lane: $0["deviceId"], key: $0["startTs"], from: $0["startTsAdjusted"] ?? $0["startTs"], to: $0["endTs"], edited: ($0["userEdited"] as Int) == 1, stages: $0["stagesJSON"])
            }
        }
    }

    /// Runs preview, import and the same import again, and checks what each must never do.
    private func takeOver(there: [Night], here: [Night], extra: String = "") async throws -> (nights: [Night], report: Report) {
        let store = try await ownStore(), sql = insert(here) + extra
        try await store.syncWrite { db in
            try db.execute(sql: sql)
            try db.execute(sql: "INSERT INTO hrSample (deviceId, ts, bpm) VALUES ('my-whoop', 1780000500, 71)")
        }
        let file = insert(there), before = try await contents(store)
        let preview = try await store.previewForkBackup(stagedPath: try backup(file), options: options)
        let untouched = try await contents(store)
        XCTAssertEqual(untouched, before, "a preview writes nothing")
        let report = try await store.importForkBackup(stagedPath: try backup(file), options: options)
        XCTAssertEqual(preview.replacedNights, report.replacedNights)
        XCTAssertEqual(preview.added[.correctedNights], report.added[.correctedNights])
        let after = try await contents(store)
        XCTAssertEqual(after["hrSample"], before["hrSample"], "readings stay as they are")
        let again = try await store.importForkBackup(stagedPath: try backup(file), options: options)
        XCTAssertFalse(again.changedAnything)
        let second = try await contents(store)
        XCTAssertEqual(second, after, "the second run changes nothing")
        return (try await nights(store), report)
    }

    func testANightCorrectedThereReplacesOneThatNobodyCorrectedHere() async throws {
        let (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(1), to: at(8), edited: true, stages: "theirs")],
                                                  here: [Night(key: at(0) + 90, from: at(0) + 90, to: at(7), stages: "ours")])
        XCTAssertEqual(nights, [Night(key: at(0) + 90, from: at(1), to: at(8), edited: true, stages: "theirs")], "our key, their times")
        XCTAssertEqual(report.replacedNights, 1)
        XCTAssertNil(report.added[.correctedNights])
        XCTAssertEqual(report.alreadyHere, [:])
        XCTAssertEqual(report.scoreFrom, at(0) + 90, "scored again from the old start on")
    }

    func testTheReplacedNightIsMarkedForScoring() async throws {
        let store = try await ownStore()
        let sql = insert([Night(key: at(0), from: at(0), to: at(7), stages: "ours")])
        try await store.syncWrite { db in try db.execute(sql: sql) }
        _ = try await store.importForkBackup(stagedPath: try backup(insert([Night(key: at(0), from: at(1), to: at(8), edited: true)])), options: options)
        let cursor = try await store.cursor(WhoopStore.importedDaysCursor)
        XCTAssertEqual(cursor, at(0))
        let marks = try await int(store, "SELECT COUNT(*) FROM analysisInputRevision WHERE deviceId LIKE 'my-whoop%'") ?? 0
        XCTAssertGreaterThan(marks, 0)
        let after = try await nights(store)
        XCTAssertEqual(after.first?.stages, "ours", "stages that did not come along stay until the pass works them out")
    }

    func testANightCorrectedOnlyHereStays() async throws {
        let mine = Night(key: at(0), from: at(0.5), to: at(6.5), edited: true, stages: "ours")
        let (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(0), to: at(7), stages: "theirs")], here: [mine])
        XCTAssertEqual(nights, [mine])
        XCTAssertEqual(report.replacedNights, 0)
        XCTAssertNil(report.added[.nights])
    }

    func testANightCorrectedOnBothSidesStaysAsItIsHere() async throws {
        let mine = Night(key: at(0), from: at(0.5), to: at(6.5), edited: true, stages: "ours")
        let (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(1), to: at(8), edited: true, stages: "theirs")], here: [mine])
        XCTAssertEqual(nights, [mine])
        XCTAssertEqual(report.replacedNights, 0)
        XCTAssertEqual(report.alreadyHere[.correctedNights], 1)
    }

    /// No night and no reading here: the night comes as it is, stages included.
    func testACorrectedNightWithoutAnythingHereStandsAsImported() async throws {
        let theirs = Night(key: at(24), from: at(25), to: at(31), edited: true, stages: "theirs")
        let (nights, report) = try await takeOver(there: [theirs], here: [])
        XCTAssertEqual(nights, [theirs])
        XCTAssertEqual(report.added[.correctedNights], 1)
        XCTAssertEqual(report.replacedNights, 0)
    }

    func testTwoSleepsOnOneDay() async throws {
        // The night was corrected there, the nap here was only detected: only the night changes.
        let nap = Night(key: at(15), from: at(15), to: at(16), stages: "nap")
        var (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(1), to: at(8), edited: true, stages: "theirs"), Night(key: at(15), from: at(15), to: at(16.2))],
                                                  here: [Night(key: at(0), from: at(0), to: at(7), stages: "ours"), nap])
        XCTAssertEqual(nights, [Night(key: at(0), from: at(1), to: at(8), edited: true, stages: "theirs"), nap])
        XCTAssertEqual(report.replacedNights, 1)

        // A nap entered there inside what this app took for one long night: the night stays, the nap is not added on top of it.
        let long = Night(key: at(0), from: at(0), to: at(11), stages: "ours")
        (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(0), to: at(1), edited: true)], here: [long])
        XCTAssertEqual(nights, [long])
        XCTAssertEqual(report.replacedNights, 0)
        XCTAssertEqual(report.alreadyHere[.correctedNights], 1)

        // Two sleeps corrected there, one here: the longer one takes the night, the other is added.
        (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(0.2), to: at(5), edited: true, stages: "one"), Night(key: at(6), from: at(6.2), to: at(8), edited: true, stages: "two")],
                                              here: [Night(key: at(0), from: at(0), to: at(8), stages: "ours")])
        XCTAssertEqual(nights, [Night(key: at(0), from: at(0.2), to: at(5), edited: true, stages: "one"), Night(key: at(6), from: at(6.2), to: at(8), edited: true, stages: "two")])
        XCTAssertEqual(report.replacedNights, 1)
        XCTAssertEqual(report.added[.correctedNights], 1)

        // A nap entered there and a night here on the same day have nothing to do with each other.
        let night = Night(key: at(0), from: at(0), to: at(7), stages: "ours"), entered = Night(key: at(15), from: at(15), to: at(16), edited: true)
        (nights, report) = try await takeOver(there: [entered], here: [night])
        XCTAssertEqual(nights, [night, entered])
    }

    func testANightInPiecesAndANightFromAnImport() async throws {
        // Worked out in two pieces here: the longer one takes the times, the other goes, it lies inside.
        var (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(0.1), to: at(8), edited: true, stages: "theirs")],
                                                  here: [Night(key: at(0), from: at(0), to: at(5), stages: "a"), Night(key: at(5.5), from: at(5.5), to: at(8), stages: "b")])
        XCTAssertEqual(nights, [Night(key: at(0), from: at(0.1), to: at(8), edited: true, stages: "theirs")])
        XCTAssertEqual(report.replacedNights, 1)

        // From a WHOOP export and worked out: both get the times, and it is one night.
        (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(1), to: at(8), edited: true, stages: "theirs")],
                                              here: [Night(lane: "my-whoop", key: at(0), from: at(0), to: at(7)), Night(key: at(0), from: at(0), to: at(7))])
        XCTAssertEqual(nights.map(\.from), [at(1), at(1)])
        XCTAssertEqual(nights.map(\.edited), [true, true])
        XCTAssertEqual(report.replacedNights, 1)

        // Corrected so far that the two no longer touch: still the night that was detected there.
        (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(3), to: at(9), edited: true)], here: [Night(key: at(0), from: at(0), to: at(2))])
        XCTAssertEqual(nights.map(\.from), [at(3)])
        XCTAssertEqual(report.replacedNights, 1)
    }

    /// The daily pass stages and scores the nights of its own lane, so the corrected one has to stand there.
    func testANightThatIsHereOnlyFromAnImportGetsACorrectedOneOfItsOwn() async throws {
        let there = [Night(key: at(0), from: at(1), to: at(8), edited: true, stages: "theirs"), Night(lane: "my-whoop", key: at(0), from: at(0), to: at(7))]
        var (nights, report) = try await takeOver(there: there, here: [Night(lane: "my-whoop", key: at(0) + 60, from: at(0) + 60, to: at(7))])
        XCTAssertEqual(Set(nights.map(\.lane)), ["my-whoop", "my-whoop-noop"])
        XCTAssertEqual(nights.map(\.from), [at(1), at(1)])
        XCTAssertEqual(nights.map(\.edited), [true, true])
        XCTAssertEqual(report.replacedNights, 1)

        // Nothing here: both rows of the backup are added, and nothing counts as replaced.
        (nights, report) = try await takeOver(there: there, here: [])
        XCTAssertEqual(nights.count, 2)
        XCTAssertEqual(report.replacedNights, 0)
        XCTAssertEqual(report.added[.correctedNights], 1)
        XCTAssertEqual(report.added[.nights], 1)
    }

    /// Corrected here to the late half and there to the early one: one night, and ours stays the only one.
    func testTwoCorrectionsThatShareNothingAreStillOneNight() async throws {
        let mine = Night(key: at(0) + 90, from: at(5), to: at(9), edited: true)
        let (nights, report) = try await takeOver(there: [Night(key: at(0), from: at(0.2), to: at(4), edited: true)], here: [mine])
        XCTAssertEqual(nights, [mine])
        XCTAssertEqual(report.alreadyHere[.correctedNights], 1)
    }

    func testANightDeletedHereDoesNotComeBackCorrected() async throws {
        let store = try await ownStore()
        var options = self.options
        options.deletedNights = [at(0)..<at(7)]
        let report = try await store.importForkBackup(stagedPath: try backup(insert([Night(key: at(0), from: at(0.5), to: at(7.5), edited: true)])), options: options)
        XCTAssertNil(report.added[.correctedNights])
        XCTAssertEqual(report.replacedNights, 0)
    }

    // MARK: what is recognised

    func testABackupIsRecognisedByItsTables() async throws {
        XCTAssertNoThrow(try WhoopStore.checkForkBackup(at: try backup()))
        let own = try await ownStore()
        let path = try await own.asyncRead { db in try String.fetchOne(db, sql: "SELECT file FROM pragma_database_list WHERE name = 'main'") }
        XCTAssertThrowsError(try WhoopStore.checkForkBackup(at: try XCTUnwrap(path))) { XCTAssertEqual($0 as? ForkBackupError, .ownBackup) }
        XCTAssertThrowsError(try WhoopStore.checkForkBackup(at: try backup("DROP TABLE logEntry"))) {
            XCTAssertEqual($0 as? ForkBackupError, .notRecognised)
        }
        let junk = FileManager.default.temporaryDirectory.appendingPathComponent("junk-\(UUID().uuidString)")
        try Data(repeating: 7, count: 5_000).write(to: junk)
        defer { try? FileManager.default.removeItem(at: junk) }
        XCTAssertThrowsError(try WhoopStore.checkForkBackup(at: junk.path)) { XCTAssertEqual($0 as? ForkBackupError, .unreadable) }
    }

    // MARK: everything once, nothing twice

    private var everything: String {
        """
        INSERT INTO hrSample (deviceId, ts, bpm) VALUES ('my-whoop', \(base), 60), ('my-whoop', \(base + 1), 61);
        INSERT INTO rrInterval (deviceId, ts, rrMs) VALUES ('my-whoop', \(base), 1000);
        INSERT INTO battery (deviceId, ts, soc) VALUES ('my-whoop', \(base), 80);
        INSERT INTO sleepSession (deviceId, startTs, endTs, efficiency, userEdited) VALUES
          ('my-whoop', \(base), \(base + 25_000), 91.5, 0), ('my-whoop-noop', \(base + 86_400), \(base + 111_400), 0.9, 1),
          ('my-whoop-noop', \(base + 172_800), \(base + 190_000), 0.9, 0);
        INSERT INTO workout (deviceId, startTs, endTs, sport, source, kcalTyped) VALUES
          ('my-whoop', \(base + 40_000), \(base + 43_000), 'Running', 'manual', 1),
          ('my-whoop', \(base + 50_000), \(base + 53_600), 'Strength Training', 'manual', NULL),
          ('strava-import', \(base + 60_000), \(base + 63_000), 'Cycling', 'strava', NULL);
        INSERT INTO liftSession (id, deviceId, startTs, endTs, sport, programName, sessionRpe) VALUES
          ('s-1', 'my-whoop', \(base + 50_000), \(base + 53_600), 'Strength Training', 'Push day', 8);
        INSERT INTO liftSet (id, deviceId, sessionId, ord, exercise, primaryMuscle, setIndex, weightKg, reps, isWarmup, setKind) VALUES
          ('a', 'my-whoop', 's-1', 0, 'Bench Press', 'chest', 0, 40, 10, 1, NULL),
          ('b', 'my-whoop', 's-1', 1, 'Bench Press', 'chest', 1, 80, 5, 0, NULL),
          ('c', 'my-whoop', 's-1', 2, 'My Own Curl', 'biceps', 0, 12, 12, 0, 'drop');
        INSERT INTO bodyMeasurement (id, deviceId, ts, kind, value) VALUES ('bm-3', 'noop-log', \(base + 600_000), 'leftBicep', 35);
        INSERT INTO labMarker (id, deviceId, markerKey, category, day, takenAt, value, unit, source) VALUES
          ('l-1', 'my-whoop', 'ferritin', 'bloodPanel', '2026-06-01', \(base + 300_000), 80, 'ng/mL', 'manual');
        INSERT INTO logEntry (id, deviceId, item, day, amount, answer, source, createdAt) VALUES
          ('p1', 'noop-log', 'period', '2026-06-10', 3, NULL, 'tap', 1), ('p2', 'noop-log', 'period', '2026-06-11', NULL, NULL, 'health', 1),
          ('p3', 'noop-log', 'cycle.cramps', '2026-06-10', 2, NULL, 'tap', 1), ('p4', 'noop-log', 'cycle.mood', '2026-06-10', 2, NULL, 'tap', 1),
          ('s1', 'noop-log', 'detox', '2026-06-10', NULL, NULL, 'tap', 1), ('m1', 'noop-log', 'painMeds', '2026-06-10', NULL, 1, 'tap', 1),
          ('m2', 'noop-log', 'q:Ramipril', '2026-06-10', NULL, 1, 'tap', 1), ('x1', 'noop-log', 'moonPhase', '2026-06-10', 1, NULL, 'tap', 1);
        INSERT INTO metricSeries VALUES ('apple-health', '2026-06-01', 'vo2max', 44), ('strange-source', '2026-06-01', 'x', 1),
          ('my-whoop-noop', '2026-06-01', 'x', 1);
        INSERT INTO mealPlanDay VALUES ('noop-log', '2026-06-01', '{}');
        INSERT INTO foodDayMark VALUES ('noop-log', '2026-06-02', 1);
        CREATE TABLE futureThing (id TEXT); INSERT INTO futureThing VALUES ('1'), ('2');
        """
    }

    func testEverythingArrivesOnceAndTheReportSaysWhat() async throws {
        let store = try await ownStore()
        var options = options
        options.medicineItems = ["q:Ramipril"]
        let report = try await store.importForkBackup(stagedPath: try backup(everything, wal: true), options: options)

        XCTAssertEqual(report.added, [
            .rawSamples: 4, .nights: 1, .correctedNights: 1, .workouts: 3, .strengthSessions: 1, .strengthSets: 3,
            .workoutRatings: 2, .foodEntries: 1, .ownFoods: 1, .weights: 2, .bodyMeasures: 2, .labValues: 1,
            // stress from the shared table; sauna, alcohol and the own question from the day log
            .journalAnswers: 4, .cycleEntries: 3, .dayValues: 1,
        ])
        XCTAssertEqual(report.alreadyHere, [:])
        XCTAssertEqual(report.notTaken, [.soberLog: 1, .medications: 2, .cycleNotes: 2, .otherLogEntries: 1, .mealPlans: 1, .foodsWithoutWeight: 1])
        XCTAssertEqual(report.unknownTables, ["futureThing": 2])
        XCTAssertEqual(report.unknownColumns, ["workout.kcalTyped"])
        XCTAssertEqual(report.unknownSources, ["strange-source": 1])
        XCTAssertEqual(report.unreadable, 0)

        let nights = try await store.asyncRead { db in
            try Row.fetchAll(db, sql: "SELECT deviceId, startTs, efficiency, userEdited FROM sleepSession ORDER BY startTs").map(\.description)
        }
        XCTAssertEqual(nights, ["[deviceId:\"my-whoop\" startTs:\(base) efficiency:0.915 userEdited:0]",
                                "[deviceId:\"my-whoop-noop\" startTs:\(base + 86_400) efficiency:0.9 userEdited:1]"])
        let lanes = try await store.asyncRead { db in
            try Row.fetchAll(db, sql: "SELECT deviceId, source FROM workout ORDER BY startTs").map { "\($0["deviceId"] as String)/\($0["source"] as String)" }
        }
        XCTAssertEqual(lanes, ["my-whoop/manual", "lifting/lifting", "activity-file/activity-file"])
        let sets = try await store.asyncRead { db in
            try Row.fetchAll(db, sql: "SELECT exerciseIdx, idx, type, weightKg FROM hevySet ORDER BY exerciseIdx, idx").map(\.description)
        }
        XCTAssertEqual(sets, ["[exerciseIdx:0 idx:0 type:\"warmup\" weightKg:40.0]", "[exerciseIdx:0 idx:1 type:\"normal\" weightKg:80.0]",
                              "[exerciseIdx:1 idx:0 type:\"dropset\" weightKg:12.0]"])
        let alcohol = try await store.asyncRead { db in
            try Double.fetchOne(db, sql: "SELECT numericValue FROM journal WHERE question = ?", arguments: [SiblingStoreAdoption.itemQuestions["alcohol"]])
        }
        XCTAssertEqual(alcohol, 2, "two drinks on one day are one answer")
        let cycle = try await store.asyncRead { db in
            try String.fetchAll(db, sql: "SELECT day || ' ' || key FROM metricSeries WHERE deviceId = 'noop-cycle' ORDER BY day, key")
        }
        XCTAssertEqual(cycle, ["2026-06-10 flow", "2026-06-10 period_start", "2026-06-10 symptom.cramps"])
        let biceps = try await store.asyncRead { db in try Double.fetchOne(db, sql: "SELECT value FROM metricSeries WHERE key = 'biceps_l'") }
        XCTAssertEqual(biceps, 35, "the reading reaches the series the body page draws")
    }

    func testTheSameFileTwiceChangesNothing() async throws {
        let store = try await ownStore()
        let path = try backup(everything)
        let first = try await store.importForkBackup(stagedPath: path, options: options)
        XCTAssertGreaterThan(first.addedTotal, 20)
        let before = try await contents(store)
        let second = try await store.importForkBackup(stagedPath: path, options: options)
        XCTAssertEqual(second.added, [:])
        let after = try await contents(store)
        for (table, rows) in before { XCTAssertEqual(after[table], rows, table) }
        XCTAssertEqual(second.alreadyHere[.rawSamples], 4)
        XCTAssertEqual(second.notTaken, first.notTaken)
        XCTAssertNil(second.scoreFrom)
    }

    func testTheBackupFileKeepsItsRows() async throws {
        let store = try await ownStore()
        let path = try backup(everything)
        func rows() throws -> [String] {
            try DatabaseQueue(path: path).read { db in
                try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table'").sorted().map {
                    "\($0) \(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \"\($0)\"") ?? 0)"
                }
            }
        }
        let before = try rows()
        _ = try await store.importForkBackup(stagedPath: path, options: options)
        XCTAssertEqual(try rows(), before)
    }

    // MARK: what is here stays

    func testNothingHereIsReplaced() async throws {
        let store = try await ownStore()
        try await store.syncWrite { [base] db in
            try db.execute(sql: """
                INSERT INTO hrSample (deviceId, ts, bpm) VALUES ('my-whoop', \(base), 99);
                INSERT INTO rrInterval (deviceId, ts, rrMs) VALUES ('my-whoop', \(base + 3), 777);
                INSERT INTO sleepSession (deviceId, startTs, endTs, efficiency, userEdited) VALUES ('my-whoop', \(base + 600), \(base + 24_000), 0.5, 0),
                  ('my-whoop-noop', \(base + 86_000), \(base + 111_000), 0.5, 1);
                INSERT INTO workout (deviceId, startTs, endTs, sport, source) VALUES ('my-whoop', \(base + 40_030), \(base + 43_000), 'Run', 'manual'),
                  ('hevy', \(base + 50_010), \(base + 53_000), 'Strength Training', 'hevy');
                INSERT INTO trainingSessionRating (id, sessionId, workoutStartTs, ratedAtTs, rpe, sport, source)
                  VALUES ('mine', NULL, 1780300000, 1, 2, NULL, 'manual');
                INSERT INTO bodyWeightEntry (id, deviceId, day, takenAt, weightKg, source) VALUES
                  ('w', 'noop-weight', '\(SiblingStoreAdoption.localDay(1_780_600_000))', 1780590000, 70, 'manual');
                INSERT INTO labMarker (id, deviceId, markerKey, category, day, takenAt, value, unit, source) VALUES
                  ('l', 'my-whoop', 'ferritin', 'bloodPanel', '2026-06-01', 5, 11, 'ng/mL', 'manual');
                INSERT INTO journal (deviceId, day, question, answeredYes) VALUES ('noop-journal', '2026-06-01', 'did you feel stressed?', 0);
                INSERT INTO metricSeries VALUES ('noop-cycle', '2026-06-06', 'period_start', 1), ('noop-cycle', '2026-06-10', 'flow', 1),
                  ('apple-health', '2026-06-01', 'vo2max', 50);
                """)
        }
        let before = try await contents(store)
        let report = try await store.importForkBackup(stagedPath: try backup(everything), options: options)
        let after = try await contents(store)
        for (table, rows) in before where !["cursors", "analysisInputRevision", "analysisDeviceRevision", "rawStreamBucket", "rawStreamCounter"].contains(table) {
            XCTAssertTrue(Set(rows).isSubset(of: after[table] ?? []), "\(table) lost or changed a row")
        }
        XCTAssertEqual(report.added[.rawSamples], 2, "one heart rate second and the battery level; the beats' minute is ours")
        XCTAssertNil(report.added[.nights])
        XCTAssertNil(report.added[.correctedNights])
        XCTAssertEqual(report.replacedNights, 0, "a night corrected here keeps its times")
        XCTAssertNil(report.added[.strengthSessions])
        XCTAssertEqual(report.added[.workouts], 1, "only the ride")
        XCTAssertEqual(report.added[.weights], 1, "the other day's")
        XCTAssertNil(report.added[.labValues])
        XCTAssertNil(report.added[.dayValues])
        XCTAssertEqual(report.added[.cycleEntries], 1, "the symptom; a start within ten days and a flow level are here")
        let rating = try await int(store, "SELECT CAST(rpe AS INTEGER) FROM trainingSessionRating WHERE workoutStartTs = 1780300000")
        XCTAssertEqual(rating, 2)
    }

    // MARK: what was deleted here stays deleted (v139)

    /// One of each entry the wearer can delete, as the other app holds it, all made on `base`.
    private var oneOfEach: String {
        """
        DELETE FROM foodLog; DELETE FROM logEntry; DELETE FROM foodItem; DELETE FROM bodyMeasurement; DELETE FROM labMarker; DELETE FROM journal; DELETE FROM workoutFeel;
        INSERT INTO logEntry (id, deviceId, item, day, start, amount, unit, answer, source, createdAt) VALUES
          ('f-1', 'noop-log', 'food', '2026-05-28', \(base), 300, 'kcal', NULL, 'sheet', \(base)),
          ('j-1', 'noop-log', 'sauna', '2026-05-28', NULL, NULL, NULL, 1, 'tap', \(base));
        INSERT INTO foodLog (id, deviceId, name, serving, servings, grams, source, nutrients, createdAt) VALUES
          ('f-1', 'noop-log', 'Oatmeal', '1 bowl', 1, 250, 'usda', '{"energy":300}', \(base));
        INSERT INTO foodItem (id, deviceId, name, source, servings, nutrients, createdAt) VALUES
          ('i-1', 'noop-log', 'Greek yogurt', 'custom', '[{"label":"1 cup","grams":200}]', '{"energy":120}', \(base));
        INSERT INTO bodyMeasurement (id, deviceId, ts, kind, value) VALUES
          ('w-1', 'noop-log', \(base), 'weight', 80), ('n-1', 'noop-log', \(base), 'neck', 38);
        INSERT INTO labMarker (id, deviceId, markerKey, category, day, takenAt, value, unit, source) VALUES
          ('l-1', 'my-whoop', 'ferritin', 'bloodPanel', '2026-05-28', \(base), 80, 'ng/mL', 'manual');
        """
    }
    private let everyKind: [Report.Kind: Int] = [.foodEntries: 1, .ownFoods: 1, .weights: 1, .bodyMeasures: 1, .labValues: 1, .journalAnswers: 1]

    /// Deletes every entry of `oneOfEach` through the functions the pages use.
    private func deleteAll(_ store: WhoopStore, at now: Int) async throws {
        let ids = try await store.asyncRead { db in
            (food: try String.fetchAll(db, sql: "SELECT id FROM foodLogEntry"), own: try String.fetchAll(db, sql: "SELECT id FROM foodCustom"),
             weights: try String.fetchAll(db, sql: "SELECT id FROM bodyWeightEntry"), lab: try String.fetchAll(db, sql: "SELECT id FROM labMarker"),
             answers: try Row.fetchAll(db, sql: "SELECT deviceId, day, question FROM journal").map { [$0[0] as String, $0[1], $0[2]] })
        }
        let removed = try await store.deleteFoodLogEntries(ids: ids.food, at: now)
        XCTAssertEqual(removed.count, ids.food.count)
        for id in ids.own { try await store.deleteCustomFood(id: id, at: now) }
        for id in ids.weights { try await store.deleteBodyWeight(id: id, at: now) }
        for id in ids.lab { try await store.deleteLabMarker(id: id, at: now) }
        for a in ids.answers { try await store.deleteJournal(deviceId: a[0], day: a[1], question: a[2], at: now) }
    }

    func testWhatWasDeletedDoesNotComeBackWithAnOlderBackup() async throws {
        let store = try await ownStore()
        let first = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertEqual(first.added, everyKind)
        try await deleteAll(store, at: base + 1000)

        let preview = try await store.previewForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertEqual(preview.keptAway, everyKind)
        let again = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertEqual(again.added, [:])
        XCTAssertEqual(again.keptAway, everyKind)
        XCTAssertEqual(again.alreadyHere, [:], "a deleted entry is not called one that is here")
        XCTAssertFalse(again.changedAnything)
        for table in ["foodLogEntry", "foodCustom", "bodyWeightEntry", "labMarker", "journal"] {
            let rows = try await int(store, "SELECT COUNT(*) FROM \(table)")
            XCTAssertEqual(rows, 0, table)
        }
    }

    /// The other app knows the entry under an id of its own: what it is and when it was has to be enough.
    func testTheSameEntryUnderAnotherIdStaysAwayToo() async throws {
        let store = try await ownStore()
        try await store.saveFoodLogEntries([FoodLogEntry(id: "mine", loggedAt: base + 20, day: "2026-05-28", foodId: nil, name: "oatmeal ", grams: 250, per100g: nil,
                                                         totals: ["energy_kcal": 300], origin: .quick, createdAt: base, updatedAt: base)])
        try await store.saveCustomFood(CustomFood(id: "mine", name: "greek yogurt", per100g: ["energy_kcal": 60], origin: .own, createdAt: base, updatedAt: base))
        try await store.upsertBodyWeights([BodyWeightRow(id: "mine", deviceId: WhoopStore.noopWeightSourceId, day: "2026-05-28", takenAt: base, weightKg: 80, source: "manual", note: nil)])
        try await store.upsertLabMarkers([("ferritin", "a"), ("neck", "b")].map {
            LabMarkerRow(id: $0.1, deviceId: "my-whoop", markerKey: $0.0, category: "bloodPanel", day: "2026-05-28", takenAt: base, value: 1, valueText: nil,
                         unit: "x", source: "manual", note: nil, referenceText: nil)
        })
        try await store.upsertJournal([JournalEntry(day: "2026-05-28", question: try XCTUnwrap(ForkBackupTables.journalQuestion("sauna")).uppercased(), answeredYes: true, notes: nil)],
                                      deviceId: "noop-journal")
        try await deleteAll(store, at: base + 1000)
        let report = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertEqual(report.added, [:])
        XCTAssertEqual(report.keptAway, everyKind)
    }

    func testAnEntryAddedAgainIsNoLongerDeleted() async throws {
        let store = try await ownStore()
        _ = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        let food = try await store.asyncRead { db in try String.fetchAll(db, sql: "SELECT id FROM foodLogEntry") }
        let removed = try await store.deleteFoodLogEntries(ids: food, at: base + 1000)
        let weight = try await store.bodyWeights(deviceId: WhoopStore.noopWeightSourceId)
        try await store.deleteBodyWeight(id: weight[0].id, at: base + 1000)
        let marked = try await int(store, "SELECT COUNT(*) FROM removedEntry")
        XCTAssertEqual(marked, 4, "each under its id and under what it is")
        // "Undo" and a fresh entry of the same weigh-in both end the deletion.
        try await store.saveFoodLogEntries(removed)
        try await store.upsertBodyWeights([BodyWeightRow(id: "fresh", deviceId: WhoopStore.noopWeightSourceId, day: weight[0].day, takenAt: weight[0].takenAt,
                                                         weightKg: 81, source: "manual", note: nil)])
        let left = try await store.asyncRead { db in try String.fetchAll(db, sql: "SELECT key FROM removedEntry") }
        XCTAssertEqual(left, ["id:w-1"], "only the old id of the weigh-in, which was not stored again")
        let report = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertNil(report.keptAway[.foodEntries])
        XCTAssertNil(report.keptAway[.weights], "the day has a weigh-in of its own")
        let rows = try await int(store, "SELECT COUNT(*) FROM foodLogEntry")
        XCTAssertEqual(rows, 1)
    }

    func testABackupMeetsAPhoneThatNeverDeletedAnything() async throws {
        let other = try await ownStore()
        let report = try await other.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertEqual(report.added, everyKind)
        XCTAssertEqual(report.keptAway, [:])
        // Deleting something else holds back nothing of it: the same food an hour later, another day's answer.
        let store = try await ownStore()
        try await store.saveFoodLogEntries([FoodLogEntry(id: "later", loggedAt: base + 3600, day: "2026-05-28", foodId: nil, name: "Oatmeal", grams: 250, per100g: nil,
                                                         totals: ["energy_kcal": 300], origin: .quick, createdAt: base, updatedAt: base)])
        try await store.deleteFoodLogEntries(ids: ["later"], at: base + 5000)
        let question = try XCTUnwrap(ForkBackupTables.journalQuestion("sauna"))
        try await store.upsertJournal([JournalEntry(day: "2026-05-29", question: question, answeredYes: true, notes: nil)], deviceId: "noop-journal")
        try await store.deleteJournal(deviceId: "noop-journal", day: "2026-05-29", question: question, at: base + 5000)
        let mixed = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertEqual(mixed.added, everyKind)
        XCTAssertEqual(mixed.keptAway, [:])
    }

    /// Which of the two came last decides, where the backup says when.
    func testAnEntryMadeOrChangedAfterTheDeletionComesIn() async throws {
        for (deletedAt, comes) in [(base + 1000, false), (base, false), (base - 1000, true)] {
            let store = try await ownStore()
            _ = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
            try await deleteAll(store, at: deletedAt)
            let report = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
            // A weigh-in, a measurement and a lab value carry no time of their making there: the deletion counts.
            XCTAssertEqual(report.added, comes ? [.foodEntries: 1, .ownFoods: 1, .journalAnswers: 1] : [:], "\(deletedAt - base)")
            XCTAssertEqual(report.keptAway, comes ? [.weights: 1, .bodyMeasures: 1, .labValues: 1] : everyKind)
            guard comes else { continue }
            let marks = try await int(store, "SELECT COUNT(*) FROM removedEntry WHERE kind IN ('food', 'ownFood', 'journal')")
            XCTAssertEqual(marks, 0, "it is here again, so the deletion is over")
        }
        // Edited there after it was deleted here.
        let store = try await ownStore()
        _ = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        try await deleteAll(store, at: base + 1000)
        let edited = try await store.importForkBackup(stagedPath: try backup(oneOfEach + "UPDATE logEntry SET editedAt = \(base + 2000);"), options: options)
        XCTAssertEqual(edited.added, [.foodEntries: 1, .journalAnswers: 1])
    }

    /// The journal keeps its entries by behaviour, the backup by question.
    func testAnAnswerDeletedInTheJournalStaysAwayUnderItsQuestion() async throws {
        var options = options
        let question = try XCTUnwrap(ForkBackupTables.journalQuestion("sauna"))
        options.behaviour = { $0 == question || $0 == "sauna" ? "sauna" : nil }
        func event(_ id: String) -> JournalEvent {
            JournalEvent(id: id, behaviourId: "sauna", day: "2026-05-28", answer: true, source: JournalEvent.Source.manual, createdTs: base, updatedTs: base)
        }
        let store = try await ownStore()
        try await store.upsertJournalEvents([event("a"), event("b")])
        try await store.deleteJournalEvents(ids: ["a"], at: base + 1000)
        let stillAnswered = try await store.previewForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertNil(stillAnswered.keptAway[.journalAnswers], "one of two is gone, the day is still answered")
        try await store.deleteJournalEvents(ids: ["b"], at: base + 1000)
        let report = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertEqual(report.keptAway[.journalAnswers], 1)
        try await store.upsertJournalEvents([event("c")])
        let answeredAgain = try await store.previewForkBackup(stagedPath: try backup(oneOfEach), options: options)
        XCTAssertNil(answeredAgain.keptAway[.journalAnswers])
    }

    func testADeletedRecipeIsMarkedAndTheMarkGoesWithTheSameRecipe() async throws {
        let store = try await ownStore()
        let recipe = FoodRecipe(id: "r", name: "Lentil  Soup", servings: 2, items: [.init(foodId: nil, name: "Lentils", grams: 100, per100g: ["energy_kcal": 300])],
                                createdAt: base, updatedAt: base)
        try await store.saveFoodRecipe(recipe)
        try await store.deleteFoodRecipe(id: "r", at: base + 10)
        let marks = try await store.asyncRead { db in try String.fetchAll(db, sql: "SELECT key FROM removedEntry WHERE kind = 'recipe' ORDER BY key") }
        XCTAssertEqual(marks, ["id:r", "named:lentil soup"])
        let away = try await store.asyncRead { db in
            (try RemovedEntry.recipe(id: nil, name: "lentil soup").staysAway(changedAt: nil, in: db), try RemovedEntry.recipe(id: nil, name: "lentil soup").staysAway(changedAt: 1_780_000_011, in: db))
        }
        XCTAssertTrue(away.0)
        XCTAssertFalse(away.1)
        try await store.saveFoodRecipe(recipe)
        let left = try await int(store, "SELECT COUNT(*) FROM removedEntry")
        XCTAssertEqual(left, 0)
    }

    /// A deletion that fails leaves no mark, and a mark that fails leaves the entry.
    func testTheMarkAndTheDeletionAreOne() async throws {
        let store = try await ownStore()
        try await store.upsertBodyWeights([BodyWeightRow(id: "w", deviceId: WhoopStore.noopWeightSourceId, day: "2026-05-28", takenAt: base, weightKg: 80, source: "manual", note: nil)])
        try await store.syncWrite { db in
            try db.execute(sql: "CREATE TRIGGER refuse BEFORE INSERT ON removedEntry BEGIN SELECT RAISE(ABORT, 'no'); END")
        }
        do { try await store.deleteBodyWeight(id: "w"); XCTFail("the mark was refused") } catch {}
        let weights = try await store.bodyWeights(deviceId: WhoopStore.noopWeightSourceId)
        XCTAssertEqual(weights.count, 1)
    }

    /// Forgetting a whole source is not deleting its entries one by one.
    func testForgettingADeviceMarksNothing() async throws {
        let store = try await ownStore()
        _ = try await store.importForkBackup(stagedPath: try backup(oneOfEach), options: options)
        try DeviceRegistryStore(dbQueue: store.registryWriter).deleteAllData(deviceId: "my-whoop")
        let marks = try await int(store, "SELECT COUNT(*) FROM removedEntry")
        XCTAssertEqual(marks, 0)
    }

    func testDeletedNightsWorkoutsAndImportsStayAway() async throws {
        let store = try await ownStore()
        try await store.syncWrite { [base] db in
            try db.execute(sql: "INSERT INTO removedImport (deviceId, startTs) VALUES ('lifting', \(base + 50_000))")
        }
        var options = options
        options.deletedNights = [base..<(base + 25_000)]
        options.deletedWorkouts = [(base + 40_000)..<(base + 43_000)]
        let report = try await store.importForkBackup(stagedPath: try backup(everything), options: options)
        XCTAssertNil(report.added[.nights])
        XCTAssertNil(report.added[.strengthSessions])
        let run = try await int(store, "SELECT COUNT(*) FROM workout WHERE startTs = \(base + 40_000)")
        XCTAssertEqual(run, 0)
    }

    /// What the fork had taken from this app earlier carries ids that say so.
    func testDataThatCameFromHereIsNotDoubled() async throws {
        let store = try await ownStore()
        let entry = FoodLogEntry(id: "own-1", loggedAt: base + 1_000, day: SiblingStoreAdoption.localDay(base + 1_000),
                                 foodId: nil, name: "Soup", grams: nil, per100g: nil, totals: ["energy_kcal": 90], origin: .quick, createdAt: base, updatedAt: base)
        let saved = try await store.saveFoodLogEntries([entry])
        XCTAssertTrue(saved)
        try await store.syncWrite { [base] db in
            try db.execute(sql: """
                INSERT INTO trainingWorkoutNative (id, title, startedAtTs, endedAtTs, plannedDay, routineIdsJSON, source)
                  VALUES ('tw', 'Legs', \(base + 9_000), \(base + 9_900), '2026-05-28', '[]', 'app')
                """)
        }
        let report = try await store.importForkBackup(stagedPath: try backup("""
            DELETE FROM foodLog; DELETE FROM foodItem; DELETE FROM workoutFeel;
            INSERT INTO logEntry (id, deviceId, item, day, start, amount, unit, source, createdAt) VALUES
              ('m-food-forge-own-1', 'noop-log', 'food', '2026-01-01', \(base + 5_000), 90, 'kcal', 'import', 1),
              ('m-food-forge-gone', 'noop-log', 'food', '2026-05-01', \(base + 6_000), 50, 'kcal', 'import', 1);
            INSERT INTO foodLog (id, deviceId, name, servings, source, nutrients, createdAt) VALUES
              ('m-food-forge-own-1', 'noop-log', 'Soup', 1, 'custom', '{"energy":90}', 1),
              ('m-food-forge-gone', 'noop-log', 'Bread', 1, 'custom', '{"energy":50}', 1);
            INSERT INTO liftSession (id, deviceId, startTs, sport) VALUES ('forge-tw-tw', 'my-whoop', \(base + 500_000), 'Strength Training');
            INSERT INTO liftSet (id, deviceId, sessionId, ord, exercise, setIndex) VALUES ('forge-ts-1', 'my-whoop', 'forge-tw-tw', 0, 'Squat', 0);
            """), options: options)
        XCTAssertEqual(report.added[.foodEntries], 1)
        XCTAssertEqual(report.alreadyHere[.foodEntries], 1)
        XCTAssertNil(report.added[.strengthSessions])
        let ids = try await store.asyncRead { db in try String.fetchAll(db, sql: "SELECT id FROM foodLogEntry ORDER BY id") }
        XCTAssertEqual(ids, ["gone", "own-1"], "a lost entry comes back under its own id")
    }

    // MARK: all or nothing

    func testAFailureLeavesTheStoreAsItWas() async throws {
        let store = try await ownStore()
        // The last thing the import writes fails.
        try await store.syncWrite { db in
            try db.execute(sql: """
                CREATE TRIGGER failing BEFORE INSERT ON cursors WHEN NEW.name = '\(WhoopStore.importedDaysCursor)'
                BEGIN SELECT RAISE(ABORT, 'no'); END
                """)
        }
        let before = try await contents(store)
        do {
            _ = try await store.importForkBackup(stagedPath: try backup(everything), options: options)
            XCTFail("must throw")
        } catch {}
        let after = try await contents(store)
        XCTAssertEqual(after, before)
        try await store.syncWrite { db in try db.execute(sql: "DROP TRIGGER failing") }
        let report = try await store.importForkBackup(stagedPath: try backup(everything), options: options)
        XCTAssertGreaterThan(report.addedTotal, 20, "nothing of the failed attempt is in the way")
    }

    // MARK: raw readings

    func testNewReadingsMarkTheirDaysAndAskForScoring() async throws {
        let store = try await ownStore()
        try await store.setCursor(WhoopStore.importedDaysCursor, day0 + 40 * 86_400)
        let report = try await store.importForkBackup(stagedPath: try backup("""
            INSERT INTO hrSample (deviceId, ts, bpm) VALUES ('my-whoop', \(base), 60), ('whoop-abc', \(base + 200_000), 61),
              ('my-whoop', 5, 60), ('my-whoop', \(base + 200 * 86_400), 60), ('band-of-nobody', \(base), 60);
            INSERT INTO battery (deviceId, ts, soc) VALUES ('my-whoop', \(day0 - 5 * 86_400), 80);
            """), options: options)
        XCTAssertEqual(report.unreadable, 2, "a clock that was never set, and a day that has not come")
        XCTAssertEqual(report.unknownSources, ["band-of-nobody": 1])
        XCTAssertEqual(report.scoreFrom, day0, "battery levels score nothing")
        XCTAssertEqual(report.rawDays, 2)
        let ids = try await store.asyncRead { db in try String.fetchAll(db, sql: "SELECT DISTINCT deviceId FROM hrSample") }
        XCTAssertEqual(ids, ["my-whoop"], "every WHOOP is one here")
        let days = try await store.asyncRead { db in
            try Int.fetchAll(db, sql: "SELECT utcDay FROM analysisInputRevision WHERE deviceId = 'my-whoop' ORDER BY utcDay")
        }
        XCTAssertTrue(Set(days).isSuperset(of: [WhoopStore.utcDay(base), WhoopStore.utcDay(base + 200_000)]))
        let cursor = try await store.cursor(WhoopStore.importedDaysCursor)
        XCTAssertEqual(cursor, day0, "the earlier start wins")
    }

    /// A second import whose days begin no earlier leaves the earliest day as it was; the pass that ran meanwhile must
    /// not take it as done.
    func testAnImportDuringAPassAsksForAnother() async throws {
        let store = try await ownStore()
        func add(_ ts: Int) async throws {
            try await store.importForkBackup(stagedPath: try backup("INSERT INTO hrSample (deviceId, ts, bpm) VALUES ('my-whoop', \(ts), 60)"),
                                             options: options)
        }
        func waits() async throws -> Bool { try await store.cursor(WhoopStore.importedDaysCursor) != nil }
        try await add(base)
        let asked = try await store.cursor(WhoopStore.importedDaysCursor), run = try await store.cursor(WhoopStore.importedDaysRunCursor)
        let from = try XCTUnwrap(asked)
        try await add(base + 86_400)
        try await store.noteImportedDaysScored(from: from, run: run ?? 0)
        var open = try await waits()
        XCTAssertTrue(open, "the second import's days still wait")
        let now = try await store.cursor(WhoopStore.importedDaysRunCursor)
        try await store.noteImportedDaysScored(from: from, run: now ?? 0)
        open = try await waits()
        XCTAssertFalse(open)
    }

    /// Finite, and still no whole number a program can hold.
    func testAnAbsurdAmountIsLeftOutInsteadOfEndingTheApp() async throws {
        let store = try await ownStore()
        _ = try await store.importForkBackup(stagedPath: try backup("""
            INSERT INTO logEntry (id, deviceId, item, day, amount, answer, source, createdAt) VALUES
              ('p1', 'noop-log', 'period', '2026-06-10', 1e300, NULL, 'tap', 1), ('p2', 'noop-log', 'period', '2026-06-11', -1e300, NULL, 'tap', 1);
            """), options: options)
        let flow = try await int(store, "SELECT COUNT(*) FROM metricSeries WHERE deviceId = 'noop-cycle' AND key = 'flow'")
        XCTAssertEqual(flow, 0)
        let starts = try await int(store, "SELECT COUNT(*) FROM metricSeries WHERE deviceId = 'noop-cycle' AND key = 'period_start'")
        XCTAssertEqual(starts, 1, "the day itself still counts")
    }

    func testAnotherDeviceGetsItsEntryButNotThePhonesAddress() async throws {
        let store = try await ownStore()
        _ = try await store.importForkBackup(stagedPath: try backup("""
            INSERT INTO pairedDevice SELECT 'polar-1', brand, 'H10', NULL, sourceKind, capabilities, 'active', addedAt, lastSeenAt, 'AA:BB'
              FROM pairedDevice LIMIT 1;
            INSERT INTO hrSample (deviceId, ts, bpm) VALUES ('polar-1', \(base), 60);
            """), options: options)
        let row = try await store.asyncRead { db in
            try Row.fetchOne(db, sql: "SELECT status, peripheralId FROM pairedDevice WHERE id = 'polar-1'")?.description
        }
        XCTAssertEqual(row, "[status:\"paired\" peripheralId:NULL]")
        let pairings = try await int(store, "SELECT COUNT(*) FROM strapPairing WHERE strapId = 'polar-1'")
        XCTAssertEqual(pairings, 0)
    }

    func testAStreamWithALimitOnlyFillsTheRoomLeft() async throws {
        let store = try await ownStore()
        let full = WhoopStore.v18AuxRetentionRows
        try await store.syncWrite { [base] db in
            try db.execute(sql: """
                WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < \(full - 1))
                INSERT INTO v18AuxSample (deviceId, ts, fields) SELECT 'my-whoop', \(base) + 1000 + i, x'00' FROM n
                """)
        }
        let report = try await store.importForkBackup(stagedPath: try backup("""
            INSERT INTO v18AuxSample VALUES ('my-whoop', \(base), x'01'), ('my-whoop', \(base + 1), x'01'), ('my-whoop', \(base + 2), x'01');
            """), options: options)
        XCTAssertEqual(report.added[.rawSamples], 1)
        let newest = try await int(store, "SELECT MAX(ts) FROM v18AuxSample WHERE ts < \(base + 1000)")
        XCTAssertEqual(newest, base + 2)
    }
}
