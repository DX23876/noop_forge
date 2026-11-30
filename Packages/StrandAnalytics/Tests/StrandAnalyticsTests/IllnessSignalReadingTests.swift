import XCTest
import WhoopStore
@testable import StrandAnalytics

/// Pins the shared illness reading and its cycle context (phase 3, Q70): the wearer's own second-half rise is taken
/// off only with two earlier cycles, inside the expected cycle, under the offset plus a margin, and never while HRV
/// or respiration fire as well.
final class IllnessSignalReadingTests: XCTestCase {

    private func day(_ i: Int, rhr: Int, hrv: Double, temp: Double, resp: Double = 14) -> DailyMetric {
        DailyMetric(day: CyclePhaseEngine.shiftDay("2026-01-01", by: i)!, totalSleepMin: 420, efficiency: 0.9,
                    deepMin: 80, remMin: 90, lightMin: 250, disturbances: 1, restingHr: rhr, avgHrv: hrv,
                    recovery: 60, strain: 10, exerciseCount: nil, skinTempDevC: temp, respRateBpm: resp)
    }

    /// 40 calm nights with a little spread, then two nights where temperature and resting HR rise.
    private func history(rise rhrUp: Int, tempUp: Double, hrvDrop: Double = 0, respUp: Double = 0) -> [DailyMetric] {
        var days: [DailyMetric] = []
        for i in 0..<40 {
            let rhr: Int = 54 + i % 3
            let hrv: Double = 58 + Double(i % 5)
            let temp: Double = Double(i % 3 - 1) * 0.05
            let resp: Double = 14 + Double(i % 3) * 0.2
            days.append(day(i, rhr: rhr, hrv: hrv, temp: temp, resp: resp))
        }
        for i in 40..<42 {
            days.append(day(i, rhr: 55 + rhrUp, hrv: 60 - hrvDrop, temp: tempUp, resp: 14 + respUp))
        }
        return days
    }

    private let offset = IllnessSignalReading.LutealOffset(skinTempC: 0.8, restingHR: 7, cycles: 3)
    private func luteal(day: Int? = 22, length: Int? = 28, offset o: IllnessSignalReading.LutealOffset? = nil) -> IllnessSignalReading.CycleState {
        .init(inSecondHalf: true, cycleDay: day, expectedLength: length, offset: o ?? offset)
    }

    func testWithoutCycleContextTheSignalsAreReadAsTheyAre() {
        let out = IllnessSignalReading.evaluate(history(rise: 8, tempUp: 0.9), context: .init())
        XCTAssertNotNil(out)
        XCTAssertFalse(out!.cycleAdjusted)
        XCTAssertNotEqual(out!.result.level, .quiet)
        XCTAssertEqual(out!.prepared.deltas.restingHRUp.map { $0 >= 7 }, true)
    }

    func testTheWearersOwnRiseIsTakenOffInTheSecondHalf() {
        let days = history(rise: 8, tempUp: 0.9)
        let raw = IllnessSignalReading.evaluate(days, context: .init())!
        let adjusted = IllnessSignalReading.evaluate(days, context: .init(), cycle: luteal())!
        XCTAssertTrue(adjusted.cycleAdjusted)
        XCTAssertLessThan(IllnessSignalReading.rank(adjusted.result.level), IllnessSignalReading.rank(raw.result.level))
    }

    func testNeverWithoutTwoEarlierCycles() {
        let few = IllnessSignalReading.LutealOffset(skinTempC: 0.8, restingHR: 7, cycles: 1)
        XCTAssertFalse(IllnessSignalReading.evaluate(history(rise: 8, tempUp: 0.9), context: .init(),
                                                     cycle: luteal(offset: few))!.cycleAdjusted)
        XCTAssertFalse(IllnessSignalReading.evaluate(history(rise: 8, tempUp: 0.9), context: .init(),
                                                     cycle: .init(inSecondHalf: true, cycleDay: 22, expectedLength: 28,
                                                                  offset: nil))!.cycleAdjusted)
    }

    func testNeverPastTheExpectedPeriodOrOutsideTheSecondHalf() {
        let days = history(rise: 8, tempUp: 0.9)
        XCTAssertFalse(IllnessSignalReading.evaluate(days, context: .init(), cycle: luteal(day: 33))!.cycleAdjusted)
        var follicular = luteal(); follicular.inSecondHalf = false
        XCTAssertFalse(IllnessSignalReading.evaluate(days, context: .init(), cycle: follicular)!.cycleAdjusted)
    }

    func testNeverAboveTheOwnOffsetPlusAMargin() {
        XCTAssertFalse(IllnessSignalReading.evaluate(history(rise: 14, tempUp: 0.9), context: .init(),
                                                     cycle: luteal())!.cycleAdjusted)
        XCTAssertFalse(IllnessSignalReading.evaluate(history(rise: 8, tempUp: 1.4), context: .init(),
                                                     cycle: luteal())!.cycleAdjusted)
    }

    func testNeverWhenHRVOrRespirationFireToo() {
        XCTAssertFalse(IllnessSignalReading.evaluate(history(rise: 8, tempUp: 0.9, hrvDrop: 25), context: .init(),
                                                     cycle: luteal())!.cycleAdjusted)
        XCTAssertFalse(IllnessSignalReading.evaluate(history(rise: 8, tempUp: 0.9, respUp: 4), context: .init(),
                                                     cycle: luteal())!.cycleAdjusted)
    }

    func testTheOffsetIsLearnedFromCompletedCycles() {
        // Three 28-day cycles: follicular nights at 0 °C and 55 bpm, luteal nights at +0.4 °C and 58 bpm.
        var days: [DailyMetric] = []
        var cycles: [CycleTrainingPattern.Cycle] = []
        for c in 0..<4 {
            let start = CyclePhaseEngine.shiftDay("2026-01-01", by: c * 28)!
            cycles.append(.init(start: start, shift: CyclePhaseEngine.shiftDay(start, by: 14), periodDays: 5))
            for d in 0..<28 {
                let luteal = d >= 16
                days.append(day(c * 28 + d, rhr: luteal ? 58 : 55, hrv: 60, temp: luteal ? 0.4 : 0))
            }
        }
        let o = IllnessSignalReading.lutealOffset(days: days, cycles: cycles)
        XCTAssertEqual(o?.cycles, 3)
        XCTAssertEqual(o?.skinTempC ?? 0, 0.4, accuracy: 0.001)
        XCTAssertEqual(o?.restingHR ?? 0, 3, accuracy: 0.001)
        XCTAssertNil(IllnessSignalReading.lutealOffset(days: days, cycles: Array(cycles.prefix(2))))
    }
}
