import XCTest
@testable import StrandTraining

final class OpenMeteoPastTests: XCTestCase {
    /// 2026-08-20 18:00 UTC.
    private let now = 1_787_248_800

    private func items(_ url: URL) -> [String: String] {
        Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    func testOneAddressForDaysCloseTogetherAndNothingButPlaceAndDays() throws {
        let day = 86_400, noon = 1_787_227_200
        let needs = [0, 1, 3].map { HeatNeed(lat: 48.137, lon: 11.575, ts: noon - $0 * day) } + [HeatNeed(lat: 48.1, lon: 11.6, ts: noon - 20 * day),
                     HeatNeed(lat: 48.1, lon: 11.6, ts: noon - 120 * day), HeatNeed(lat: 52.5, lon: 13.4, ts: noon), HeatNeed(lat: 91, lon: 0, ts: noon), HeatNeed(lat: 1, lon: 1, ts: now + 7_200)]
        let out = OpenMeteo.past(needs, now: now)
        XCTAssertEqual(out.count, 4)
        XCTAssertEqual(out.flatMap(\.hours).count, 6, "neither a place off the map nor an hour ahead")
        let first = try XCTUnwrap(out.first { $0.hours.count == 3 })
        let q = items(first.url)
        XCTAssertEqual(first.url.host, OpenMeteo.forecastHost)
        XCTAssertEqual(q["latitude"], "48.1"); XCTAssertEqual(q["longitude"], "11.6")
        XCTAssertEqual(q["start_date"], "2026-08-17"); XCTAssertEqual(q["end_date"], "2026-08-20")
        XCTAssertEqual(q["timezone"], "GMT")
        XCTAssertTrue(q["hourly"]?.contains("shortwave_radiation") == true)
        XCTAssertEqual(out.last?.url.host, OpenMeteo.archiveHost, "the oldest one last")
        XCTAssertEqual(out.last?.url.path, "/v1/archive")
    }

    func testAnAnswerThatIsNoneThrows() {
        let r = OpenMeteo.PastRequest(url: URL(string: "https://api.open-meteo.com")!, hours: [HeatNeed(lat: 1, lon: 1, ts: 0)])
        XCTAssertThrowsError(try OpenMeteo.pastHours(Data("no".utf8), for: r))
        XCTAssertThrowsError(try OpenMeteo.pastHours(Data(#"{"error":true,"reason":"x"}"#.utf8), for: r))
        XCTAssertEqual(try OpenMeteo.pastHours(Data(#"{"hourly":{"time":["1970-01-01T01:00"],"temperature_2m":[3]}}"#.utf8), for: r), [])
    }
}
