import XCTest
@testable import StrandTraining

/// Light, weather and wind on a way at a time of day.
final class RouteOutlookTests: XCTestCase {
    private let sun = Daylight.Sun.rises(sunrise: 360, sunset: 1_200)
    private func light(_ start: Double, _ minutes: Double) -> RouteOutlook.Light { RouteOutlook.light(startMinute: start, seconds: minutes * 60, sun: sun) }

    func testLightAtEveryTimeOfDay() {
        XCTAssertEqual(light(600, 60), .light(sunset: 1_200, spare: 540))
        XCTAssertEqual(light(1_190, 60), .setsOnTheWay(sunset: 1_200, dark: 50))
        XCTAssertEqual(light(330, 60), .risesOnTheWay(sunrise: 360))
        XCTAssertEqual(light(1_300, 60), .dark); XCTAssertEqual(light(60, 60), .dark)
        XCTAssertEqual(light(1_420, 600), .risesOnTheWay(sunrise: 1_800), "past midnight into the next morning")
        XCTAssertEqual(RouteOutlook.light(startMinute: 60, seconds: 60, sun: .alwaysUp), .alwaysLight)
        XCTAssertEqual(RouteOutlook.light(startMinute: 720, seconds: 60, sun: .alwaysDown), .dark)
    }

    /// Kilometres north, and back when asked.
    private func north(_ km: Double, back: Bool) throws -> CourseRoute {
        let out = stride(from: 0.0, through: km * 1_000, by: 50).map { CoursePoint(lat: 50 + $0 / 111_195, lon: 8) }
        return try CourseRoute.build(back ? out + out.reversed().dropFirst() : out)
    }
    private func sky(_ c: CourseRoute, _ hours: [RaceConditions], late: Double = 0) throws -> RouteOutlook.Sky? {
        let p = RoutePacing(c, meters: c.lengthM, pacer: RoutePacer(metersPerSecond: 2.5), family: .running)
        return RouteOutlook.sky(c, pacing: p, weather: RaceWeather(kind: .forecast, hours: hours), lateS: late)
    }
    private func hour(_ t: Double = 12, wind: Double = 6, from: Double? = 0, rain: Double = 0) -> RaceConditions {
        RaceConditions(temperatureC: t, dewPointC: 5, windMps: wind, windFromDeg: from, rainMm: rain)
    }

    func testTheWindOutAndBack() throws {
        let c = try north(5, back: true)
        for (from, out, back) in [(0.0, RouteOutlook.Help.against, RouteOutlook.Help.behind), (180, .behind, .against), (90, .across, .across)] {
            let w = try XCTUnwrap(try sky(c, [hour(from: from), hour(from: from)])?.wind)
            XCTAssertEqual(w.out, out, "\(from)"); XCTAssertEqual(w.back, back, "\(from)"); XCTAssertEqual(w.mps, 6, accuracy: 0.001)
        }
        let one = try XCTUnwrap(try sky(try north(5, back: false), [hour()])?.wind)
        XCTAssertEqual(one.out, .against); XCTAssertNil(one.back)
        XCTAssertNil(try sky(c, [hour(wind: 2)])?.wind, "too light to feel")
        XCTAssertNil(try sky(c, [hour(from: nil)])?.wind, "nobody knows where it comes from")
    }

    func testTheHoursOfTheWayCountAndNoOthers() throws {
        // 10 km at 2.5 m/s is 67 minutes: two hours when it starts on the full hour, three from ten minutes before the next.
        let c = try north(5, back: true), hours = [hour(10), hour(14, rain: 1), hour(20, rain: 3)]
        let sharp = try XCTUnwrap(try sky(c, hours)), late = try XCTUnwrap(try sky(c, hours, late: 3_300))
        XCTAssertEqual(sharp.lowC, 10); XCTAssertEqual(sharp.highC, 14); XCTAssertEqual(sharp.rainMm, 1)
        XCTAssertEqual(late.highC, 20); XCTAssertEqual(late.rainMm, 4)
        XCTAssertNil(try sky(c, []))
    }
}
