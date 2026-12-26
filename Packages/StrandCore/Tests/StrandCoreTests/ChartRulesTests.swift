import XCTest
import StrandAnalytics
@testable import StrandCore

/// What a chart draws across a silence, which days a page shows and what it says about a value that is not there.
final class ChartRulesTests: XCTestCase {
    private let day = 86_400

    // MARK: Gaps

    func testNoGapWhereReadingsFollowEachOther() {
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 300, 600], kind: .dayPulse), [])
        XCTAssertEqual(ChartGapRule.gaps(times: [0], kind: .daily), [])
        // A day of 25 hours and a night that began later are no gap.
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 25 * 3_600, 51 * 3_600], kind: .daily), [])
    }

    func testAShortGapIsEstimatedAndALongerOneIsNot() {
        let pulse = ChartGapRule.gaps(times: [0, 300, 1_200, 1_500, 6_000], kind: .dayPulse)
        XCTAssertEqual(pulse, [ChartGap(start: 300, end: 1_200, isEstimated: true, reason: nil),
                               ChartGap(start: 1_500, end: 6_000, isEstimated: false, reason: nil)])
        let nights = ChartGapRule.gaps(times: [0, 3 * day, 8 * day], kind: .daily)
        XCTAssertEqual(nights.map(\.isEstimated), [true, false])
    }

    func testWhatADayAddsUpToIsNeverEstimated() {
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 2 * day], kind: .dailyTotal).map(\.isEstimated), [false])
        // Weigh-ins a week apart are no gap at all, a month apart is one that can be drawn across.
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 7 * day], kind: .measure), [])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 30 * day], kind: .measure).map(\.isEstimated), [true])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 60 * day], kind: .measure).map(\.isEstimated), [false])
    }

    func testTheEndsOfAChartAreNeverEstimated() {
        let gaps = ChartGapRule.gaps(times: [1_000], kind: .dayPulse, window: 0...2_000)
        XCTAssertEqual(gaps, [ChartGap(start: 0, end: 1_000, isEstimated: false, reason: nil),
                              ChartGap(start: 1_000, end: 2_000, isEstimated: false, reason: nil)])
        XCTAssertEqual(ChartGapRule.gaps(times: [], kind: .dayPulse, window: 0...2_000).count, 1)
        XCTAssertEqual(ChartGapRule.gaps(times: [], kind: .dayPulse), [])
    }

    func testThinnedReadingsAreNotFullOfGaps() {
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 600, 1_200], kind: .dayPulse, spacing: 600), [])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 600, 2_400], kind: .dayPulse, spacing: 600).count, 1)
    }

    func testTheReasonIsTheFirstThatCoversHalfOfIt() {
        XCTAssertEqual(ChartGapRule.reason(from: 0, to: 100, facts: .init(offWrist: [10..<70])), .notWorn)
        XCTAssertEqual(ChartGapRule.reason(from: 0, to: 100, facts: .init(offWrist: [10..<20], emptyBattery: [0..<100])), .batteryEmpty)
        XCTAssertEqual(ChartGapRule.reason(from: 0, to: 100, facts: .init(arrivedUntil: 0)), .notSyncedYet)
        XCTAssertNil(ChartGapRule.reason(from: 0, to: 100, facts: .init(arrivedUntil: 200)))
        XCTAssertNil(ChartGapRule.reason(from: 0, to: 100, facts: .init(offWrist: [0..<20])))
        XCTAssertEqual(ChartGapRule.reason(from: 0, to: 100, facts: .init(offWrist: [0..<100], hasSource: false)), .noSource)
    }

    func testAnEstimateStaysBetweenItsReadings() {
        XCTAssertEqual(ChartGapRule.estimate(at: 50, from: (0, 60), to: (100, 70)), 65)
        XCTAssertEqual(ChartGapRule.estimate(at: -10, from: (0, 60), to: (100, 70)), 60)
        XCTAssertEqual(ChartGapRule.estimate(at: 5, from: (5, 60), to: (5, 70)), 60)
    }

    func testAnEmptyBatteryLastsUntilTheNextReading() {
        XCTAssertEqual(ChartGapRead.emptySpans([(10, 40), (20, 2), (50, 80)], until: 100), [20..<50])
        XCTAssertEqual(ChartGapRead.emptySpans([(20, 1)], until: 100), [20..<100])
        XCTAssertEqual(ChartGapRead.emptySpans([(20, nil)], until: 100), [])
    }

    // MARK: Spans

    private var berlin: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        berlin.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func key(_ d: Date) -> String {
        let c = berlin.dateComponents([.year, .month, .day, .hour], from: d)
        return "\(c.year!)-\(c.month!)-\(c.day!) \(c.hour!)"
    }

    func testAWindowCrossesMonthYearAndClockChange() {
        // Over the turn of the year.
        let turn = MetricSpan.week.window(endingOn: date(2027, 1, 3), calendar: berlin)!
        XCTAssertEqual(key(turn.lowerBound), "2026-12-28 0")
        XCTAssertEqual(key(turn.upperBound), "2027-1-3 0")
        // Over the end of February, four weeks before those.
        let feb = MetricSpan.fourWeeks.window(endingOn: date(2027, 3, 14), back: 1, calendar: berlin)!
        XCTAssertEqual(key(feb.lowerBound), "2027-1-18 0")
        XCTAssertEqual(key(feb.upperBound), "2027-2-14 0")
        // The clocks go forward on 28 March 2027 and back on 31 October: both windows begin at midnight.
        let spring = MetricSpan.week.window(endingOn: date(2027, 3, 31), calendar: berlin)!
        XCTAssertEqual(key(spring.lowerBound), "2027-3-25 0")
        let autumn = MetricSpan.week.window(endingOn: date(2027, 11, 2), calendar: berlin)!
        XCTAssertEqual(key(autumn.lowerBound), "2027-10-27 0")
        XCTAssertEqual(key(MetricSpan.day.window(endingOn: date(2027, 3, 28, 23), calendar: berlin)!.lowerBound), "2027-3-28 0")
    }

    func testWindowsLieSideBySide() {
        let now = MetricSpan.fourWeeks.window(endingOn: date(2027, 3, 31), calendar: berlin)!
        let before = MetricSpan.fourWeeks.window(endingOn: date(2027, 3, 31), back: 1, calendar: berlin)!
        XCTAssertEqual(berlin.date(byAdding: .day, value: 1, to: before.upperBound), now.lowerBound)
        XCTAssertNil(MetricSpan.all.window(endingOn: date(2027, 3, 31), calendar: berlin))
    }

    func testTheTimeBeforeEndsWithTheFirstReading() {
        let last = date(2027, 3, 31)
        XCTAssertTrue(MetricSpan.week.hasEarlier(oldest: date(2027, 3, 24), endingOn: last, back: 0, calendar: berlin))
        XCTAssertFalse(MetricSpan.week.hasEarlier(oldest: date(2027, 3, 25), endingOn: last, back: 0, calendar: berlin))
        XCTAssertFalse(MetricSpan.week.hasEarlier(oldest: nil, endingOn: last, back: 0, calendar: berlin))
        XCTAssertFalse(MetricSpan.all.hasEarlier(oldest: date(2020, 1, 1), endingOn: last, back: 0, calendar: berlin))
    }

    func testASwipeTurnsOneSpan() {
        XCTAssertEqual(MetricSpan.back(0, dx: 80, dy: 10, hasEarlier: true), 1)
        XCTAssertNil(MetricSpan.back(0, dx: 80, dy: 10, hasEarlier: false))
        XCTAssertEqual(MetricSpan.back(2, dx: -80, dy: 10, hasEarlier: true), 1)
        XCTAssertNil(MetricSpan.back(0, dx: -80, dy: 10, hasEarlier: true))
        XCTAssertNil(MetricSpan.back(0, dx: 30, dy: 0, hasEarlier: true))
        XCTAssertNil(MetricSpan.back(0, dx: 80, dy: 70, hasEarlier: true))
    }

    func testTheSwitchHasADayOnlyWhereThereIsACurve() {
        XCTAssertEqual(MetricSpan.main(hasDay: true), [.day, .week, .fourWeeks, .year])
        XCTAssertEqual(MetricSpan.main(hasDay: false), [.week, .fourWeeks, .year])
        XCTAssertEqual(MetricSpan.half.lit, .year)
        XCTAssertEqual(MetricSpan.fourWeeks.lit, .fourWeeks)
        // Every span can be reached from the page.
        XCTAssertEqual(Set(MetricSpan.main(hasDay: true) + MetricSpan.more), Set(MetricSpan.allCases))
    }

    // MARK: What is missing

    func testWhatIsMissingIsCounted() {
        XCTAssertEqual(MissingValue.resolve(.ownNights(have: 1, need: 4)), .nights(3))
        XCTAssertNil(MissingValue.resolve(.ownNights(have: 4, need: 4)))
        XCTAssertEqual(MissingValue.resolve(.days(have: 0, need: 2)), .days(2))
        XCTAssertEqual(MissingValue.resolve(.entries(have: 0, need: 1)), .entry)
        XCTAssertEqual(MissingValue.resolve(.entries(have: 1, need: 2)), .entries(1))
    }

    func testAPendingSyncComesBeforeTheCount() {
        XCTAssertEqual(MissingValue.resolve(.ownNights(have: 1, need: 4), syncPending: true), .sync)
        XCTAssertEqual(MissingValue.resolve(.ownNights(have: 1, need: 4), hasSource: false, syncPending: true), .source)
        // Nothing the strap could bring helps a value entered by hand.
        XCTAssertEqual(MissingValue.resolve(.entries(have: 0, need: 1), hasSource: false, syncPending: true), .entry)
    }

    func testNoTimeIsPromisedWithoutABasis() {
        XCTAssertEqual(MissingValue.resolve(.reading), .wearing)
        XCTAssertEqual(MissingValue.resolve(.reading, hasSource: false), .source)
    }

    func testWearIsRoundedToWhatOneCanPlanWith() {
        XCTAssertEqual(MissingValue.resolve(.wear(minutes: 7, need: 30)), .wear(minutes: 30))
        XCTAssertEqual(MissingValue.resolve(.wear(minutes: 0, need: 100)), .wear(minutes: 120))
        XCTAssertEqual(MissingValue.resolve(.wear(minutes: 29, need: 30)), .wear(minutes: 10))
        XCTAssertNil(MissingValue.resolve(.wear(minutes: 30, need: 30)))
    }
}
