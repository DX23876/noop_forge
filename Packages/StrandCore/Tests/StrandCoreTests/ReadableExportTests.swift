import XCTest
import GRDB
import ZIPFoundation
import WhoopStore
@testable import StrandCore

/// "Export everything" (package E, 2026-12-17): the store becomes one readable CSV per family with local times beside
/// stored ones, the raw streams only when asked, a README naming every file, and one ZIP that opens into one folder.
final class ReadableExportTests: XCTestCase {

    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("readable-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func store() throws -> DatabaseQueue {
        let db = try DatabaseQueue()
        try db.write { db in
            try db.execute(sql: """
                CREATE TABLE dailyMetric (deviceId TEXT, day TEXT, recovery REAL, spo2Red INTEGER);
                INSERT INTO dailyMetric VALUES ('my-whoop-noop', '2026-12-16', 71.0, 5), ('apple-health', '2026-12-16', NULL, NULL);
                CREATE TABLE sleepSession (deviceId TEXT, startTs INTEGER, endTs INTEGER, stagesJSON TEXT, motionJSON TEXT);
                INSERT INTO sleepSession VALUES ('my-whoop-noop', 1766000000, 1766028800,
                  '[{"start":1766000000,"end":1766003600,"stage":"light"},{"start":1766003600,"end":1766005400,"stage":"deep"}]', 'xx');
                CREATE TABLE hrSample (deviceId TEXT, ts INTEGER, bpm INTEGER);
                INSERT INTO hrSample VALUES ('my-whoop', 1766000000, 50), ('my-whoop', 1766000060, 70), ('my-whoop', 1766003700, 60);
                CREATE TABLE journal (deviceId TEXT, day TEXT, question TEXT, answeredYes INTEGER, notes TEXT);
                INSERT INTO journal VALUES ('my-whoop', '2026-12-16', 'Had "coffee", late', 1, 'line one
                line two');
                """)
        }
        return db
    }

    private func read(_ name: String, in folder: URL) throws -> [String] {
        try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    }

    func testWritesOneReadableFilePerFamilyWithLocalTimes() async throws {
        let folder = dir.appendingPathComponent("NOOP-export")
        let options = ReadableExport.Options(includeRaw: false, timeZone: TimeZone(identifier: "UTC")!,
                                             exportedAt: Date(timeIntervalSince1970: 1_766_000_000), appVersion: "13.2")
        let summary = try await ReadableExport.writeFolder(reader: try store(), to: folder, options: options,
                                                           extras: [.init(kind: .goals, data: Data("{}".utf8))])
        // Only tables the store has, in the README's order, then the extras.
        XCTAssertEqual(summary.files.map { $0.name },
                       ["daily_scores.csv", "sleep.csv", "heart_rate_hourly.csv", "journal.csv", "goals.json"])

        let daily = try read("daily_scores.csv", in: folder)
        XCTAssertEqual(daily.first, "deviceId,day,recovery", "the raw optical columns are left out")
        XCTAssertEqual(daily.count, 3)
        XCTAssertTrue(daily.contains("my-whoop-noop,2026-12-16,71"))

        let sleep = try read("sleep.csv", in: folder)
        XCTAssertEqual(sleep.first,
                       "deviceId,startTs,startTs_local,endTs,endTs_local,stagesJSON,awake_min,light_min,deep_min,rem_min")
        XCTAssertTrue(sleep[1].contains("1766000000,2025-12-17 19:33:20"))
        XCTAssertTrue(sleep[1].hasSuffix(",0.0,60.0,30.0,0.0"))

        let hourly = try read("heart_rate_hourly.csv", in: folder)
        XCTAssertEqual(hourly.first, "deviceId,hourTs,hourTs_local,minBpm,avgBpm,maxBpm,readings")
        XCTAssertEqual(hourly.count, 3, "two hours")
        XCTAssertTrue(hourly[1].hasSuffix(",50,60,70,2"))

        let journal = try String(contentsOf: folder.appendingPathComponent("journal.csv"), encoding: .utf8)
        XCTAssertTrue(journal.contains("\"Had \"\"coffee\"\", late\""), "quotes doubled, field quoted")

        let readme = try String(contentsOf: folder.appendingPathComponent("README.txt"), encoding: .utf8)
        for name in summary.files.map({ $0.name }) { XCTAssertTrue(readme.contains(name), name) }
        XCTAssertTrue(readme.contains("Include raw strap data"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("raw").path))
    }

    func testRawStreamsOnlyWhenAskedAndTheEstimateCountsThem() async throws {
        let db = try store()
        let estimate = try await ReadableExport.rawEstimate(reader: db)
        XCTAssertEqual(estimate.rows, 3)
        XCTAssertGreaterThan(estimate.csvBytes, estimate.zippedBytes)

        let folder = dir.appendingPathComponent("NOOP-export")
        _ = try await ReadableExport.writeFolder(reader: db, to: folder,
                                                 options: .init(includeRaw: true, appVersion: "13.2"), extras: [])
        XCTAssertEqual(try read("raw/heart_rate.csv", in: folder).count, 4)
    }

    func testTheZipOpensIntoOneFolder() async throws {
        let folder = dir.appendingPathComponent("NOOP-export-2026-12-17")
        _ = try await ReadableExport.writeFolder(reader: try store(), to: folder,
                                                 options: .init(includeRaw: false, appVersion: "13.2"), extras: [])
        let zip = dir.appendingPathComponent("out.zip")
        try ReadableExport.zip(folder: folder, to: zip)
        let archive = try Archive(url: zip, accessMode: .read)
        let paths = archive.map(\.path)
        XCTAssertTrue(paths.contains("NOOP-export-2026-12-17/README.txt"))
        XCTAssertTrue(paths.allSatisfy { $0.hasPrefix("NOOP-export-2026-12-17/") })
    }

    func testEveryFileReadsTheRealStoreAndTheWearersRecordsAreIn() async throws {
        // Review 2026-12-18 #16: the export left out Forge workouts and sets, the gym and Hevy tables, fasts,
        // recipes, saved meals and session ratings. Every query must run against the migrated store as it is.
        let store = try await WhoopStore.inMemory()
        let tables = try await store.registryWriter.read { db in try ReadableExport.tableNames(db) }
        for spec in ReadableExport.readableFiles {
            XCTAssertTrue(tables.contains(spec.table), "\(spec.name): no table \(spec.table)")
        }
        for table in ["trainingWorkoutNative", "trainingWorkoutExercise", "trainingWorkoutSet", "trainingSessionRating",
                      "liftSession", "liftSet", "hevyWorkout", "hevyExercise", "hevySet", "fastingWindow",
                      "foodRecipe", "foodRecipeItem", "foodMeal", "foodMealItem", "soberHabit", "soberStretch", "soberEntry",
                      "medication", "medicationDose", "medal", "quest", "mealPlanItem", "mealPlanExclusion", "mealPlanTick",
                       "foodPlan", "supplement", "supplementIntake", "dayPlan", "dayPlanTick", "quickSet"] {
            XCTAssertTrue(ReadableExport.readableFiles.contains { $0.table == table }, table)
        }
        XCTAssertFalse(ReadableExport.readableFiles.contains { $0.table.lowercased().contains("intervals") },
                       "the intervals.icu link holds a key and stays out")

        try await store.registryWriter.write { db in
            try db.execute(sql: """
                INSERT INTO fastingWindow (id, startTs, endTs, targetMinutes, mealAt, endAsked, createdTs)
                VALUES ('f1', 1766000000, 1766057600, 960, NULL, 1, 1766000000)
                """)
        }
        let folder = dir.appendingPathComponent("NOOP-export")
        let options = ReadableExport.Options(includeRaw: true, timeZone: TimeZone(identifier: "UTC")!,
                                             exportedAt: Date(timeIntervalSince1970: 1_766_000_000), appVersion: "13.2")
        let summary = try await ReadableExport.writeFolder(store: store, to: folder, options: options, extras: [])
        let names = summary.files.map { $0.name }
        for name in ["training_workouts.csv", "training_sets.csv", "gym_sets.csv", "hevy_sets.csv", "fasting.csv",
                     "food_recipes.csv", "food_meal_items.csv", "session_ratings.csv"] {
            XCTAssertTrue(names.contains(name), name)
        }
        let fasting = try read("fasting.csv", in: folder)
        XCTAssertEqual(fasting.first,
                       "id,startTs,startTs_local,endTs,endTs_local,targetMinutes,mealAt,mealAt_local,createdTs,createdTs_local")
        XCTAssertEqual(fasting.count, 2)
        XCTAssertTrue(fasting[1].hasPrefix("f1,1766000000,2025-12-17 19:33:20,1766057600,"))
        XCTAssertEqual(try read("training_sets.csv", in: folder).first?.hasPrefix("workoutId,exerciseIdx,exerciseName,id,"),
                       true)
        let readme = try String(contentsOf: folder.appendingPathComponent("README.txt"), encoding: .utf8)
        for name in names { XCTAssertTrue(readme.contains(name), name) }
    }

    private func privateStore() async throws -> WhoopStore {
        let store = try await WhoopStore.inMemory()
        try await store.registryWriter.write { db in
            try db.execute(sql: """
                INSERT INTO soberHabit (id, kind, customName, goal, createdTs, endedTs) VALUES ('h', 'custom', 'Chips', 'quit', 1766000000, 1766057600)
                """)
            try db.execute(sql: """
                INSERT INTO journalEvent (id, behaviourId, day, answer, source, createdTs, updatedTs) VALUES
                  ('mine', 'tea', '2025-12-17', 1, 'manual', 1766000000, 1766000000),
                  ('medication:m|2025-12-17|480', 'pain_relief', '2025-12-17', 1, 'medication-plan', 1766000000, 1766000000)
                """)
        }
        try await store.saveMedication(Medication(id: "m", name: "Ibu", times: [480], weekdays: [1], startDay: "2025-12-01", createdTs: 1))
        try await store.saveMedicationDoses([MedicationDose(medicationId: "m", day: "2025-12-17", minute: 480, state: "taken", answeredTs: 1766000000)])
        return store
    }

    func testTheSoberCounterAndTheMedicationListAreOnlyInWhenAskedFor() async throws {
        let store = try await privateStore()
        let personal = ["sober_habits.csv", "sober_stretches.csv", "sober_entries.csv", "medications.csv", "medication_doses.csv"]
        let plain = dir.appendingPathComponent("plain")
        let summary = try await ReadableExport.writeFolder(store: store, to: plain, options: .init(includeRaw: true, appVersion: "1"), extras: [])
        for name in personal {
            XCTAssertFalse(summary.files.contains { $0.name == name }, name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: plain.appendingPathComponent(name).path), name)
        }
        let journal = try read("journal_entries.csv", in: plain)
        XCTAssertEqual(journal.count, 2, "a tick in the medication list is not an entry of the journal file either")
        XCTAssertTrue(journal[1].hasPrefix("mine,"))
        for file in try FileManager.default.contentsOfDirectory(at: plain, includingPropertiesForKeys: nil) where file.pathExtension == "csv" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in ["Chips", "Ibu", "medication:"] { XCTAssertFalse(text.contains(word), "\(file.lastPathComponent) holds \(word)") }
        }
        let readme = try String(contentsOf: plain.appendingPathComponent("README.txt"), encoding: .utf8)
        XCTAssertTrue(readme.contains("The sober counter is not in this export"))
        XCTAssertTrue(readme.contains("The medication list and its ticks are not in this export"))

        let sober = dir.appendingPathComponent("sober")
        _ = try await ReadableExport.writeFolder(store: store, to: sober, options: .init(includeRaw: false, includeSober: true, appVersion: "1"), extras: [])
        XCTAssertEqual(try read("sober_habits.csv", in: sober).count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sober.appendingPathComponent("medications.csv").path), "one yes is not the other")

        let medications = dir.appendingPathComponent("medications")
        _ = try await ReadableExport.writeFolder(store: store, to: medications, options: .init(includeRaw: false, includeMedications: true, appVersion: "1"), extras: [])
        XCTAssertEqual(try read("medications.csv", in: medications).count, 2)
        XCTAssertEqual(try read("journal_entries.csv", in: medications).count, 3)
        XCTAssertFalse(FileManager.default.fileExists(atPath: medications.appendingPathComponent("sober_habits.csv").path))
    }

    /// The README promises a readable time beside every stored one, so a time column nobody listed breaks that promise.
    func testEveryStoredTimeHasALocalOneBesideIt() async throws {
        let store = try await privateStore()
        let folder = dir.appendingPathComponent("times")
        _ = try await ReadableExport.writeFolder(store: store, to: folder, options: .init(includeRaw: true, includeSober: true, includeMedications: true, appVersion: "1"), extras: [])
        for spec in ReadableExport.readableFiles + ReadableExport.rawFiles {
            let header = try XCTUnwrap(read(spec.name, in: folder).first).split(separator: ",").map(String.init)
            for column in header where column == "ts" || column.hasSuffix("Ts") {
                XCTAssertTrue(header.contains(column + "_local"), "\(spec.name): \(column)")
            }
        }
        XCTAssertTrue(try read("sober_habits.csv", in: folder)[1].contains("1766057600,2025-12-1"))
    }

    /// What was deleted is bookkeeping in the wearer's own words and belongs in no file.
    func testDeletedEntriesAreInNoFile() {
        XCTAssertFalse(ReadableExport.readableFiles.contains { $0.sql.contains("removedEntry") })
    }

    func testAnImportedNightsAwakeMinutesCount() {
        // Review 2026-12-18 #21: Oura and other imports write "awake", the stager "wake"; both are wake.
        let json = """
            [{"start":0,"end":600,"stage":"awake"},{"start":600,"end":1800,"stage":"Light"},\
            {"start":1800,"end":2400,"stage":"wake"},{"start":2400,"end":3000,"stage":"REM"}]
            """
        XCTAssertEqual(ReadableExport.stageMinutes(json), ["20.0", "20.0", "0.0", "10.0"])
    }

    func testFieldsStayLocaleFree() {
        XCTAssertEqual(ReadableExport.field(DatabaseValue(value: 72.0)!), "72")
        XCTAssertEqual(ReadableExport.field(DatabaseValue(value: 0.5)!), "0.5")
        XCTAssertEqual(ReadableExport.field(.null), "")
        XCTAssertEqual(ReadableExport.escape("a,b"), "\"a,b\"")
        XCTAssertEqual(ReadableExport.stageMinutes(nil), ["", "", "", ""])
        XCTAssertEqual(ReadableExport.archiveName(dayKey: "2026-12-17"), "NOOP-export-2026-12-17.zip")
    }
}
