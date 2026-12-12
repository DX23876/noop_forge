import XCTest
@testable import StrandCore

final class ExactAgeTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    func testHalfwayThroughTheYearIsTwentyAndAHalf() {
        // 183 days after the 20th birthday, of 365.
        XCTAssertEqual(ExactAge.years(dateOfBirth: day(2006, 6, 12), now: day(2026, 12, 12), calendar: calendar),
                       20.5, accuracy: 0.01)
    }

    func testOnTheBirthdayTheAgeIsWhole() {
        XCTAssertEqual(ExactAge.years(dateOfBirth: day(2006, 6, 12), now: day(2026, 6, 12, hour: 18),
                                      calendar: calendar), 20, accuracy: 1e-9)
    }

    func testTheWholePartIsTheWholeYearsAllYearRound() {
        let birth = day(2006, 6, 12)
        for now in [day(2026, 6, 13), day(2026, 9, 1), day(2027, 6, 11, hour: 23)] {
            let exact = ExactAge.years(dateOfBirth: birth, now: now, calendar: calendar)
            let whole = calendar.dateComponents([.year], from: birth, to: now).year!
            XCTAssertEqual(floor(exact), Double(whole))
            XCTAssertLessThan(exact, Double(whole + 1))
        }
    }

    func testALeapDayBirthdayStaysInRange() {
        let exact = ExactAge.years(dateOfBirth: day(2004, 2, 29), now: day(2027, 2, 28), calendar: calendar)
        XCTAssertGreaterThanOrEqual(exact, 22)
        XCTAssertLessThan(exact, 23.0001)
    }
}
