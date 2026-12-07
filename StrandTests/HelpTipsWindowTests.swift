import XCTest
@testable import Strand

final class HelpTipsWindowTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "HelpTipsWindowTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testTipsComeInTheFirstFourteenDaysOnly() {
        let defaults = freshDefaults()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNotNil(HelpTips.next(visible: [.rings], dayKey: "d0", now: start, defaults: defaults))
        let day13 = start.addingTimeInterval(13 * 86_400)
        XCTAssertTrue(HelpTips.withinWindow(now: day13, defaults: defaults))
        let day14 = start.addingTimeInterval(14 * 86_400 + 1)
        XCTAssertFalse(HelpTips.withinWindow(now: day14, defaults: defaults))
        XCTAssertNil(HelpTips.next(visible: [.todayAdvice], dayKey: "d14", now: day14, defaults: defaults))
    }

    func testTheWindowStartsOnTheFirstAskAndStaysThere() {
        let defaults = freshDefaults()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(HelpTips.withinWindow(now: start, defaults: defaults))
        // A later ask does not move the start.
        XCTAssertTrue(HelpTips.withinWindow(now: start.addingTimeInterval(10 * 86_400), defaults: defaults))
        XCTAssertFalse(HelpTips.withinWindow(now: start.addingTimeInterval(15 * 86_400), defaults: defaults))
    }
}
