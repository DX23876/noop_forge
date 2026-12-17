import XCTest
@testable import WhoopStore

/// `DayKeyNumbers.of` reads only real days, so no caller can roll an impossible one into the next month.
final class DayKeyNumbersTests: XCTestCase {
    func testReadsAStoredKey() {
        XCTAssertEqual(DayKeyNumbers.of("2026-12-17"), [2026, 12, 17])
        XCTAssertEqual(DayKeyNumbers.of("2026-3-5"), [2026, 3, 5])
        XCTAssertEqual(DayKeyNumbers.of(Substring("2024-02-29")), [2024, 2, 29])
    }

    func testRefusesDaysThatDoNotExist() {
        for key in ["2026-02-29", "2026-02-30", "2026-04-31", "1900-02-29", "2026-13-01", "2026-00-10",
                    "2026-01-00", "2026-01-32"] {
            XCTAssertEqual(DayKeyNumbers.of(key), [], key)
        }
        XCTAssertEqual(DayKeyNumbers.of("2000-02-29"), [2000, 2, 29])
    }

    func testRefusesAnythingThatIsNotThreeNumbers() {
        for key in ["", "2026-12", "2026-12-17-01", "2026-12-17T00", "2026--17", "+2026-12-17", "2026-1x-05",
                    " 2026-12-17", "2026-12-"] {
            XCTAssertEqual(DayKeyNumbers.of(key), [], key)
        }
    }
}
