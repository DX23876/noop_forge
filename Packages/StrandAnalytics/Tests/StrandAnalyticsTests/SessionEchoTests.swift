import XCTest
@testable import StrandAnalytics

final class SessionEchoTests: XCTestCase {
    private let first = "2026-06-01"
    private func key(_ i: Int) -> String { CorrelationEngine.shiftDay(first, by: i)! }

    /// Every third day demanding, every third easy; the night after a demanding day answers with `answer` beats.
    private func history(_ count: Int, answer: Double, noise: Double = 1.5) -> [SessionEcho.Day] {
        (0..<count).map { i in
            let wobble = noise * sin(Double(i) * 2.399)
            let afterDemanding = i > 0 && (i - 1) % 3 == 0
            return .init(day: key(i), restingHr: 55 + wobble + (afterDemanding ? answer : 0), hrv: 40 + wobble,
                         load: [80, 45, 10][i % 3] + Double(i % 7))
        }
    }

    /// The pattern follows what is put in, for several sizes and both directions.
    func testPatternTracksTheInjectedAnswer() throws {
        for answer in [-5.0, 3, 6, 9] {
            let echo = try XCTUnwrap(SessionEcho.read(day: key(87), days: history(90, answer: answer), today: key(89)))
            let pattern = try XCTUnwrap(echo.pattern)
            XCTAssertEqual(pattern.difference, answer, accuracy: 0.8, "\(answer)")
            XCTAssertTrue(pattern.clear)
            XCTAssertNil(echo.nightsToGo)
        }
    }

    func testNoAnswerIsNotCalledClear() throws {
        let echo = try XCTUnwrap(SessionEcho.read(day: key(87), days: history(90, answer: 0), today: key(89)))
        XCTAssertFalse(try XCTUnwrap(echo.pattern).clear)
    }

    func testThinHistorySaysHowManyNightsAreMissing() throws {
        let echo = try XCTUnwrap(SessionEcho.read(day: key(27), days: history(29, answer: 6), today: key(28)))
        XCTAssertNil(echo.pattern)
        XCTAssertGreaterThan(try XCTUnwrap(echo.nightsToGo), 0)
    }

    func testTheNightIsPlacedBesideTheNightsBefore() throws {
        var days = history(60, answer: 0)
        days[59] = .init(day: key(59), restingHr: 70, hrv: 40, load: 20)
        let echo = try XCTUnwrap(SessionEcho.read(day: key(58), days: days, today: key(59)))
        XCTAssertFalse(echo.waiting)
        XCTAssertEqual(echo.restingHr?.place, .higher)
        XCTAssertEqual(echo.hrv?.place, .usual)
        XCTAssertEqual(try XCTUnwrap(echo.offset), 15, accuracy: 0.5)
    }

    func testWaitsForTonightAndForLastNightButNotForAnOldOne() {
        let days = history(60, answer: 0)
        XCTAssertEqual(SessionEcho.read(day: key(59), days: days, today: key(59))?.waiting, true)
        XCTAssertEqual(SessionEcho.read(day: key(59), days: days, today: key(60))?.waiting, true)
        XCTAssertNil(SessionEcho.read(day: key(59), days: days, today: key(61)))
    }

    func testNothingIsPlacedWithoutAUsual() {
        XCTAssertNil(SessionEcho.read(day: key(4), days: history(6, answer: 0), today: key(5)))
    }
}
