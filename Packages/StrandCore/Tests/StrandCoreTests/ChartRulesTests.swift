import XCTest
import StrandAnalytics
@testable import StrandCore

/// What a chart draws across a silence, which days a page shows and what it says about a value that is not there.
final class ChartRulesTests: XCTestCase {
    private let day = 86_400

    // MARK: Gaps

    func testNoGapWhereReadingsFollowEachOther() {
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 300, 600], kind: .pulse), [])
        XCTAssertEqual(ChartGapRule.gaps(times: [0], kind: .daily), [])
        // A day of 25 hours and a night that began later are no gap.
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 25 * 3_600, 51 * 3_600], kind: .daily), [])
    }

    /// A curve asks `CurveGaps` and nothing else: the same stretches, whatever the signal.
    func testACurveFollowsTheSharedRule() {
        let times = [0, 60, 120, 180, 360, 420, 480, 540, 1_500, 1_560]
        for kind in ChartGapKind.allCases {
            guard let signal = kind.signal else { continue }
            let laid = CurveGaps.lay(times.map { .init(ts: $0, value: 60) }, signal: signal, from: 0, to: 3_000).filter { $0.kind != .measured }
            let gaps = ChartGapRule.gaps(times: times, kind: kind, window: 0...3_000)
            XCTAssertEqual(gaps.map(\.start), laid.map(\.from), kind.rawValue)
            XCTAssertEqual(gaps.map(\.end), laid.map(\.to), kind.rawValue)
            XCTAssertEqual(gaps.map(\.isEstimated), laid.map { $0.kind == .estimated }, kind.rawValue)
        }
        // Every signal of the rule has its kind here.
        XCTAssertEqual(Set(ChartGapKind.allCases.compactMap(\.signal)), Set(CurveGaps.Signal.allCases))
    }

    func testAShortGapIsEstimatedAndALongerOneIsNot() {
        let pulse = ChartGapRule.gaps(times: [0, 60, 120, 300, 360, 6_000], kind: .pulse)
        XCTAssertEqual(pulse, [ChartGap(start: 120, end: 300, isEstimated: true, reason: nil),
                               ChartGap(start: 360, end: 6_000, isEstimated: false, reason: nil)])
        let nights = ChartGapRule.gaps(times: [0, 3 * day, 8 * day], kind: .daily)
        XCTAssertEqual(nights.map(\.isEstimated), [true, false])
    }

    func testAFewReadingsInADayAreNotJoinedByTheirOwnRhythm() {
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 4 * 3_600, 8 * 3_600], kind: .pulse, window: 0...(12 * 3_600)).map(\.start),
                       [0, 4 * 3_600, 8 * 3_600])
    }

    func testWhatADayAddsUpToIsNeverEstimated() {
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 2 * day], kind: .dailyTotal).map(\.isEstimated), [false])
        // Weigh-ins a week apart are no gap at all, a month apart is one that can be drawn across.
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 7 * day], kind: .measure), [])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 30 * day], kind: .measure).map(\.isEstimated), [true])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 60 * day], kind: .measure).map(\.isEstimated), [false])
    }

    func testTheEndsOfAChartAreNeverEstimated() {
        let gaps = ChartGapRule.gaps(times: [1_000], kind: .pulse, window: 0...2_000)
        XCTAssertEqual(gaps, [ChartGap(start: 0, end: 1_000, isEstimated: false, reason: nil),
                              ChartGap(start: 1_000, end: 2_000, isEstimated: false, reason: nil)])
        XCTAssertEqual(ChartGapRule.gaps(times: [], kind: .pulse, window: 0...2_000).count, 1)
        XCTAssertEqual(ChartGapRule.gaps(times: [], kind: .pulse), [])
    }

    func testThinnedReadingsAreNotFullOfGaps() {
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 600, 1_200], kind: .pulse, spacing: 600), [])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 600, 1_200, 3_000], kind: .pulse, spacing: 600).count, 1)
        XCTAssertEqual(ChartGapRule.joins(times: [0, 600, 1_200, 3_000], kind: .pulse), 600)
        XCTAssertEqual(ChartGapRule.joins(times: [0], kind: .pulse), 0)
    }

    func testAKnownReasonIsNamedAndNeverDrawnAcross() {
        let times = [0, 60, 120, 300, 360]
        let off = ChartGapFacts(known: [.init(from: 130, to: 290, why: .notWorn)])
        XCTAssertEqual(ChartGapRule.gaps(times: times, kind: .pulse, facts: off), [ChartGap(start: 120, end: 300, isEstimated: false, reason: .notWorn)])
        let empty = ChartGapFacts(emptyBattery: [120..<300])
        XCTAssertEqual(ChartGapRule.gaps(times: times, kind: .pulse, facts: empty), [ChartGap(start: 120, end: 300, isEstimated: false, reason: .batteryEmpty)])
        XCTAssertEqual(ChartGapRule.reason(from: 0, to: 100, facts: .init(known: [.init(from: 0, to: 100, why: .notLoaded)])), .notSyncedYet)
        XCTAssertNil(ChartGapRule.reason(from: 0, to: 100, facts: .init(known: [.init(from: 0, to: 20, why: .notWorn)])))
        XCTAssertEqual(ChartGapRule.reason(from: 0, to: 100, facts: .init(known: [.init(from: 0, to: 100, why: .notWorn)], hasSource: false)), .noSource)
    }

    /// The strap sends the pulse live while its history is still on it: the line goes on, only a real silence is named.
    func testReadingsInsideAKnownStretchStayALine() {
        let held = ChartGapFacts(known: [.init(from: 100, to: 9_000, why: .notLoaded)])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 60, 120, 180, 240, 300], kind: .pulse, facts: held), [])
        XCTAssertEqual(ChartGapRule.gaps(times: [0, 60, 120, 180, 5_000, 5_060], kind: .pulse, facts: held),
                       [ChartGap(start: 180, end: 5_000, isEstimated: false, reason: .notSyncedYet)])
    }

    func testAnEveningIsOnlyOnTheStrapWhileNothingLaterArrived() {
        let known: [CurveGaps.Known] = [.init(from: 0, to: 50, why: .notWorn), .init(from: 100, to: 200, why: .notLoaded)]
        XCTAssertEqual(ChartGapRead.stillThere(known, arrivedUntil: nil), known)
        XCTAssertEqual(ChartGapRead.stillThere(known, arrivedUntil: 90), known)
        XCTAssertEqual(ChartGapRead.stillThere(known, arrivedUntil: 150), [known[0], .init(from: 150, to: 200, why: .notLoaded)])
        XCTAssertEqual(ChartGapRead.stillThere(known, arrivedUntil: 5_000), [known[0]])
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
        XCTAssertEqual(MissingValue.resolve(.ownNights(have: 1, need: 4)), .state(.learning(daysLeft: 3), .sleep))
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

    // MARK: Against the usual

    private func days(_ count: Int, endingOn last: String, _ value: (Int) -> Double = { 100 + Double($0 % 3) }) -> [(day: String, value: Double)] {
        (0..<count).reversed().map { (JournalDayProgress.shift(last, by: -$0)!, value($0)) }
    }

    func testARunningDayIsNotJudgedAndNotPartOfTheRange() {
        // Ten finished days around 8,000 steps and 600 of them this morning.
        let readings = days(10, endingOn: "2026-05-19") { 8_000 + Double($0) * 100 } + [(day: "2026-05-20", value: 600)]
        let finished = MetricDetailTrend.usualSpread(readings.dropLast().map(\.value))
        XCTAssertEqual(UsualRange.place(latest: 600, readings: readings, key: "steps", today: "2026-05-20"), .running(finished))
        // The same row once its day is over, still without today in the range of the next one.
        XCTAssertEqual(UsualRange.place(latest: 600, readings: readings, key: "steps", today: "2026-05-21"),
                       .judged(.below, MetricDetailTrend.usualSpread(readings.map(\.value))!))
        // Yesterday shown while today already has a row: a finished day, judged against finished days.
        XCTAssertEqual(UsualRange.place(latest: 8_000, on: "2026-05-19", readings: readings, key: "steps", today: "2026-05-20"),
                       .judged(.below, finished!))
    }

    func testWhatTheNightDecidesIsJudgedAtOnce() {
        let readings = days(9, endingOn: "2026-05-19") + [(day: "2026-05-20", value: 60)]
        for key in ["recovery", "sleep_total_min", "sleep_performance", "hrv", "stress", "weight"] {
            guard case .judged(.below, _) = UsualRange.place(latest: 60, readings: readings, key: key, today: "2026-05-20") else {
                return XCTFail(key)
            }
        }
        for key in ["strain", "active_kcal", "steps_est"] {
            guard case .running = UsualRange.place(latest: 60, readings: readings, key: key, today: "2026-05-20") else { return XCTFail(key) }
        }
    }

    func testUsualCountsCalendarDays() {
        // A long pause: six readings before it are too old, three after it are too few.
        let readings = days(6, endingOn: "2026-03-10") + days(3, endingOn: "2026-05-20")
        XCTAssertEqual(UsualRange.place(latest: 100, readings: readings, key: "recovery", today: "2026-05-20"), .missing(.days(4)))
        // The first of the four weeks counts, the day before it does not.
        let month = days(29, endingOn: "2026-05-20") { $0 == 28 ? 1_000 : Double($0) }
        XCTAssertEqual(UsualRange.place(latest: 5, readings: month, key: "recovery", today: "2026-05-20"),
                       .judged(.below, MetricDetailTrend.usualSpread((0..<28).map(Double.init))!))
    }

    func testUsualWithoutSpreadOrWithABand() {
        let flat = days(10, endingOn: "2026-05-20") { _ in 50 }
        XCTAssertNil(UsualRange.place(latest: 50, readings: flat, key: "recovery", today: "2026-05-20"))
        XCTAssertEqual(UsualRange.place(latest: 50, readings: flat, key: "strain", today: "2026-05-20"), .running(nil))
        XCTAssertEqual(UsualRange.place(latest: 50, readings: [], key: "hrv", today: "2026-05-20", band: 55...60), .judged(.below, 55...60))
    }

    func testAStateBringsItsOwnWordsAndStep() {
        XCTAssertEqual(MissingValue.sync.action, .sync)
        XCTAssertEqual(MissingValue.wearing.action, .wear)
        XCTAssertEqual(MissingValue.state(.notSupported, .bloodOxygen).action, .connect)
        XCTAssertEqual(MissingValue.state(.unclear).action, .none)
        // Whatever says that something is missing has a sentence for it.
        for state in [ValueState.learning(daysLeft: 2), .notLoaded, .neverRecorded, .notWorn, .afterNight, .unclear] {
            XCTAssertNotNil(ValueStateText.sentence(state, metric: .hrv))
        }
    }
}
