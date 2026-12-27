import XCTest
import StrandImport
import WhoopStore
@testable import NoopCore
@testable import StrandCore

/// What a wearable export leaves in the store, for one import and for the next. All data is made up.
final class WearableImporterStoreTests: XCTestCase {
    private let lane = "fitbit-import"
    private let day = "2026-01-10"
    private let midnight = 1_768_003_200          // 2026-01-10 00:00 UTC

    private func result(days: [WearableDailyRow] = [], sleeps: [WearableSleepSession] = [],
                        workouts: [WearableWorkout] = [], heartRate: [WearableHeartMinute] = []) -> WearableImportResult {
        WearableImportResult(brand: .fitbit, days: days, sleeps: sleeps, workouts: workouts, heartRate: heartRate,
                             summary: ImportSummary(sourceKind: .fitbitImport, recordCount: 0, earliest: nil, latest: nil,
                                                    countsByCategory: [:]))
    }
    private func date(_ ts: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(ts)) }
    private func night(_ start: Int, _ end: Int) -> WearableSleepSession {
        WearableSleepSession(start: date(start), end: date(end), totalSleepMin: Double(end - start) / 60)
    }

    /// Google splits a large export: one part has the nights, the next the steps of the same days.
    func testASecondPartAddsAndTakesNothingAway() async throws {
        let store = try await WhoopStore.inMemory()
        var first = WearableDailyRow(day: day)
        first.totalSleepMin = 400; first.deepMin = 80; first.restingHr = 55; first.steps = 9000
        var second = WearableDailyRow(day: day)
        second.avgHrvMs = 42; second.steps = 4000; second.distanceM = 3000
        try await WearableImporter.write(result(days: [first]), into: store)
        try await WearableImporter.write(result(days: [second]), into: store)

        let row = try await store.dailyMetrics(deviceId: lane, from: day, to: day).first
        XCTAssertEqual(row?.totalSleepMin, 400)
        XCTAssertEqual(row?.deepMin, 80)
        XCTAssertEqual(row?.restingHr, 55)
        XCTAssertEqual(row?.avgHrv, 42)
        let steps = try await store.metricSeries(deviceId: lane, key: "steps", from: day, to: day)
        XCTAssertEqual(steps.map(\.value), [9000], "an export made during the day does not shrink its total")
        let distance = try await store.metricSeries(deviceId: lane, key: "distance_m", from: day, to: day)
        XCTAssertEqual(distance.map(\.value), [3000])
    }

    private func files(_ rows: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("parts-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in rows { try Data(text.utf8).write(to: folder.appendingPathComponent(name)) }
        return folder
    }

    /// The day, its series and its night after importing `parts` one after the other.
    private func after(_ parts: [[String: String]]) async throws -> [String: Double] {
        let store = try await WhoopStore.inMemory()
        for part in parts { try await WearableImporter.importExport(url: try files(part), into: store) }
        let key = StoreReader.localDayKey(date(midnight + 12 * 3600))
        let row = try await store.dailyMetrics(deviceId: lane, from: key, to: key).first
        var out: [String: Double] = ["total": row?.totalSleepMin ?? -1, "deep": row?.deepMin ?? -1, "rem": row?.remMin ?? -1,
                                     "light": row?.lightMin ?? -1]
        for name in ["sleep_total_min", "sleep_deep_min"] {
            let points = try await store.metricSeries(deviceId: lane, key: name, from: key, to: key)
            out[name] = points.first?.value ?? -1
        }
        return out
    }

    private let nightTimes = ["UserSleeps_2026-01-01.csv": "sleep_id,minutes_asleep,minutes_awake,sleep_start,sleep_end\n"
        + "7,420,30,2026-01-10T04:00:00Z,2026-01-10T11:30:00Z\n"]
    private let nightStages = ["UserSleepStages_2026-01-01.csv": "sleep_id,sleep_stage_id,sleep_stage_type,sleep_stage_start,sleep_stage_end\n"
        + "7,1,LIGHT,2026-01-10T04:00:00Z,2026-01-10T07:00:00Z\n7,2,DEEP,2026-01-10T07:00:00Z,2026-01-10T08:30:00Z\n"
        + "7,3,REM,2026-01-10T08:30:00Z,2026-01-10T11:00:00Z\n7,4,AWAKE,2026-01-10T11:00:00Z,2026-01-10T11:30:00Z\n"]
    /// Ends on the same local day as the night in every zone from New York to Berlin.
    private let nap = ["UserSleeps_2026-01-02.csv": "sleep_id,minutes_asleep,minutes_awake,sleep_start,sleep_end\n"
        + "8,55,5,2026-01-10T14:00:00Z,2026-01-10T15:00:00Z\n"]

    /// Google splits a night's times and its stages over two archives. Whichever comes first, the stages stay.
    func testAPartWithoutStagesNeverEmptiesThem() async throws {
        let both = nightTimes.merging(nightStages) { a, _ in a }
        for parts in [[both, nightTimes], [nightTimes, both], [nightTimes, nightStages], [nightStages, nightTimes]] {
            let day = try await after(parts)
            XCTAssertEqual(day["deep"], 90, "\(parts.map(\.keys))")
            XCTAssertEqual(day["rem"], 150)
            XCTAssertEqual(day["total"], 420)
            XCTAssertEqual(day["sleep_deep_min"], 90)
            XCTAssertEqual(day["sleep_total_min"], 420)
        }
    }

    func testANapInAnotherFileNeverReplacesTheNight() async throws {
        let both = nightTimes.merging(nightStages) { a, _ in a }
        for night in [nightTimes, both] {
            for parts in [[night, nap], [nap, night], [night, nap, nap]] {
                let day = try await after(parts)
                XCTAssertEqual(day["total"], 420, "\(parts.map(\.keys))")
                XCTAssertEqual(day["sleep_total_min"], 420)
                XCTAssertEqual(day["deep"], night.count == 2 ? 90 : -1)
            }
        }
    }

    /// Without the times of the two sleeps only their length and their stages can say which one is the night.
    func testTheChoiceWithoutTimes() {
        func stored(_ total: Double, _ deep: Double?) -> DailyMetric {
            DailyMetric(day: day, totalSleepMin: total, efficiency: nil, deepMin: deep, remMin: nil, lightMin: nil, disturbances: nil,
                        restingHr: nil, avgHrv: nil, recovery: nil, strain: nil, exerciseCount: nil)
        }
        func file(_ total: Double?, _ deep: Double?) -> WearableDailyRow {
            var row = WearableDailyRow(day: day); row.totalSleepMin = total; row.deepMin = deep; return row
        }
        XCTAssertEqual(WearableImporter.nightChoice(stored: stored(400, 80), file: file(410, nil), sameSleep: nil), .stored)
        XCTAssertEqual(WearableImporter.nightChoice(stored: stored(400, nil), file: file(60, 10), sameSleep: nil), .stored)
        XCTAssertEqual(WearableImporter.nightChoice(stored: stored(400, 80), file: file(390, 75), sameSleep: true), .file, "a corrected export")
        XCTAssertEqual(WearableImporter.nightChoice(stored: stored(400, 80), file: file(nil, nil), sameSleep: nil), .stored)
    }

    func testANightIsStoredOnceWhateverLayoutItCameFrom() async throws {
        let store = try await WhoopStore.inMemory()
        let start = midnight - 3600, end = midnight + 6 * 3600
        try await WearableImporter.write(result(sleeps: [night(start, end)]), into: store)
        try await WearableImporter.write(result(sleeps: [night(start + 60, end + 30), night(end + 6 * 3600, end + 7 * 3600)]), into: store)
        let nights = try await store.sleepSessions(deviceId: lane, from: 0, to: .max, limit: 100)
        XCTAssertEqual(nights.map(\.startTs), [start, end + 6 * 3600], "the same night once, and the nap")
    }

    func testWorkoutsJoinTheImportedFilesAndNeverReplaceOne() async throws {
        let store = try await WhoopStore.inMemory()
        let file = WorkoutRow(startTs: midnight, endTs: midnight + 1800, sport: "Running", source: "activity-file",
                              durationS: 1800, energyKcal: 300, avgHr: 140, maxHr: 170, strain: nil, distanceM: 5000,
                              zonesJSON: nil, notes: "from a file", steps: nil)
        try await store.upsertWorkouts([file], deviceId: "activity-file")
        let run = WearableWorkout(start: date(midnight), end: date(midnight + 1800), activity: "Run", energyKcal: 1)
        let ride = WearableWorkout(start: date(midnight + 7200), end: date(midnight + 9000), activity: "Outdoor Bike", steps: 5)
        for _ in 0..<2 { try await WearableImporter.write(result(workouts: [run, ride]), into: store) }

        let rows = try await store.workouts(deviceId: "activity-file", from: 0, to: .max, limit: 100).sorted { $0.startTs < $1.startTs }
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first, file)
        XCTAssertEqual(rows.last?.sport, "Cycling")
        XCTAssertEqual(WorkoutSource.classify(rows.last?.source ?? ""), .activityFile)
        XCTAssertEqual(WorkoutSource.removableImport(rows.last?.source ?? ""), "activity-file")
        let total = try await store.dailyMetrics(deviceId: "activity-file", from: day, to: day)
        XCTAssertTrue(total.isEmpty, "the export states the day's steps itself")
    }

    func testHeartRateIsStoredOncePerMinute() async throws {
        let store = try await WhoopStore.inMemory()
        let minutes = (0..<3).map { WearableHeartMinute(ts: midnight + $0 * 60, bpm: 60 + $0) }
        for _ in 0..<2 { try await WearableImporter.write(result(heartRate: minutes), into: store) }
        let rows = try await store.hrSamples(deviceId: lane, from: 0, to: .max, limit: 100)
        XCTAssertEqual(rows.map(\.bpm), [60, 61, 62])
    }

    /// The way Android asks for it: a folder of CSV files in, the counts out.
    func testTheCoreImportReadsTheNewLayout() async throws {
        let store = try await WhoopStore.inMemory()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wearable-\(UUID().uuidString)/Fitbit")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        try Data("timestamp,beats per minute,data source\n2026-01-10T00:00:00Z,58,W\n".utf8)
            .write(to: folder.appendingPathComponent("daily_resting_heart_rate.csv"))
        let answer = await CoreImport.run(kind: "wearable", path: folder.deletingLastPathComponent().path, deviceId: "x", store: store)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
        XCTAssertEqual((json["counts"] as? [String: Int])?["days"], 1)
        let row = try await store.dailyMetrics(deviceId: lane, from: day, to: day).first
        XCTAssertEqual(row?.restingHr, 58)
    }
}
