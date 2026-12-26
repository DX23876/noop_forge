import StrandAnalytics
import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

/// Forecast, fitness, cadence and routes over a real store, and the race page that shares the forecast's basis.
final class RunningBookTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    /// 2026-12-20 12:00 UTC.
    private let now = 1_797_768_000

    /// A run `back` days ago; with `pulse` as a recording with kilometres, heights and pulse.
    @discardableResult
    private func run(_ back: Int, km: Double, mps: Double, avgHr: Int? = nil, pulse: Int? = nil, cadence: Double? = nil, store: WhoopStore) async throws -> WorkoutKey {
        let start = now - back * 86_400 - 7_200, seconds = Int(km * 1_000 / mps)
        let row = WorkoutRow(startTs: start, endTs: start + seconds, sport: "Running", source: "manual", durationS: Double(seconds),
                             energyKcal: nil, avgHr: avgHr ?? pulse, maxHr: nil, strain: nil, distanceM: km * 1_000, zonesJSON: nil, notes: nil, steps: nil)
        let key = WorkoutKey(deviceId: "strap", startTs: start, sport: "Running")
        if let pulse {
            var t = WorkoutRecordingTimeline(splitLengthM: 1_000)
            t.startUnixSeconds = Double(start); t.endUnixSeconds = Double(start + seconds)
            t.recordElevation(gainM: 0, lossM: 0)
            for s in stride(from: 0, through: seconds, by: 5) {
                t.recordHeartRate(pulse + s / 5 % 3 - 1, at: Double(s))
                t.recordDistance(Double(s) * mps, at: Double(s), segment: 0)
            }
            XCTAssertNotNil(t.splits.first?.ascentM)
            struct Envelope: Encodable { let timeline: WorkoutRecordingTimeline }
            try await store.saveWorkoutRecording(row, deviceId: "strap", payloadJSON: String(decoding: try JSONEncoder().encode([Envelope(timeline: t)]), as: UTF8.self))
        } else { try await store.upsertWorkouts([row], deviceId: "strap") }
        if let cadence {
            try await store.saveSessionSeries([SessionSeries(kind: .cadence, source: .file, grid: SecondGrid(firstTs: start, values: Array(repeating: cadence, count: seconds)))], for: key)
        }
        return key
    }

    private var profile: AthleteProfile {
        var p = AthleteProfile(computedFor: "2026-12-20")
        p.maxHeartRate = StudioEstimate(value: 190, basis: .personal); p.restingHeartRate = StudioEstimate(value: 55, basis: .personal)
        return p
    }

    func testTheForecastRestsOnRunsAndTheRacePageOnTheSame() async throws {
        let store = try await WhoopStore.inMemory()
        let nothing = await RunningBook.outlook(store: store, profile: profile, race: nil, stopped: false, now: now, timeZone: utc)
        XCTAssertEqual(nothing, .nothing)
        try await run(5, km: 8, mps: 3.2, avgHr: 172, store: store)
        try await run(9, km: 5, mps: 2.5, avgHr: 130, store: store)
        try await run(400, km: 10, mps: 5, avgHr: 180, store: store)
        guard case .rows(let rows, let basis, let longest) = await RunningBook.outlook(store: store, profile: profile, race: nil, stopped: false, now: now, timeZone: utc) else { return XCTFail() }
        XCTAssertEqual(longest, 8_000)
        XCTAssertEqual(rows.map(\.distanceM.rounded), [5_000, 10_000, 21_098, 42_195])
        guard case .shown(_, let s) = basis else { return XCTFail("\(basis)") }
        XCTAssertEqual(s.distanceM, 8_000); XCTAssertEqual(s.hard, true)
        let ten = try XCTUnwrap(rows[1].time)
        XCTAssertGreaterThan(ten.valueS, 10_000 / 3.2); XCTAssertLessThan(ten.valueS, 10_000 / 2.8)
        XCTAssertNil(rows[3].time, "a marathon is far beyond eight kilometres"); XCTAssertNotNil(rows[3].needsM)

        // The race page answers from the same run where it had no time before.
        let goal = StudioGoal(id: "g", kind: .race, family: .running, distanceM: 10_000)
        let sources = await RaceWork.load(RaceSources(goal: goal, profile: profile, today: "2026-12-20"), store: store, runs: [], now: now)
        let race = try XCTUnwrap(RaceWork.snapshot(sources).basics?.finish)
        XCTAssertEqual(race.valueS, ten.valueS, accuracy: ten.valueS * 0.03)
        // A speed from training decides alone: nothing is read.
        var trained = profile
        trained.criticalSpeed = StudioEstimate(value: 3.4, basis: .personal, observations: 9)
        let kept = await RaceWork.load(RaceSources(goal: goal, profile: trained, today: "2026-12-20"), store: store, runs: [], now: now)
        XCTAssertEqual(kept.shown, [])
        let stopped = await RunningBook.outlook(store: store, profile: profile, race: nil, stopped: true, now: now, timeZone: utc)
        XCTAssertEqual(stopped, .stopped)
    }

    func testFitnessReadsRecordings() async throws {
        let store = try await WhoopStore.inMemory()
        for month in 0..<4 { for i in 0..<4 { try await run(110 - month * 30 - i * 3, km: 7, mps: 2.7 + 0.08 * Double(month), pulse: 145, store: store) } }
        // No recording, no pulse: never a point.
        for i in 0..<5 { try await run(2 + i, km: 7, mps: 4, avgHr: 145, store: store) }
        let (r, needs, _) = await RunningBook.fitness(store: store, profile: profile, weather: [], usedToHeat: false, now: now, timeZone: utc)
        let reading = try XCTUnwrap(r)
        XCTAssertEqual(reading.used, 16)
        XCTAssertEqual(reading.withoutWeather, 16)
        XCTAssertEqual(reading.direction, .up)
        XCTAssertEqual(needs, [], "without a route there is no place to ask the weather for")
        for p in reading.points { XCTAssertTrue((2.6...3.0).contains(p.speed), "\(p)") }
        let none = await RunningBook.fitness(store: store, profile: AthleteProfile(computedFor: "2026-12-20"), weather: [], usedToHeat: false, now: now, timeZone: utc)
        XCTAssertNil(none.reading); XCTAssertEqual(none.missing, .noPulseRange)
    }

    func testWithoutAReadingItSaysWhy() async throws {
        let store = try await WhoopStore.inMemory()
        func why() async -> RunFitness.Missing? { await RunningBook.fitness(store: store, profile: profile, weather: [], usedToHeat: false, now: now, timeZone: utc).missing }
        let none = await why(); XCTAssertEqual(none, .noRuns)
        try await run(9, km: 7, mps: 3, avgHr: 145, store: store)
        let bare = await why(); XCTAssertEqual(bare, .notRecorded, "an imported run without its kilometres")
        try await run(5, km: 7, mps: 3, pulse: 185, store: store)
        let hard = await why(); XCTAssertEqual(hard, .notSteady)
        try await run(2, km: 7, mps: 3, pulse: 145, store: store)
        let read = await why(); XCTAssertNil(read)
        let texts = Set(RunFitness.Missing.allCases.map { RunningText.Fitness.missing($0).english })
        XCTAssertEqual(texts.count, RunFitness.Missing.allCases.count)
    }

    func testCadenceCountsBothFeet() async throws {
        let store = try await WhoopStore.inMemory()
        try await run(3, km: 5, mps: 2.8, cadence: 164, store: store)
        try await run(6, km: 5, mps: 2.8, cadence: 82, store: store)
        let few = await RunningBook.cadence(store: store, now: now, timeZone: utc)
        XCTAssertNil(few, "two runs are too few")
        try await run(8, km: 5, mps: 2.8, cadence: 165, store: store)
        let usual = await RunningBook.cadence(store: store, now: now, timeZone: utc)
        XCTAssertEqual(usual?.cadence, 164); XCTAssertEqual(usual?.runs, 3)
    }

    func testARouteComesFromASessionOrACourse() async throws {
        let store = try await WhoopStore.inMemory()
        let key = try await run(3, km: 3, mps: 3, store: store)
        let points = (0...300).map { TimedFix(lat: 48.1 + Double($0) * 10 / 111_195, lon: 11.5, ts: Double(key.startTs + $0 * 3)) }
        try await RouteDigests.put(points, for: key, store: store, now: 1)
        let own = await RunningBook.route(session: key, store: store, timeZone: utc)
        XCTAssertEqual(own?.meters ?? 0, 3_000, accuracy: 60)
        let gpx = "<gpx><trk><trkseg>" + (0...300).map { "<trkpt lat=\"\(48.1 + Double($0) * 10 / 111_195)\" lon=\"11.5\"><ele>500</ele></trkpt>" }.joined() + "</trkseg></trk></gpx>"
        let course = try await RaceLibrary.addCourse(Data(gpx.utf8), name: "way.gpx", store: store, now: now)
        let way = await RunningBook.route(course: course.id, store: store)
        XCTAssertEqual(way?.meters ?? 0, 3_000, accuracy: 60)
        let gone = await RunningBook.route(course: "gone", store: store)
        XCTAssertNil(gone)
    }

    func testATestWeekIsKeptAndEnded() async throws {
        let store = try await WhoopStore.inMemory()
        var week = try XCTUnwrap(StrengthTestWeek.make(lifts: [(.init(exerciseId: "noop:back-squat", large: true), "quads")], days: ["2026-12-21"], beginner: true))
        XCTAssertTrue(week.add(.init(weightKg: 40, reps: 8, left: .twoOrThree), to: "noop:back-squat", day: "2026-12-21"))
        try await StrengthTestBook.save(week, store: store, now: now)
        let back = await StrengthTestBook.current(store)
        XCTAssertEqual(back, week)
        XCTAssertEqual(back?.workoutId(day: "2026-12-21"), week.workoutId(day: "2026-12-21"))
        try await StrengthTestBook.end(store)
        let gone = await StrengthTestBook.current(store)
        XCTAssertNil(gone)
    }
}
private extension Double { var rounded: Double { self.rounded(.toNearestOrAwayFromZero) } }
