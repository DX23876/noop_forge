import XCTest
@testable import StrandAnalytics

final class MissingNightRuleTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    /// Unix seconds of day `day` (Dec 2026) at `hour:minute`, Berlin.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Int {
        Int(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
            .timeIntervalSince1970)
    }

    /// A night from 23:00 on `day - 1` to 07:00 on `day`.
    private func night(_ day: Int) -> (start: Int, end: Int) { (at(day - 1, 23), at(day, 7)) }

    private let wake = 7 * 60

    func testLastNightPresentSaysNothing() {
        XCTAssertNil(MissingNightRule.evaluate(nights: [night(7), night(8)], now: at(8, 12), wakeMinute: wake,
                                               calendar: calendar))
    }

    func testWaitsTwoHoursAfterTheUsualWakeTime() {
        XCTAssertNil(MissingNightRule.evaluate(nights: [night(7)], now: at(8, 8, 59), wakeMinute: wake, calendar: calendar))
        XCTAssertEqual(MissingNightRule.evaluate(nights: [night(7)], now: at(8, 9), wakeMinute: wake, calendar: calendar),
                       .nightMissing)
    }

    func testANapIsNotANight() {
        let nap = (start: at(8, 6), end: at(8, 7))
        XCTAssertEqual(MissingNightRule.evaluate(nights: [night(7), nap], now: at(8, 10), wakeMinute: wake,
                                                 calendar: calendar), .nightMissing)
    }

    func testALateNightStillCountsAsLastNight() {
        // To bed at 04:00, up at 10:30: that is last night, not a missing one.
        let late = (start: at(8, 4), end: at(8, 10, 30))
        XCTAssertNil(MissingNightRule.evaluate(nights: [night(7), late], now: at(8, 11), wakeMinute: wake,
                                               calendar: calendar))
    }

    func testTwoMissingNightsBecomeOneMessageForTheGap() {
        let first = MissingNightRule.evaluate(nights: [night(6)], now: at(8, 10), wakeMinute: wake, calendar: calendar)
        XCTAssertEqual(first, .notWorn(lastNightEnd: night(6).end, nights: 2))
        let later = MissingNightRule.evaluate(nights: [night(6)], now: at(10, 10), wakeMinute: wake, calendar: calendar)
        XCTAssertEqual(later, .notWorn(lastNightEnd: night(6).end, nights: 4))
    }

    func testSilentWhenNoNightForTwoWeeksOrNeverAny() {
        XCTAssertNil(MissingNightRule.evaluate(nights: [], now: at(8, 12), wakeMinute: wake, calendar: calendar))
        XCTAssertNil(MissingNightRule.evaluate(nights: [(at(1, 1) - 20 * 86_400, at(1, 7) - 20 * 86_400)],
                                               now: at(8, 12), wakeMinute: wake, calendar: calendar))
    }
}
