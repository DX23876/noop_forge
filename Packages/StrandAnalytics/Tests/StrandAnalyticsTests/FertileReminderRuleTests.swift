import XCTest
@testable import StrandAnalytics

final class FertileReminderRuleTests: XCTestCase {
    private let window = CyclePhaseEngine.Forecast.expected(.init(earliestDay: "2026-01-28", latestDay: "2026-01-29"))

    func testNothingIsAllowedWithoutTheConfirmation() {
        for enabled in [true, false] {
            for applies in [true, false] {
                for forecast in [window, .learning, .paused(spreadDays: 9), .late(days: 3, window: .init(earliestDay: "a", latestDay: "b"), maybeNotLogged: false)] {
                    XCTAssertNotEqual(FertileReminderRule.verdict(enabled: enabled, applies: applies, confirmedNotForContraception: false,
                                                                  forecast: forecast), .allowed)
                }
            }
        }
    }

    func testTheReasonsInOrder() {
        func v(_ enabled: Bool, _ applies: Bool, _ confirmed: Bool, _ f: CyclePhaseEngine.Forecast) -> FertileReminderRule.Verdict {
            FertileReminderRule.verdict(enabled: enabled, applies: applies, confirmedNotForContraception: confirmed, forecast: f)
        }
        XCTAssertEqual(v(true, true, true, window), .allowed)
        XCTAssertEqual(v(false, true, true, window), .off)
        XCTAssertEqual(v(true, false, true, window), .notApplicable)
        XCTAssertEqual(v(true, true, false, window), .needsConfirmation)
        XCTAssertEqual(v(true, true, true, .paused(spreadDays: 12)), .paused)
    }
}
