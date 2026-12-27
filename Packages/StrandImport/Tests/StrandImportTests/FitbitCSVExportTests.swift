import XCTest
import ZIPFoundation
@testable import StrandImport

/// The CSV layout of a Fitbit export, alone and beside the older JSON. Every file here is made up for the test.
final class FitbitCSVExportTests: XCTestCase {

    private let berlin = TimeZone(identifier: "Europe/Berlin")!
    private var made: [URL] = []

    override func tearDown() {
        made.forEach { try? FileManager.default.removeItem(at: $0) }
        made = []
    }

    private func folder(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("fitbit-csv-\(UUID().uuidString)")
        made.append(root)
        for (path, text) in files {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        return root
    }

    private func zip(_ files: [String: String]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fitbit-csv-\(UUID().uuidString).zip")
        made.append(url)
        let archive = try Archive(url: url, accessMode: .create)
        for (path, text) in files.sorted(by: { $0.key < $1.key }) {
            let data = Data(text.utf8)
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate) {
                data.subdata(in: Int($0)..<(Int($0) + $1))
            }
        }
        return url
    }

    private func read(_ files: [String: String], zone: TimeZone? = nil) throws -> WearableImportResult {
        try WearableExportImporter(timeZone: zone ?? berlin).import(from: folder(files))
    }

    private func day(_ result: WearableImportResult, _ key: String) throws -> WearableDailyRow {
        try XCTUnwrap(result.days.first { $0.day == key }, "no row for \(key)")
    }

    private func at(_ iso: String) -> Date {
        Date(timeIntervalSince1970: TimeInterval(ByteFields.epoch(ArraySlice(Array(iso.utf8)))!))
    }

    private let physical = "Takeout/Google Health/Physical Activity_GoogleData/"
    private let global = "Takeout/Google Health/Health Fitness Data_GoogleData/"

    /// One winter day and its night, in every file this reads.
    private var fullExport: [String: String] {
        [
            physical + "steps_2026-01-01.csv":
                "timestamp,steps,data source\n2026-01-09T22:59:00Z,40,Watch\n2026-01-09T23:00:00Z,60,Watch\n2026-01-10T08:00:00Z,100,Watch\n",
            physical + "distance_2026-01-01.csv":
                "timestamp,distance,data source\n2026-01-10T08:00:10Z,30.5,Watch\n2026-01-10T08:00:40Z,40.5,Watch\n",
            physical + "active_energy_burned_2026-01-01.csv":
                "timestamp,calories,data source\n2026-01-10T08:00:00Z,12.25,Watch\n",
            physical + "calories_2026-01-01.csv":
                "timestamp,calories,data source\n2026-01-10T08:00:00Z,14.5,Watch\n",
            physical + "calories_in_heart_rate_zone_2026-01-01.csv":
                "timestamp,heart rate zone type,kcal\n2026-01-10T08:00:00Z,CARDIO,900\n",
            physical + "heart_rate_2026-01-10.csv":
                "timestamp,beats per minute,data source\n2026-01-10T01:00:01Z,50.0,Watch\n2026-01-10T01:00:31Z,60.0,Watch\n"
                + "2026-01-10T17:00:05Z,120.0,Watch\n2026-01-10T17:10:05Z,150.0,Watch\n",
            physical + "daily_resting_heart_rate.csv":
                "timestamp,beats per minute,data source\n2026-01-10T00:00:00Z,57.4,Watch\n",
            physical + "daily_heart_rate_variability.csv":
                "timestamp,average heart rate variability milliseconds,non rem heart rate beats per minute,entropy,"
                + "deep sleep root mean square of successive differences milliseconds,data source\n"
                + "2026-01-10T00:00:00Z,41.5,54.0,2.2,39.0,Watch\n",
            physical + "daily_oxygen_saturation.csv":
                "timestamp,average percentage,lower bound percentage,upper bound percentage,data source\n2026-01-10T00:00:00Z,96.2,93,99,Watch\n",
            physical + "daily_respiratory_rate.csv":
                "timestamp,breaths per minute,data source\n2026-01-10T00:00:00Z,14.8,Watch\n",
            physical + "daily_sleep_temperature_derivations.csv":
                "timestamp,nightly temperature celsius,baseline temperature celsius,data source\n"
                + "2026-01-09T00:00:00Z,33.1,NaN,Watch\n2026-01-10T00:00:00Z,33.9,33.4,Watch\n",
            global + "UserSleeps_2026-01-01.csv":
                "sleep_id,minutes_asleep,minutes_awake,sleep_start,sleep_end\n7,420,30,2026-01-09T22:30:00Z,2026-01-10T06:00:00Z\n",
            global + "UserSleepStages_2026-01-01.csv":
                "sleep_id,sleep_stage_type,sleep_stage_start,sleep_stage_end\n"
                + "7,LIGHT,2026-01-09T22:30:00Z,2026-01-10T00:30:00Z\n7,DEEP,2026-01-10T00:30:00Z,2026-01-10T02:00:00Z\n"
                + "7,REM,2026-01-10T02:00:00Z,2026-01-10T05:30:00Z\n7,AWAKE,2026-01-10T05:30:00Z,2026-01-10T06:00:00Z\n",
            global + "UserSleepScores_2026-01-01.csv":
                "sleep_id,overall_score,resting_heart_rate\n7,82,57\n",
            global + "UserExercises_2026-01-01.csv":
                "exercise_id,exercise_start,exercise_end,activity_name,tracker_total_calories,tracker_avg_heart_rate,"
                + "tracker_peak_heart_rate,tracker_total_distance_mm,tracker_total_steps\n"
                + "1,2026-01-10T17:00:00Z,2026-01-10T17:30:00Z,Outdoor Bike,210,,,9000000,0\n"
                + "2,2026-01-10T18:00:00Z,2026-01-10T18:00:20Z,Walk,1,90,95,1000,12\n",
            global + "UserActivityProbabilities_2026-01-01.csv": "anything,at,all,here\n1,2,3,4\n",
        ]
    }

    func testReadsEveryKindOfData() throws {
        let result = try read(fullExport)
        XCTAssertEqual(result.brand, .fitbit)
        let row = try day(result, "2026-01-10")
        XCTAssertEqual(row.steps, 160, "23:00 UTC is midnight in Berlin in winter")
        XCTAssertEqual(try day(result, "2026-01-09").steps, 40)
        XCTAssertEqual(try XCTUnwrap(row.distanceM), 71, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(row.activeKcal), 12.25, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(row.totalKcal), 14.5, accuracy: 0.01)
        XCTAssertEqual(row.restingHr, 57)
        XCTAssertEqual(row.avgHrvMs, 41.5)
        XCTAssertEqual(row.spo2Pct, 96.2)
        XCTAssertEqual(row.respRateBpm, 14.8)
        XCTAssertEqual(try XCTUnwrap(row.skinTempDevC), 0.5, accuracy: 1e-9)
        XCTAssertNil(try day(result, "2026-01-09").skinTempDevC, "without a baseline there is no deviation")
        XCTAssertEqual([row.minHr, row.avgHr, row.maxHr], [55, 108, 150])
        XCTAssertEqual(row.totalSleepMin, 420)
        XCTAssertEqual([row.deepMin, row.lightMin, row.remMin], [90, 120, 210])
        XCTAssertEqual(row.sleepScore, 82)

        XCTAssertEqual(result.heartRate.map(\.bpm), [55, 120, 150], "one mean per minute")
        let night = try XCTUnwrap(result.sleeps.first)
        XCTAssertEqual(result.sleeps.count, 1)
        XCTAssertEqual(night.start, at("2026-01-09T22:30:00Z"))
        XCTAssertEqual(night.stages.map(\.stage), ["light", "deep", "rem", "wake"])
        XCTAssertEqual(night.avgHrvMs, 41.5)
        XCTAssertEqual(night.lowestHr, 55)

        XCTAssertEqual(result.workouts.count, 1, "twenty seconds are not a workout")
        let ride = try XCTUnwrap(result.workouts.first)
        XCTAssertEqual(ride.activity, "Outdoor Bike")
        XCTAssertEqual(ride.distanceM, 9000)
        XCTAssertEqual([ride.avgHr, ride.maxHr], [135, 150], "what the file left empty comes from the heart rate")
        XCTAssertNil(ride.steps)
        XCTAssertEqual(result.summary.countsByCategory["workouts"], 1)
    }

    func testAZipReadsLikeTheFolder() throws {
        let importer = WearableExportImporter(timeZone: berlin)
        XCTAssertEqual(try importer.import(from: zip(fullExport)), try importer.import(from: folder(fullExport)))
        guard case .wearable(let detected) = try ImportCoordinator(wearable: importer).detectAndImport(from: zip(fullExport)) else {
            return XCTFail("not recognised")
        }
        XCTAssertEqual(detected.brand, .fitbit)
    }

    func testAnyMissingFileLeavesTheRest() throws {
        for missing in fullExport.keys {
            var files = fullExport
            files[missing] = nil
            XCTAssertNoThrow(try read(files), missing)
        }
        let only = try read([physical + "daily_resting_heart_rate.csv": fullExport[physical + "daily_resting_heart_rate.csv"]!])
        XCTAssertEqual(only.days.map(\.restingHr), [57])
    }

    func testStagesWithoutTheNightsFileStillMakeANight() throws {
        let stages = global + "UserSleepStages_2026-01-01.csv"
        let result = try read([stages: fullExport[stages]!])
        XCTAssertEqual(result.sleeps.count, 1)
        XCTAssertEqual(result.sleeps.first?.totalSleepMin, 420)
        XCTAssertEqual(result.sleeps.first?.end, at("2026-01-10T06:00:00Z"))
    }

    /// The clock goes forward on 2026-03-29 and back on 2026-10-25: both days begin and end by the zone's own rules.
    func testDaysFollowDaylightSaving() throws {
        let result = try read([physical + "steps_2026.csv": """
            timestamp,steps,data source
            2026-03-28T22:59:00Z,1,W
            2026-03-28T23:00:00Z,2,W
            2026-03-29T21:59:00Z,4,W
            2026-03-29T22:00:00Z,8,W
            2026-10-24T21:59:00Z,16,W
            2026-10-24T22:00:00Z,32,W
            2026-10-25T22:59:00Z,64,W
            2026-10-25T23:00:00Z,128,W
            """])
        let steps = Dictionary(uniqueKeysWithValues: result.days.map { ($0.day, $0.steps) })
        XCTAssertEqual(steps, ["2026-03-28": 1, "2026-03-29": 6, "2026-03-30": 8,
                               "2026-10-24": 16, "2026-10-25": 96, "2026-10-26": 128])
    }

    func testTheAccountsZoneWinsOverThePhones() throws {
        let files = [
            "Takeout/Google Health/User Profile_GoogleData/user_profile.csv": "display_name,timezone\nTest,Asia/Tokyo\n",
            physical + "steps_2026-01-01.csv": "timestamp,steps,data source\n2026-01-09T15:30:00Z,10,W\n",
        ]
        XCTAssertEqual(try read(files).days.map(\.day), ["2026-01-10"])
    }

    /// Two exports unpacked over each other, and a phone that counted the walk the watch counted too.
    func testOverlapsAndSecondSourcesAreNotAddedUp() throws {
        let result = try read([
            physical + "steps_2026-01-01.csv":
                "timestamp,steps,data source\n2026-01-10T08:00:00Z,100,Watch\n2026-01-10T08:00:00Z,90,Phone\n2026-01-10T08:01:00Z,50,Phone\n",
            physical + "steps_2026-01-01 (1).csv":
                "timestamp,steps,data source\n2026-01-10T08:00:00Z,100,Watch\n2026-01-10T08:02:00Z,7,Watch\n",
            global + "UserSleeps_2026-01-01.csv":
                "sleep_id,minutes_asleep,minutes_awake,sleep_start,sleep_end\n7,200,10,2026-01-09T22:30:00Z,2026-01-10T02:00:00Z\n",
            global + "UserSleeps_2026-01-08.csv":
                "sleep_id,minutes_asleep,minutes_awake,sleep_start,sleep_end\n7,420,30,2026-01-09T22:30:00Z,2026-01-10T06:00:00Z\n",
        ])
        XCTAssertEqual(try day(result, "2026-01-10").steps, 157)
        XCTAssertEqual(result.sleeps.map(\.totalSleepMin), [420])
    }

    func testOldJsonAndNewCsvOfTheSameDaysMakeOneRow() throws {
        var files = fullExport
        files["Takeout/Fitbit/Global Export Data/sleep-2026-01-01.json"] = """
            [{"dateOfSleep":"2026-01-10","startTime":"2026-01-09T23:31:00.000","endTime":"2026-01-10T07:00:30.000",
              "minutesAsleep":418,"minutesAwake":31,"efficiency":93,
              "levels":{"summary":{"deep":{"minutes":80},"light":{"minutes":128},"rem":{"minutes":210},"wake":{"minutes":31}},
                        "data":[{"dateTime":"2026-01-09T23:31:00.000","level":"light","seconds":7200}]}},
             {"dateOfSleep":"2026-01-08","startTime":"2026-01-07T23:00:00.000","endTime":"2026-01-08T07:00:00.000",
              "minutesAsleep":450,"minutesAwake":30,"efficiency":94}]
            """
        files["Takeout/Fitbit/Global Export Data/steps-2026-01-01.json"] =
            #"[{"dateTime":"01/10/26 08:00:00","value":"150"},{"dateTime":"01/08/26 08:00:00","value":"900"}]"#
        files["Takeout/Fitbit/Global Export Data/resting_heart_rate-2026-01-01.json"] =
            #"[{"dateTime":"01/10/26 00:00:00","value":{"date":"01/10/26","value":61.0,"error":3.0}}]"#
        let result = try read(files)
        XCTAssertEqual(result.sleeps.count, 2)
        XCTAssertEqual(result.sleeps.map(\.start), [at("2026-01-07T22:00:00Z"), at("2026-01-09T22:30:00Z")],
                       "the old layout's wall clock is Berlin's")
        XCTAssertEqual(result.days.map(\.day), ["2026-01-08", "2026-01-09", "2026-01-10"])
        let both = try day(result, "2026-01-10")
        XCTAssertEqual([both.steps, both.restingHr], [160, 57], "the larger total, the CSV's measurement")
        XCTAssertEqual(both.totalSleepMin, 420)
        XCTAssertEqual(try day(result, "2026-01-08").steps, 900)
        XCTAssertEqual(try day(result, "2026-01-08").totalSleepMin, 450)
    }

    /// The old layout alone still reads, now with its nights at the wearer's own hours.
    func testTheOldLayoutAloneReadsInTheWearersZone() throws {
        let result = try read(["sleep-2026-07-01.json": #"""
            [{"dateOfSleep":"2026-07-10","startTime":"2026-07-09T23:30:00.000","endTime":"2026-07-10T07:00:00.000","minutesAsleep":400}]
            """#])
        XCTAssertEqual(result.sleeps.map(\.start), [at("2026-07-09T21:30:00Z")])
        XCTAssertEqual(result.days.map(\.day), ["2026-07-10"])
    }

    /// Two unpacked exports in one folder hold the same old file; two files of one export share a day.
    func testTheSameOldFileTwiceCountsItsStepsOnce() throws {
        let file = #"[{"dateTime":"01/10/26 08:00:00","value":"5000"},{"dateTime":"01/10/26 09:00:00","value":"3000"}]"#
        let earlier = #"[{"dateTime":"01/10/26 08:00:00","value":"5000"}]"#
        let split = #"[{"dateTime":"01/10/26 23:00:00","value":"100"}]"#
        let result = try read([
            "one/Fitbit/steps-2026-01-01.json": earlier, "two/Fitbit/steps-2026-01-01.json": file,
            "two/Fitbit/steps-2026-01-10.json": split,
        ])
        XCTAssertEqual(try day(result, "2026-01-10").steps, 8_100)
    }

    /// No source shows a localized export. Where one exists, its files are found by columns or read by position.
    func testRenamedFilesAndTranslatedHeaders() throws {
        let result = try read([
            "Takeout/Fitbit/Schlafphasen.csv": fullExport[global + "UserSleepStages_2026-01-01.csv"]!,
            "Takeout/Fitbit/Ruhepuls.csv": "timestamp,beats per minute,data source\n2026-01-10T00:00:00Z,58,W\n",
            "Takeout/Fitbit/steps_2026-01-01.csv": "\u{FEFF}Zeitstempel;Schritte;Datenquelle\r\n2026-01-10T08:00:00Z;1200;Uhr\r\n",
            "Takeout/Fitbit/Freunde.csv": "name;seit\nA;2020\n",
        ])
        let row = try day(result, "2026-01-10")
        XCTAssertEqual(row.steps, 1200)
        XCTAssertEqual(row.restingHr, 58)
        XCTAssertEqual(result.sleeps.count, 1)
        XCTAssertTrue(result.heartRate.isEmpty, "a daily value is not a reading at midnight")
    }

    func testBrokenRowsAreCountedAndLeftOut() throws {
        let result = try read([
            physical + "heart_rate_2026-01-10.csv":
                "timestamp,beats per minute,data source\n2026-01-10T08:00:00Z,70,W\nyesterday,70,W\n2026-13-40T08:00:00Z,70,W\n"
                + "1999-01-10T08:00:00Z,70,W\n2026-01-10T08:01:00Z,9000,W\n2026-01-10T08:02:00Z,NaN,W\n2026-01-10T08:03",
        ])
        XCTAssertEqual(result.heartRate.map(\.bpm), [70])
        XCTAssertEqual(result.summary.skippedSpans, 4)
    }

    /// The export is not mistaken for Oura's lone heart-rate log, which has nothing to import.
    func testALoneHeartRateFileIsReadAsFitbit() throws {
        let url = try folder(["heart_rate_2026-01-10.csv": fullExport[physical + "heart_rate_2026-01-10.csv"]!])
            .appendingPathComponent("heart_rate_2026-01-10.csv")
        XCTAssertEqual(try WearableExportImporter(timeZone: berlin).import(from: url).heartRate.count, 3)
        XCTAssertFalse(FitbitCSVExport.recognises(["heartrate.csv", "sleep.csv", "readiness.csv"]))
    }

    /// A damaged archive gives nothing at all: rows read before the damage would pass for the whole export.
    func testADamagedZipImportsNothing() throws {
        let url = try zip([physical + "steps_2026-01-01.csv":
            "timestamp,steps,data source\n" + (0..<2000).map { "2026-01-10T08:00:00Z,\($0 * 7919 % 1000),W\n" }.joined()])
        var bytes = try Data(contentsOf: url)
        for index in 400..<460 { bytes[index] ^= 0x5A }
        try bytes.write(to: url)
        XCTAssertThrowsError(try WearableExportImporter(timeZone: berlin).import(from: url)) {
            guard case ImportError.damagedEntry = $0 else { return XCTFail("\($0)") }
        }
    }

    /// A day of readings every second passes through in chunks; what comes out is a day of minutes.
    func testALongLogIsReadAsAStream() throws {
        var text = "timestamp,beats per minute,data source\n"
        for second in 0..<86_400 {
            text += String(format: "2026-01-10T%02d:%02d:%02dZ,%d.0,Watch\n", second / 3600, second / 60 % 60, second % 60, 60 + second / 3600)
        }
        let result = try read([physical + "heart_rate_2026-01-10.csv": text])
        XCTAssertEqual(result.heartRate.count, 1440)
        XCTAssertEqual(result.heartRate.last?.bpm, 83)
    }
}

final class CSVByteStreamTests: XCTestCase {
    private func records(_ text: String, chunk: Int) throws -> [[String]] {
        var out: [[String]] = []
        let stream = CSVByteStream { record in out.append((0..<record.fieldCount).map { record.text($0) }) }
        let data = Data(text.utf8)
        var at = 0
        while at < data.count {
            try stream.feed(data.subdata(in: at..<min(data.count, at + chunk)))
            at += chunk
        }
        try stream.finish()
        return out
    }

    func testEveryChunkSizeGivesTheSameRecords() throws {
        let text = "\u{FEFF}a,b,c\r\n1,\"two, \"\"quoted\"\"\nlines\",3\r\n\r\n,,\n\"\",x,ü"
        let expected = [["a", "b", "c"], ["1", "two, \"quoted\"\nlines", "3"], ["", "", ""], ["", "x", "ü"]]
        for chunk in 1...text.utf8.count { XCTAssertEqual(try records(text, chunk: chunk), expected, "chunk \(chunk)") }
    }

    func testAFileWithoutLineBreaksDoesNotGrowWithoutEnd() throws {
        let stream = CSVByteStream { _ in XCTFail("no record expected") }
        for _ in 0..<4 { try stream.feed(Data(repeating: 65, count: 1 << 20)) }
        try stream.finish()
        XCTAssertEqual(stream.droppedRecords, 1)
    }

    func testInstants() {
        func epoch(_ text: String) -> Int? { ByteFields.epoch(ArraySlice(Array(text.utf8))) }
        XCTAssertEqual(epoch("2024-02-29T12:30:15Z"), 1_709_209_815)
        XCTAssertEqual(epoch("2024-02-29 12:30:15.123"), 1_709_209_815)
        XCTAssertEqual(epoch("2024-02-29T14:30:15+02:00"), 1_709_209_815)
        XCTAssertEqual(epoch("2024-02-29T07:00:15-0530"), 1_709_209_815)
        XCTAssertEqual(epoch("2024-02-29"), 1_709_164_800)
        for bad in ["", "2023-02-29", "2024-02-29T25:00:00Z", "2024-02-29T12:30:15X", "29.02.2024 12:30", "2024-02-29T12:30:15+"] {
            XCTAssertNil(epoch(bad), bad)
        }
    }

    func testNumbers() {
        func number(_ text: String, comma: Bool = false) -> Double? { ByteFields.number(ArraySlice(Array(text.utf8)), decimalComma: comma) }
        XCTAssertEqual(number(" 41.5 "), 41.5)
        XCTAssertEqual(number("-1e3"), -1000)
        XCTAssertEqual(number("1,5", comma: true), 1.5)
        for none in ["", "NaN", "inf", "abc", "."] { XCTAssertNil(number(none), none) }
    }
}
