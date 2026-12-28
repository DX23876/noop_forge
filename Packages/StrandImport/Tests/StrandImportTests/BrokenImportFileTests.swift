import XCTest
@testable import StrandImport

/// Files as they arrive after a cut download, a bad export or an app that writes nonsense: every reader answers or refuses.
final class BrokenImportFileTests: XCTestCase {
    private let rounds = ProcessInfo.processInfo.environment["BROKEN_TEXT_ROUNDS"].flatMap(Int.init) ?? 400

    private static let route = (0..<30).map { RoutePoint(lat: 48.1 + Double($0) * 0.0004, lon: 11.5 + Double($0) * 0.0003) }
    private static func made(_ format: RouteExporter.Format) -> Data {
        RouteExporter.render(format, route: route, startTs: 1_790_000_000, endTs: 1_790_001_800, sport: "running", distanceM: 5_000, energyKcal: 300, avgHr: 140,
                             maxHr: 171, elevations: (0..<30).map { 500 + Double($0) })
    }
    private static let tcx = Data("""
    <?xml version="1.0"?><TrainingCenterDatabase><Activities><Activity Sport="Running"><Id>2026-10-01T08:00:00Z</Id><Lap StartTime="2026-10-01T08:00:00Z"><TotalTimeSeconds>1800</TotalTimeSeconds><DistanceMeters>5000</DistanceMeters><Calories>300</Calories><AverageHeartRateBpm><Value>140</Value></AverageHeartRateBpm><MaximumHeartRateBpm><Value>171</Value></MaximumHeartRateBpm><Track><Trackpoint><Time>2026-10-01T08:00:00Z</Time><Position><LatitudeDegrees>48.1</LatitudeDegrees><LongitudeDegrees>11.5</LongitudeDegrees></Position><AltitudeMeters>500</AltitudeMeters><DistanceMeters>0</DistanceMeters><HeartRateBpm><Value>120</Value></HeartRateBpm></Trackpoint><Trackpoint><Time>2026-10-01T08:30:00Z</Time><Position><LatitudeDegrees>48.2</LatitudeDegrees><LongitudeDegrees>11.6</LongitudeDegrees></Position><HeartRateBpm><Value>150</Value></HeartRateBpm></Trackpoint></Track></Lap></Activity></Activities></TrainingCenterDatabase>
    """.utf8)

    func testAnyActivityFileGetsAnAnswer() {
        var damage = Damage(11)
        let files = [("a.fit", Self.made(.fit)), ("a.gpx", Self.made(.gpx)), ("a.tcx", Self.tcx)]
        for (name, data) in files { XCTAssertNotNil(ActivityFileImporter.parse(data: data, filename: name).activity, name) }
        for i in 0..<rounds {
            let (name, data) = files[i % files.count]
            let broken = name == "a.fit" ? damage.bytes(data) : damage.text(data)
            _ = ActivityFileImporter.parse(data: broken, filename: name)
            _ = CourseFile.read(broken)
            _ = FitWorkoutFile.read(broken)
        }
    }

    func testAnyTableGetsAnAnswer() {
        var damage = Damage(12)
        let hevy = Data("""
        title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe
        "Push","28 Oct 2026, 17:20","28 Oct 2026, 18:10","","Bench Press (Barbell)",,"",0,"normal",80,8,,,8.5
        "Push","28 Oct 2026, 17:20","28 Oct 2026, 18:10","","Plank",,"",1,"warmup",,,,60,
        """.utf8)
        let food = Data("Date,Meal,Food,Calories,Protein (g),Carbs (g),Fat (g)\n2026-10-28,Lunch,Rice,350,7,77,1\n28/10/2026,Dinner,\"Salmon, 200 g\",412,40,0,27\n".utf8)
        let lab = Data("date,marker,value,unit,reference\n2026-10-01,Ferritin,85,ng/ml,30-400\n01.10.2026,LDL,\"3,1\",mmol/l,<3.0\n".utf8)
        let program = Fixtures.data("lift_program_filled.csv"), sheet = Fixtures.data("lift_program_filled.xlsx")
        for i in 0..<rounds {
            let a = damage.text(hevy); _ = LiftingImporter.parse(data: a)
            let b = damage.text(food); _ = NutritionCsvImporter.parse(data: b)
            let c = damage.text(lab); _ = LabMarkerCsvImport.parse(data: c); _ = WhoopBiomarkerExportParser.parse(data: c)
            guard i % 8 == 0 else { continue }
            _ = try? LiftProgramSheetImporter.parse(data: damage.text(program))
            _ = try? LiftProgramSheetImporter.parse(data: damage.bytes(sheet))
        }
    }

    func testAnyWearableExportGetsAnAnswer() {
        var damage = Damage(13)
        let oura = ["sleep.json": Data(#"{"sleep":[{"id":"a","day":"2026-10-01","bedtime_start":"2026-09-30T23:00:00+02:00","bedtime_end":"2026-10-01T07:00:00+02:00","total_sleep_duration":26000,"deep_sleep_duration":5000,"rem_sleep_duration":6000,"light_sleep_duration":15000,"average_hrv":52,"lowest_heart_rate":48,"average_breath":14.2,"sleep_phase_5_min":"4432211"}],"daily_readiness":[{"day":"2026-10-01","score":81,"temperature_deviation":0.2}],"daily_activity":[{"day":"2026-10-01","steps":9000,"active_calories":420}]}"#.utf8)]
        let fitbit = ["sleep-2026-10-01.json": Data(#"[{"logId":1,"dateOfSleep":"2026-10-01","startTime":"2026-09-30T23:00:00.000","endTime":"2026-10-01T07:00:00.000","duration":28800000,"minutesAsleep":430,"levels":{"summary":{"deep":{"minutes":80},"rem":{"minutes":90},"light":{"minutes":260}},"data":[{"dateTime":"2026-09-30T23:00:00.000","level":"light","seconds":1800}]}}]"#.utf8),
                      "steps-2026-10-01.json": Data(#"[{"dateTime":"10/01/26 08:00:00","value":"120"}]"#.utf8),
                      "resting_heart_rate-2026-01-01.json": Data(#"[{"dateTime":"10/01/26 00:00:00","value":{"date":"10/01/26","value":52.1,"error":6.7}}]"#.utf8)]
        let garmin = ["DI_CONNECT/DI-Connect-Wellness/2026-10-01_sleepData.json": Data(#"[{"calendarDate":"2026-10-01","sleepStartTimestampGMT":"2026-09-30T21:00:00.0","sleepEndTimestampGMT":"2026-10-01T05:00:00.0","deepSleepSeconds":5000,"lightSleepSeconds":15000,"remSleepSeconds":6000,"awakeSleepSeconds":900}]"#.utf8),
                      "DI_CONNECT/DI-Connect-Aggregator/UDSFile_2026-10-01.json": Data(#"[{"calendarDate":"2026-10-01","totalSteps":9000,"restingHeartRate":50,"activeKilocalories":400}]"#.utf8)]
        let samples: [(WearableBrand, [String: Data])] = [(.oura, oura), (.fitbit, fitbit), (.garmin, garmin)]
        for i in 0..<rounds {
            let (brand, files) = samples[i % samples.count]
            var broken: [String: Data] = [:]
            for name in files.keys.sorted() { broken[name] = damage.text(files[name]!) }
            _ = WearableExportImporter.parse(brand: brand, files: broken)
        }
    }

    func testAnyServiceAnswerGetsAnAnswer() {
        var damage = Damage(14)
        let hevy = Data(#"{"page":1,"page_count":2,"events":[{"type":"updated","workout":{"id":"w","title":"Push","start_time":"2026-10-28T17:20:00Z","end_time":"2026-10-28T18:10:00Z","exercises":[{"index":0,"title":"Bench Press","exercise_template_id":"T","sets":[{"index":0,"type":"normal","weight_kg":80,"reps":8,"rpe":8.5,"duration_seconds":null}]}]}}],"workout_count":12}"#.utf8)
        let intervals = Data(#"[{"id":"i1","uid":"u","start_date_local":"2026-10-28T17:20:00","type":"Run","name":"Easy","moving_time":1800,"elapsed_time":1900,"distance":5000.5,"icu_training_load":40,"average_heartrate":140,"category":"WORKOUT"}]"#.utf8)
        for _ in 0..<rounds {
            let a = damage.text(hevy)
            _ = HevyAPI.parseWorkoutEvents(data: a); _ = HevyAPI.parseExerciseTemplates(data: a); _ = HevyAPI.parseBodyMeasurements(data: a)
            _ = HevyAPI.parseWorkoutCount(data: a); _ = HevyAPI.parsePagination(data: a); _ = LiftingImporter.parseHevyAPI(data: a)
            let b = damage.text(intervals)
            _ = try? IntervalsICUActivities.parseList(b); _ = try? IntervalsICUEvents.parse(b)
        }
    }
}

/// Damage as it happens to files: cut short, bytes flipped, pieces repeated, numbers replaced by absurd ones.
private struct Damage {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    private mutating func next(_ below: Int) -> Int {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(max(1, below)))
    }

    private static let absurd = ["99999999999999999999", "9223372036854775807", "-9223372036854775808", "1e400", "1e19", "-1", "0", "NaN", "null", "\"\"", "[]", "{}", "true", "0.0000001",
                                 "2026-13-45", "0000-00-00", "\u{0663}", "\u{1F4AA}\u{0301}", "-", ";", ",", "\n", "\r"]

    mutating func bytes(_ data: Data) -> Data {
        var out = [UInt8](data)
        for _ in 0...next(5) where !out.isEmpty {
            let at = next(out.count)
            switch next(5) {
            case 0: out.removeSubrange(at...)
            case 1: out.insert(contentsOf: out[at..<min(out.count, at + 1 + next(40))], at: at)
            case 2: out.removeSubrange(at..<min(out.count, at + 1 + next(8)))
            default: out[at] = [0, 0xFF, 0x7F, 0x80, UInt8(next(256))][next(5)]
            }
        }
        return Data(out)
    }

    /// A number in the text becomes an absurd one, or the text is damaged like any file.
    mutating func text(_ data: Data) -> Data {
        var out = [UInt8](data)
        for _ in 0...next(3) where !out.isEmpty {
            var at = next(out.count)
            while at < out.count, !(0x30...0x39).contains(out[at]) { at += 1 }
            guard at < out.count else { continue }
            var end = at
            while end < out.count, (0x30...0x39).contains(out[end]) || out[end] == 0x2E { end += 1 }
            out.replaceSubrange(at..<end, with: Array(Self.absurd[next(Self.absurd.count)].utf8))
        }
        return next(3) == 0 ? bytes(Data(out)) : Data(out)
    }
}
