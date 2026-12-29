import XCTest
@testable import StrandAnalytics

final class SleepDebtRuleTests: XCTestCase {
    private func series(_ values: [Double], endingOn end: String = "2026-12-08") -> [(day: String, value: Double)] {
        values.enumerated().map { (HealthspanWindow.dayKey(end, plus: $0.offset - (values.count - 1)), $0.element) }
    }

    func testThreeGrowingNightsAboveTheBarAreOneRun() {
        let f = SleepDebtRule.evaluate(debts: series([20, 40, 70, 100]), today: "2026-12-08")
        XCTAssertEqual(f, .init(debtMin: 100, nights: 3, runStart: "2026-12-06", lastDay: "2026-12-08"))
    }

    func testTwoGrowingNightsAreNotATrend() {
        XCTAssertNil(SleepDebtRule.evaluate(debts: series([120, 60, 80, 110]), today: "2026-12-08"))
    }

    func testASmallDebtOrASmallRiseStaysQuiet() {
        XCTAssertNil(SleepDebtRule.evaluate(debts: series([10, 20, 40, 60]), today: "2026-12-08"), "under the bar")
        XCTAssertNil(SleepDebtRule.evaluate(debts: series([90, 95, 100, 105]), today: "2026-12-08"), "rise too small")
    }

    func testAMissingNightBreaksTheRun() {
        var s = series([20, 40, 70, 100])
        s.remove(at: 1)
        XCTAssertNil(SleepDebtRule.evaluate(debts: s, today: "2026-12-08"))
    }

    func testOnlyAFreshNightCounts() {
        XCTAssertNotNil(SleepDebtRule.evaluate(debts: series([20, 40, 70, 100], endingOn: "2026-12-07"), today: "2026-12-08"))
        XCTAssertNil(SleepDebtRule.evaluate(debts: series([20, 40, 70, 100], endingOn: "2026-12-06"), today: "2026-12-08"))
    }

    func testALongerRunKeepsItsFirstNight() {
        let f = SleepDebtRule.evaluate(debts: series([0, 15, 30, 60, 95, 130]), today: "2026-12-08")
        XCTAssertEqual(f?.nights, 5)
        XCTAssertEqual(f?.runStart, "2026-12-04")
    }

    func testANotificationAtMostOnceAWeek() {
        XCTAssertTrue(SleepDebtRule.mayNotify(today: "2026-12-08", lastNotifiedDay: nil))
        XCTAssertFalse(SleepDebtRule.mayNotify(today: "2026-12-08", lastNotifiedDay: "2026-12-02"))
        XCTAssertTrue(SleepDebtRule.mayNotify(today: "2026-12-08", lastNotifiedDay: "2026-12-01"))
    }

    /// Eight in the evening, or before the wind-down of somebody who goes to bed early: held there it would come next morning.
    func testTheNotificationComesBeforeTheWindDown() {
        func minute(_ bed: Int, _ wake: Int) -> Int {
            SleepDebtRule.eveningMinute(for: SleepWindow(bedtimeMinute: bed, wakeMinute: wake, source: .measured))
        }
        XCTAssertEqual(minute(23 * 60, 7 * 60), 20 * 60)
        XCTAssertEqual(minute(22 * 60 + 1, 6 * 60), 20 * 60)
        XCTAssertEqual(minute(22 * 60, 6 * 60), 19 * 60 + 30)
        XCTAssertEqual(minute(21 * 60, 5 * 60), 18 * 60 + 30)
        XCTAssertEqual(minute(60, 9 * 60), 20 * 60)
        for bed in stride(from: 0, to: 1_440, by: 15) {
            let w = SleepWindow(bedtimeMinute: bed, wakeMinute: bed + 480, source: .measured)
            XCTAssertFalse(w.isRestTime(minute: SleepDebtRule.eveningMinute(for: w)), "\(bed)")
        }
    }
}
