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
}
