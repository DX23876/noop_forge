import StrandTraining
import WhoopStore
import XCTest
@testable import StrandCore

final class PastWeatherTests: XCTestCase {
    func testPastWeatherHasOneYes() async throws {
        let store = try await WhoopStore.inMemory()
        let need = try JSONDecoder().decode(HeatNeed.self, from: Data(#"{"lat":52.5,"lon":13.4,"ts":0}"#.utf8))
        var g = try await PastWeather.gate([], store: store)
        XCTAssertTrue(g.asks([need])); XCTAssertFalse(g.asks([])); XCTAssertTrue(g.needs([need]).isEmpty, "nothing is fetched before a yes")
        try await PastWeather.setConsent(true, store: store)
        g = try await PastWeather.gate([], store: store)
        XCTAssertFalse(g.asks([need])); XCTAssertEqual(g.needs([need]).count, 1)
        try await PastWeather.setConsent(false, store: store)
        g = try await PastWeather.gate([], store: store)
        XCTAssertFalse(g.asks([need]), "a no is not asked again"); XCTAssertTrue(g.needs([need]).isEmpty)
        let race = await RaceWeatherKeeper.consent(store)
        XCTAssertNil(race, "the race weather keeps a yes of its own")
    }

    /// Two hours of one run, 30 days before `now`, from an answer whose clock is UTC.
    func testHoursAreFetchedOnceKeptAndDeletedWithANo() async throws {
        let store = try await WhoopStore.inMemory()
        let now = 1_787_248_800, ts = 1_787_227_200 - 30 * 86_400
        let needs = [HeatNeed(lat: 48.1, lon: 11.6, ts: ts), HeatNeed(lat: 48.1, lon: 11.6, ts: ts + 3_600)]
        var due = try await PastWeather.due(needs, store: store, now: now)
        XCTAssertEqual(due, [], "nothing without a yes")
        try await PastWeather.setConsent(true, store: store)
        due = try await PastWeather.due(needs, store: store, now: now)
        XCTAssertEqual(due.count, 1)

        var new = try await PastWeather.keep([nil], for: due, store: store, now: now)
        XCTAssertFalse(new)
        var again = try await PastWeather.due(needs, store: store, now: now + 60)
        XCTAssertEqual(again, [], "a failed try is not repeated at every opening")
        again = try await PastWeather.due(needs, store: store, now: now + 1_801)
        XCTAssertEqual(again, due)

        let body = #"{"utc_offset_seconds":0,"hourly":{"time":["2026-07-21T11:00","2026-07-21T12:00","2026-07-21T13:00"],"temperature_2m":[30,31,null],"dew_point_2m":[17,18,19],"wind_speed_10m":[1,2,3],"shortwave_radiation":[700,800,810],"cloud_cover":[0,25,30]}}"#
        new = try await PastWeather.keep([Data(body.utf8)], for: due, store: store, now: now + 1_801)
        XCTAssertTrue(new)
        var gate = try await PastWeather.gate(store: store)
        XCTAssertEqual(gate.weather.map(\.ts), [ts], "only the hour that was wanted and has a temperature")
        XCTAssertEqual(gate.weather.first?.conditions.temperatureC, 31)
        XCTAssertEqual(gate.weather.first?.conditions.radiationWm2, 800)
        XCTAssertEqual(gate.weather.first?.conditions.cloud, 0.25)
        again = try await PastWeather.due(needs, store: store, now: now + 7_200)
        XCTAssertEqual(again, [], "the hour the service does not have waits a day")
        again = try await PastWeather.due(needs, store: store, now: now + 90_000)
        XCTAssertEqual(again.flatMap(\.hours), [needs[1]])

        // The race weather's no leaves these hours alone, their own no does not.
        await RaceWeatherKeeper.setConsent(false, store: store)
        gate = try await PastWeather.gate(store: store)
        XCTAssertEqual(gate.weather.count, 1)
        try await PastWeather.setConsent(false, store: store)
        try await PastWeather.keep([Data(body.utf8)], for: due, store: store, now: now)
        try await PastWeather.setConsent(true, store: store)
        gate = try await PastWeather.gate(store: store)
        XCTAssertEqual(gate.weather, [])
    }
}
