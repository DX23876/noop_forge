@testable import StrandTraining
import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

/// The heat form over a real store: weather, missing weather, indoor sessions, copies, the race switch.
final class HeatBookTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    /// 2026-08-20 18:00 UTC.
    private let now = 1_787_248_800

    /// A run of 75 minutes from noon, `back` days ago.
    @discardableResult
    private func run(_ back: Int, _ store: WhoopStore, hr: Int = 150, route: Bool = true, device: String = "strap") async throws -> WorkoutKey {
        let start = 1_787_227_200 - back * 86_400, seconds = 4_500
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + seconds, sport: "Running", source: "manual", durationS: Double(seconds),
                                                   energyKcal: nil, avgHr: hr, maxHr: nil, strain: nil, distanceM: 13_500, zonesJSON: nil, notes: nil, steps: nil)], deviceId: device)
        let key = WorkoutKey(deviceId: device, startTs: start, sport: "Running")
        if route {
            let points = (0...450).map { TimedFix(lat: 48.13 + Double($0) * 30 / 111_195, lon: 11.57, ts: Double(start + $0 * 10)) }
            try await RouteDigests.put(points, for: key, store: store, now: 1)
        }
        return key
    }

    private func weather(_ needs: [HeatNeed], _ t: Double = 32) -> [HeatHour] {
        needs.map { HeatHour(lat: $0.lat, lon: $0.lon, ts: $0.ts, conditions: RaceConditions(temperatureC: t, dewPointC: 18, windMps: 2, cloud: 0.1)) }
    }

    /// The runner outside in winter, or on a cool summer day, is not asked whether it was hot.
    func testNoQuestionWhereItCannotHaveBeenHot() async throws {
        let store = try await WhoopStore.inMemory()
        try await run(1, store, route: false)
        try await run(4, store)   // with a way: the place the wearer trains at
        let all = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(all.questions.count, 1, "August, weather unknown")
        XCTAssertTrue(Set(all.needs.map { ($0.ts - 1_787_227_200) / 86_400 }).isSuperset(of: [-1]), "the weather of that hour is looked up")
        let mild = try await HeatBook.page(store: store, weather: weather(all.needs, 9), now: now, timeZone: utc)
        XCTAssertEqual(mild.questions, []); XCTAssertEqual(mild.needs, [])
        let hot = try await HeatBook.page(store: store, weather: weather(all.needs), now: now, timeZone: utc)
        XCTAssertEqual(hot.questions.count, 1, "indoors it may have been cool, so the wearer says")

        let berlin = TimeZone(identifier: "Europe/Berlin")!, sydney = TimeZone(identifier: "Australia/Sydney")!, singapore = TimeZone(identifier: "Asia/Singapore")!
        XCTAssertTrue(HeatBook.coldSeason("2026-12-27", lat: 48, timeZone: utc)); XCTAssertFalse(HeatBook.coldSeason("2026-07-01", lat: 48, timeZone: utc))
        XCTAssertTrue(HeatBook.coldSeason("2026-07-01", lat: -34, timeZone: utc)); XCTAssertFalse(HeatBook.coldSeason("2026-12-27", lat: 1, timeZone: utc))
        XCTAssertTrue(HeatBook.coldSeason("2026-12-27", lat: nil, timeZone: berlin)); XCTAssertFalse(HeatBook.coldSeason("2026-12-27", lat: nil, timeZone: sydney))
        XCTAssertTrue(HeatBook.coldSeason("2026-07-01", lat: nil, timeZone: sydney)); XCTAssertFalse(HeatBook.coldSeason("2026-12-27", lat: nil, timeZone: singapore))
    }

    func testLiftingIsNeverAskedAboutAndTheRestTwoAtATime() async throws {
        let store = try await WhoopStore.inMemory()
        for back in 1...4 { try await run(back, store, route: false) }
        let gym = 1_787_227_200
        try await store.upsertWorkouts([WorkoutRow(startTs: gym, endTs: gym + 4_500, sport: "Strength Training", source: "manual", durationS: 4_500,
                                                   energyKcal: nil, avgHr: 120, maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        var p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.questions.map(\.day), ["2026-08-19", "2026-08-18"], "the newest two, no lifting")
        let first = try XCTUnwrap(p.questions.first)
        try await HeatBook.answer(false, for: WorkoutKey(deviceId: first.deviceId, startTs: first.startTs, sport: first.sport), store: store, now: now)
        p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.questions.map(\.day), ["2026-08-18", "2026-08-17"], "the next one comes up")
    }

    func testNothingInvitesIntoDangerousHeat() async throws {
        let store = try await WhoopStore.inMemory()
        for back in 0..<3 { try await run(back, store) }
        var p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        p = try await HeatBook.page(store: store, weather: weather(p.needs), now: now, timeZone: utc)
        XCTAssertEqual(p.state.phase, .building)
        XCTAssertNotNil(HeatText.line(p.state))
        XCTAssertNil(HeatText.line(p.state, advice: .against), "no days still to go while the advice is to stay inside")
        var none = p.state; none.phase = .none
        XCTAssertEqual(HeatText.line(none)?.key, "No hot sessions in the last weeks.")

        var advice = await HeatBook.now(p.state, store: store, now: now, timeZone: utc)
        XCTAssertNil(advice, "no forecast, no advice")
        let wish = WeatherWish(id: WeatherWish.trainingId, lat: 48.1, lon: 11.6, day: "2026-08-20")
        let hot = OpenMeteo.Hour(day: "2026-08-20", hour: 18, conditions: RaceConditions(temperatureC: 43, dewPointC: 28, windMps: 1, cloud: 0))
        let saved = SavedWeather(wish: wish, kind: .forecast, answers: [OpenMeteo.Answer(hours: [hot], utcOffsetSeconds: 0, timeZoneId: nil)], fetchedAt: now, triedAt: now, failed: false)
        try await store.upsertRaceRecord(.weather, RaceRecord(id: wish.id, json: String(decoding: try JSONEncoder().encode(saved), as: UTF8.self), updatedAt: now))
        advice = await HeatBook.now(p.state, store: store, now: now, timeZone: utc)
        XCTAssertEqual(advice, .against)
        advice = await HeatBook.now(p.state, store: store, now: now + 86_400, timeZone: utc)
        XCTAssertNil(advice, "yesterday's forecast says nothing about today")
        let used = await HeatBook.usedToHeat(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertFalse(used)
    }

    func testWhatIsMissingIsNamedAndThenCounts() async throws {
        let store = try await WhoopStore.inMemory()
        for back in 0..<8 { try await run(back, store, hr: 150) }
        var p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.state.phase, .none)
        XCTAssertEqual(p.sessions, [])
        XCTAssertEqual(p.questions, [], "outdoors with a route is no question")
        XCTAssertGreaterThanOrEqual(p.needs.count, 16, "two hours each")
        XCTAssertEqual(p.needs.first?.ts, 1_787_227_200 + 3_600)
        for n in p.needs { XCTAssertEqual(n.lat, (n.lat * 10).rounded() / 10, accuracy: 1e-9); XCTAssertEqual(n.ts % 3_600, 0) }

        p = try await HeatBook.page(store: store, weather: weather(p.needs), now: now, timeZone: utc)
        XCTAssertEqual(p.needs, [])
        XCTAssertEqual(p.state.heatDays14, 8)
        XCTAssertEqual(p.state.phase, .used)
        XCTAssertEqual(p.sessions.count, 8)
        // The same runs in mild weather are none.
        let mild = try await HeatBook.page(store: store, weather: weather(try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc).needs, 13), now: now, timeZone: utc)
        XCTAssertEqual(mild.state.phase, .none)
        XCTAssertEqual(mild.sessions.count, 8)

        // The race page takes it as a suggestion, and the wearer's answer stands.
        var s = RaceSources(goal: StudioGoal(id: "g", kind: .race), profile: AthleteProfile(computedFor: "2026-08-20"), today: "2026-08-20")
        s.suggestHeat(p.state)
        XCTAssertEqual(s.goal.race?.usedToHeat, true)
        s.goal.race?.usedToHeat = false
        s.suggestHeat(p.state)
        XCTAssertEqual(s.goal.race?.usedToHeat, false)
    }

    func testIndoorSessionsAreAskedAboutAndCountOnlyByWord() async throws {
        let store = try await WhoopStore.inMemory()
        let a = try await run(1, store, route: false)
        // A copy of the same session: one question, and the answer to either counts.
        let copy = try await run(1, store, route: false, device: "apple-health")
        try await run(20, store, route: false)
        var p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.questions.count, 1, "nobody remembers three weeks ago")
        XCTAssertEqual(p.state.heatDays14, 0)
        try await HeatBook.answer(true, for: copy, store: store, now: now)
        p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.questions, [])
        XCTAssertEqual(p.state.heatDays14, 1)
        XCTAssertEqual(p.sessions.first?.heat.source, .wearer)
        try await HeatBook.answer(nil, for: copy, store: store, now: now)
        try await HeatBook.answer(false, for: a, store: store, now: now)
        p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.state.heatDays14, 0)
        XCTAssertEqual(p.questions, [])
    }

    func testTheAnswerOutlivesACorrectedSport() async throws {
        let store = try await WhoopStore.inMemory()
        let a = try await run(1, store, route: false)
        try await HeatBook.answer(true, for: a, store: store, now: now)
        try await store.registryWriter.write { db in try db.execute(sql: "UPDATE workout SET sport = 'Cycling'") }
        var p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.questions, []); XCTAssertEqual(p.state.heatDays14, 1)
        // The new answer replaces the old one instead of standing beside it.
        try await HeatBook.answer(false, for: WorkoutKey(deviceId: a.deviceId, startTs: a.startTs, sport: "Cycling"), store: store, now: now)
        p = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc)
        XCTAssertEqual(p.state.heatDays14, 0)
        let kept = try await store.raceRecords(.heatAnswer)
        XCTAssertEqual(kept.count, 1)
    }

    func testThePulseIsComparedAndTheReasonStaysOpen() async throws {
        let store = try await WhoopStore.inMemory()
        for back in [40, 36, 30] { try await run(back, store, hr: 160) }
        for back in [6, 3, 1] { try await run(back, store, hr: 151) }
        let needs = try await HeatBook.page(store: store, weather: [], now: now, timeZone: utc).needs
        let p = try await HeatBook.page(store: store, weather: weather(needs), now: now, timeZone: utc)
        let change = try XCTUnwrap(p.pulse.first)
        XCTAssertEqual(change.beats, -9)
        XCTAssertTrue(HeatText.pulseReason(change.direction)?.key.contains("fitness") ?? false)
    }

    func testExtremeHeatIsAdvisedAgainst() throws {
        let extreme = try XCTUnwrap(HeatBook.advice(RaceConditions(temperatureC: 38, dewPointC: 24, windMps: 1), lat: 48, lon: 11, now: 1_787_227_200, usedToHeat: true))
        XCTAssertEqual(extreme.advice, .against)
        let night = try XCTUnwrap(HeatBook.advice(RaceConditions(temperatureC: 16, dewPointC: 10), lat: 48, lon: 11, now: 1_787_270_400, usedToHeat: false))
        XCTAssertEqual(night.advice, .none)
    }
}
