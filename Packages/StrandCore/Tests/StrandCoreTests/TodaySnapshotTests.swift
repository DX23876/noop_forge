import XCTest
import StrandCore
import StrandAnalytics
import WhoopStore

/// `TodaySnapshot` is the one block every Today surface reads its rings from: the Forge Today page, the home screen
/// widget and the watch. These pin the rules it was lifted from (`Repository.resolveToday` / `widgetRows`,
/// `ChargeDisplay.resolve`, `DashboardRestScore`, `TodayView.freshRestScore`, `CarriedRecovery`), so moving them
/// into the core changed no figure.
final class TodaySnapshotTests: XCTestCase {

    private func row(_ day: String, sleep: Double? = nil, efficiency: Double? = nil, hrv: Double? = nil,
                     recovery: Double? = nil, strain: Double? = nil) -> DailyMetric {
        DailyMetric(day: day, totalSleepMin: sleep, efficiency: efficiency, deepMin: nil, remMin: nil, lightMin: nil,
                    disturbances: nil, restingHr: nil, avgHrv: hrv, recovery: recovery, strain: strain,
                    exerciseCount: nil)
    }

    // MARK: - Today's row

    func testTodayRowIsTheLogicalDaysRowInTheDaytime() {
        let days = [row("2026-06-18", recovery: 60), row("2026-06-19", recovery: 70)]
        XCTAssertEqual(TodaySnapshot.resolveTodayRow(days: days, logicalKey: "2026-06-19", localKey: "2026-06-19")?.day,
                       "2026-06-19")
    }

    func testBeforeTheRolloverAScoredLocalNightWins() {
        let days = [row("2026-06-17", recovery: 60), row("2026-06-18", sleep: 420)]
        XCTAssertEqual(TodaySnapshot.resolveTodayRow(days: days, logicalKey: "2026-06-17", localKey: "2026-06-18")?.day,
                       "2026-06-18")
    }

    func testBeforeTheRolloverALocalRowWithoutANightDoesNotWin() {
        let days = [row("2026-06-17", recovery: 60), row("2026-06-18")]
        XCTAssertEqual(TodaySnapshot.resolveTodayRow(days: days, logicalKey: "2026-06-17", localKey: "2026-06-18")?.day,
                       "2026-06-17")
    }

    // MARK: - The rows off the app's pages

    func testAnUnscoredTodayCarriesTheLatestStrictlyPriorScoredRowForCharge() {
        let days = [row("2026-11-21", recovery: 55), row("2026-11-22", recovery: 61),
                    row("2026-11-23", strain: 4), row("2026-11-24", recovery: 99)]
        let rows = TodaySnapshot.resolveRows(days: days, logicalKey: "2026-11-23", localKey: "2026-11-23")
        XCTAssertEqual(rows.recoveryRow?.day, "2026-11-22")
        XCTAssertEqual(rows.metricRow?.day, "2026-11-23")
    }

    func testWithNoRowForTodayTheMetricRowFallsBackToTheCarriedRow() {
        let days = [row("2026-11-22", recovery: 61)]
        let rows = TodaySnapshot.resolveRows(days: days, logicalKey: "2026-11-23", localKey: "2026-11-23")
        XCTAssertEqual(rows.recoveryRow?.day, "2026-11-22")
        XCTAssertEqual(rows.metricRow?.day, "2026-11-22")
    }

    // MARK: - Charge

    func testAScoredTodayShowsItsOwnCharge() {
        let today = row("2026-06-19", recovery: 72)
        XCTAssertEqual(TodaySnapshot.resolveCharge(days: [today], displayDay: today, selectedDayKey: "2026-06-19",
                                            isToday: true), .scored(pct: 72))
    }

    func testAPastDayNeverCarriesNorCalibrates() {
        let past = row("2026-06-17")
        let days = [row("2026-06-16", recovery: 50), past]
        XCTAssertEqual(TodaySnapshot.resolveCharge(days: days, displayDay: past, selectedDayKey: "2026-06-17",
                                            isToday: false), .noData)
    }

    func testABrandNewWearerIsCalibratingFromZeroNights() {
        XCTAssertEqual(TodaySnapshot.resolveCharge(days: [], displayDay: nil, selectedDayKey: "2026-06-19", isToday: true),
                       .calibrating(nights: 0))
    }

    func testCarryIsAnchoredOnTodaysOwnRowKey() {
        // Seven nights with HRV so the baseline is past its seed gate and a missing Charge is a carry.
        var days = (10...16).map { row("2026-06-\($0)", hrv: 60, recovery: 50 + Double($0)) }
        let today = row("2026-06-17", sleep: 400, hrv: 58)
        days.append(today)
        let charge = TodaySnapshot.resolveCharge(days: days, displayDay: today, selectedDayKey: "2026-06-17", isToday: true)
        XCTAssertEqual(charge, .carried(pct: 66, day: "2026-06-16", anchorDay: "2026-06-17"))
        XCTAssertEqual(charge.pct, 66)
    }

    // MARK: - Carry rules

    func testCarryStalenessIsTwoDays() {
        XCTAssertFalse(TodayCarry.isStale(priorDayKey: "2026-06-17", todayKey: "2026-06-19"))
        XCTAssertTrue(TodayCarry.isStale(priorDayKey: "2026-06-16", todayKey: "2026-06-19"))
        XCTAssertFalse(TodayCarry.isStale(priorDayKey: "garbage", todayKey: "2026-06-19"))
    }

    func testLastScoredNeverPicksTodayOrAFutureRow() {
        let days = [row("2026-06-17", recovery: 50), row("2026-06-19", recovery: 70), row("2026-06-20", recovery: 80)]
        XCTAssertEqual(TodayCarry.lastScored(days: days, selectedDayKey: "2026-06-19", isToday: true,
                                             todayScored: false, isCalibrating: false)?.day, "2026-06-17")
        XCTAssertNil(TodayCarry.lastScored(days: days, selectedDayKey: "2026-06-19", isToday: true,
                                           todayScored: false, isCalibrating: true))
    }

    // MARK: - Rest

    func testAnImportedRestWinsOverEverything() {
        let rest = TodaySnapshot.resolveRest(todayKey: "2026-06-19", displayDay: nil, days: [], importedPct: 88,
                                      restTraits: .empty, series: [(day: "2026-06-19", value: 40)])
        XCTAssertEqual(rest, 88)
    }

    func testTheSeriesCarriesLastNightsRestWhileItIsFresh() {
        let series = [(day: "2026-06-18", value: 77.0)]
        XCTAssertEqual(TodaySnapshot.resolveRest(todayKey: "2026-06-19", displayDay: nil, days: [], importedPct: nil,
                                          restTraits: .empty, series: series), 77)
        XCTAssertNil(TodaySnapshot.resolveRest(todayKey: "2026-06-25", displayDay: nil, days: [], importedPct: nil,
                                        restTraits: .empty, series: series))
    }

    func testTheSeriesValueOfTodaysOwnRowWins() {
        let today = row("2026-06-19")
        let series = [(day: "2026-06-19", value: 81.0), (day: "2026-06-18", value: 50.0)]
        XCTAssertEqual(TodaySnapshot.resolveRest(todayKey: "2026-06-19", displayDay: today, days: [], importedPct: nil,
                                          restTraits: .empty, series: series), 81)
        XCTAssertEqual(TodaySnapshot.freshRest(todayValue: nil, lastDay: "2026-06-18", lastValue: 50,
                                               isTodaySelected: false, todayKey: "2026-06-19"), nil,
                       "only today carries")
    }

    func testAScoredNightIsRebuiltFromItsRowAndStoredTraits() throws {
        let night = row("2026-06-19", sleep: 450, efficiency: 0.9)
        let expected = try XCTUnwrap(AnalyticsEngine.Rest.composite(daily: night,
                                                                    inputs: RestTraitLookup.empty.inputs(forDay: night.day)))
        XCTAssertEqual(TodaySnapshot.restValue(day: night.day, days: [night], importedPct: nil, restTraits: .empty),
                       expected)
    }

    // MARK: - The snapshot

    func testTheSnapshotCombinesTheRules() {
        let days = [row("2026-06-18", recovery: 64, strain: 9), row("2026-06-19", sleep: 420, efficiency: 0.9,
                                                                      strain: 3)]
        let snap = TodaySnapshot(days: days, logicalKey: "2026-06-19", localKey: "2026-06-19", importedRest: nil,
                                 restTraits: .empty, restSeries: [])
        XCTAssertEqual(snap.todayRow?.day, "2026-06-19")
        XCTAssertEqual(snap.recoveryRow?.day, "2026-06-18")
        XCTAssertEqual(snap.metricRow?.day, "2026-06-19")
        XCTAssertEqual(snap.charge, TodaySnapshot.resolveCharge(days: days, displayDay: snap.todayRow,
                                                         selectedDayKey: "2026-06-19", isToday: true))
        XCTAssertEqual(snap.rest, TodaySnapshot.restValue(day: "2026-06-19", days: days, importedPct: nil,
                                                          restTraits: .empty))
        XCTAssertEqual(snap.storedEffort, 3)
        XCTAssertEqual(snap.effort(live: 5), 5, "the live figure raises the ring")
        XCTAssertEqual(snap.effort(live: 1), 3, "and never pulls it under the stored row")
        XCTAssertEqual(snap.effort(live: nil), 3)
    }

    func testBeforeTheRolloverTheLocalRowLendsNoStoredEffort() {
        let days = [row("2026-06-17", recovery: 60, strain: 12), row("2026-06-18", sleep: 420, strain: 2)]
        let snap = TodaySnapshot(days: days, logicalKey: "2026-06-17", localKey: "2026-06-18", importedRest: nil,
                                 restTraits: .empty, restSeries: [])
        XCTAssertEqual(snap.todayRow?.day, "2026-06-18")
        XCTAssertNil(snap.storedEffort)
        XCTAssertEqual(snap.effort(live: 7), 7)
    }
}
