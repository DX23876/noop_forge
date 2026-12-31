import XCTest
@testable import StrandAnalytics

final class EnergyBatteryTests: XCTestCase {
    /// 07:00 on a day.
    private let wake = 1_780_000_200
    private typealias B = EnergyBattery

    /// Seven nights of `hours`, the last of `last`, and naps as (hour after waking, minutes).
    private func sleeps(_ hours: Double = 8, last: Double? = nil, naps: [(Double, Double)] = []) -> [B.Sleep] {
        (0..<7).map { back in
            let end = wake - back * 86_400, h = back == 0 ? last ?? hours : hours
            return B.Sleep(start: end - Int(h * 3_600), end: end, asleepMinutes: h * 60)
        } + naps.map { (after: Double, minutes: Double) -> B.Sleep in
            let start: Double = after * 3_600
            return B.Sleep(start: wake + Int(start), end: wake + Int(start + minutes * 60), asleepMinutes: minutes)
        }
    }
    /// Pulse a minute; `parts` are (from hour, to hour, bpm), nil bpm for a strap that is off.
    private func day(_ hours: Double, charge: Double? = 60, sleeps s: [B.Sleep]? = nil, base: Double = 80, parts: [(Double, Double, Double?)] = [],
                     stress: [(Double, Double, Double?)] = [], sex: String = "male", bedtime: Double = 16, calm: Double? = 75, maxHR: Double = 190, measuredMax: Double? = nil) -> Result<B.Reading, B.Missing> {
        let pulse = (0..<Int(hours * 60)).compactMap { m -> B.Pulse? in
            let h = Double(m) / 60, part = parts.last { h >= $0.0 && h < $0.1 }
            guard let bpm = part == nil ? base : part!.2 else { return nil }
            return B.Pulse(ts: wake + m * 60, bpm: bpm)
        }
        let levels = (0..<Int(hours.rounded(.up))).map { h in B.StressHour(startTs: wake + h * 3_600, level: (stress.last { Double(h) >= $0.0 && Double(h) < $0.1 }).map(\.2) ?? 1.0) }
        return B.read(.init(wakeTs: wake, charge: charge, sleeps: s ?? sleeps(), pulse: pulse, stress: calm == nil ? [] : levels, calmPulse: calm, restingHR: 55, maxHR: maxHR,
                            measuredMaxHR: measuredMax, sex: sex, bedtimeTs: wake + Int(bedtime * 3_600)), now: wake + Int(hours * 3_600))
    }
    private func ok(_ r: Result<B.Reading, B.Missing>, file: StaticString = #filePath, line: UInt = #line) throws -> B.Reading {
        guard case .success(let v) = r else { XCTFail("\(r)", file: file, line: line); throw XCTSkip() }
        XCTAssertEqual(v.portions.reduce(0) { $0 + $1.points }, v.change, accuracy: 1e-6, "the portions add up", file: file, line: line)
        XCTAssertEqual(v.portions.reduce(0) { $0 + $1.shown }, Int(v.now.rounded()) - Int(v.start.rounded()), "as shown too", file: file, line: line)
        XCTAssertTrue((v.curve + v.forecast).allSatisfy { (0...100).contains($0.value) }, file: file, line: line)
        XCTAssertEqual(v.curve.last?.value, v.now, file: file, line: line)
        return v
    }

    func testSleepPressureFollowsThePublishedConstants() {
        XCTAssertEqual(B.risen(0, hours: 18.2), 1 - exp(-1), accuracy: 1e-12)
        XCTAssertEqual(B.slept(1, .init(start: 0, end: Int(4.2 * 3_600), asleepMinutes: 252)), exp(-1), accuracy: 1e-9)
        // The usual day closes on itself.
        XCTAssertEqual(B.risen(B.usualMorning, hours: 16), B.usualEvening, accuracy: 1e-12)
        XCTAssertEqual(B.pressure(at: wake, sleeps: sleeps()), B.usualMorning, accuracy: 0.001)
        XCTAssertEqual(B.pressure(at: wake, sleeps: []), B.usualMorning)
        // Short nights add up over a week, and a night that was not recorded does not count as a night awake.
        let one = B.pressure(at: wake, sleeps: sleeps(last: 5)), week = B.pressure(at: wake, sleeps: sleeps(5))
        XCTAssertGreaterThan(week, one); XCTAssertGreaterThan(one, B.usualMorning)
        var gap = sleeps(); gap.remove(at: 1)
        XCTAssertEqual(B.pressure(at: wake, sleeps: gap), B.usualMorning, accuracy: 0.01)
    }

    func testAnOrdinaryDayFallsWithTimeAwake() throws {
        var before = 101.0
        for h in [0.0, 1, 4, 8, 12, 16] {
            let r = try ok(day(h))
            XCTAssertLessThan(r.now, before, "\(h) h"); before = r.now
            XCTAssertEqual(r.points(.awake), -60 * (B.risen(B.usualMorning, hours: h) - B.usualMorning), accuracy: 0.2)
        }
        let r = try ok(day(16))
        XCTAssertEqual(r.start, 75.6, accuracy: 0.5)
        XCTAssertEqual(r.change, -32, accuracy: 1)
        XCTAssertTrue(r.forecast.isEmpty)
    }

    func testWhatTrainingWouldTakeIsWhatItTakes() throws {
        // An hour at 140 later today against the same day with that hour in it.
        let before = try ok(day(4)), after = try ok(day(5, parts: [(4, 5, 140)]))
        let cost = try XCTUnwrap(B.cost(minutes: 60, meanPulse: 140, restingHR: 55, maxHR: 190, sex: "male", after: before))
        XCTAssertEqual(cost, -after.points(.load), accuracy: 0.3)
        // On top of a hard morning the same hour takes less.
        let hard = try ok(day(4, parts: [(1, 3, 150)]))
        XCTAssertLessThan(try XCTUnwrap(B.cost(minutes: 60, meanPulse: 140, restingHR: 55, maxHR: 190, sex: "male", after: hard)), cost)
        XCTAssertNil(B.cost(minutes: 60, meanPulse: 80, restingHR: 55, maxHR: 190, sex: "male", after: before), "no load at that pulse")
    }

    func testTheMorningFollowsTheNightAndCharge() throws {
        var last = -1.0
        for c in stride(from: 0.0, through: 100, by: 10) { let r = try ok(day(0.5, charge: c)); XCTAssertGreaterThan(r.start, last); last = r.start }
        last = -1
        for h in [2.0, 3, 4.5, 6, 7, 8, 9.5] { let r = try ok(day(0.5, sleeps: sleeps(last: h))); XCTAssertGreaterThan(r.start, last, "\(h)"); last = r.start }
        XCTAssertEqual(try ok(day(0.5, sleeps: sleeps(last: 6))).asleepMinutes, 360)
    }

    func testLoadFollowsDurationIntensityAndBanister() throws {
        let calm = try ok(day(10, charge: 100))
        var results: [Double] = []
        for (minutes, bpm) in [(30.0, 120.0), (60, 120), (60, 150), (75, 150), (75, 165)] {
            let r = try ok(day(10, charge: 100, parts: [(4, 4 + minutes / 60, bpm)]))
            let x = (bpm - 55) / 135
            XCTAssertEqual(r.points(.load), -50 * (1 - exp(-minutes * x * 0.64 * exp(1.92 * x) / 290)), accuracy: 0.6, "\(minutes) at \(bpm)")
            XCTAssertEqual(r.now, calm.now + r.points(.load), accuracy: 0.6)
            results.append(r.now)
        }
        XCTAssertEqual(results, results.sorted(by: >))
        // A walk around the house is no load.
        XCTAssertEqual(try ok(day(10, parts: [(4, 5, 94)])).points(.load), 0)
        XCTAssertNotEqual(try ok(day(10, parts: [(4, 5, 150)], sex: "female")).points(.load), try ok(day(10, parts: [(4, 5, 150)])).points(.load))
    }

    func testStressTakesAndExertionIsNotCountedTwice() throws {
        var last = 1.0
        for level in [1.0, 1.5, 2, 2.6, 3] {
            let r = try ok(day(8, stress: [(2, 6, level)]))
            XCTAssertEqual(r.points(.stress), -2 * 4 * (level - 1), accuracy: 0.01)
            XCTAssertLessThan(r.points(.stress), last); last = r.points(.stress)
        }
        let run = try ok(day(8, parts: [(2, 6, 150)], stress: [(2, 6, 3)]))
        XCTAssertEqual(run.points(.stress), 0, "those minutes are load")
        XCTAssertEqual(try ok(day(8, stress: [(0, 8, nil)])).points(.stress), 0, "no reading, no guess")
    }

    func testQuietPhasesGiveBackALittle() throws {
        let without = try ok(day(9))
        var last = 0.0
        for minutes in [10.0, 20, 40, 60, 180] {
            let r = try ok(day(9, parts: [(5, 5 + minutes / 60, 58)], stress: [(5, 8, 0.5)]))
            if minutes < 15 { XCTAssertEqual(r.points(.quiet), 0); continue }
            XCTAssertGreaterThan(r.points(.quiet), last, "\(minutes)"); last = r.points(.quiet)
            XCTAssertEqual(r.now, without.now + r.points(.quiet), accuracy: 0.01)
        }
        let r = try ok(day(9, parts: [(5, 5.5, 58)], stress: [(5, 6, 0.5)]))
        let at = { (h: Double) in r.curve.first { $0.ts == self.wake + Int(h * 3_600) }!.value }
        XCTAssertGreaterThan(at(5.5), at(5), "the value itself rises")
        XCTAssertLessThan(at(5.5) - at(5), 4, "a little")
        XCTAssertLessThanOrEqual(try ok(day(16, base: 57, stress: [(0, 16, 0.4)])).points(.quiet), 8, "a whole day on the sofa does not charge")
        XCTAssertEqual(try ok(day(9, parts: [(5, 6, 58)], stress: [(5, 6, 1.8)])).points(.quiet), 0, "not in a tense hour")
    }

    func testANapFillsByItsLength() throws {
        let without = try ok(day(9))
        var last = 0.0
        for minutes in [20.0, 45, 90, 150] {
            let r = try ok(day(9, sleeps: sleeps(naps: [(6, minutes)]), parts: [(6, 6 + minutes / 60, nil)]))
            XCTAssertGreaterThan(r.points(.nap), last, "\(minutes)"); last = r.points(.nap)
            XCTAssertGreaterThan(r.now, without.now)
            XCTAssertEqual(r.measured, 1, accuracy: 0.001, "a nap is known time")
        }
        // Later in the day the same nap gives more, as more pressure has built up.
        XCTAssertGreaterThan(try ok(day(14, sleeps: sleeps(naps: [(12, 60)]))).points(.nap), try ok(day(14, sleeps: sleeps(naps: [(3, 60)]))).points(.nap))
        // Lying awake for half of it is worth less.
        let half = sleeps() + [B.Sleep(start: wake + 6 * 3_600, end: wake + 7 * 3_600, asleepMinutes: 30)]
        XCTAssertLessThan(try ok(day(9, sleeps: half)).points(.nap), try ok(day(9, sleeps: sleeps(naps: [(6, 60)]))).points(.nap))
    }

    func testItEndsAtZeroAndThePortionsStillAddUp() throws {
        let marathon = try ok(day(14, charge: 20, sleeps: sleeps(4), parts: [(2, 8, 170)], stress: [(8, 14, 3)]))
        XCTAssertEqual(marathon.now, 0, accuracy: 1e-9)
        XCTAssertEqual(marathon.forecast.last?.value, 0)
        let nap = try ok(day(15, charge: 20, sleeps: sleeps(4, naps: [(14, 60)]), parts: [(2, 8, 170)], stress: [(8, 14, 3)]))
        XCTAssertGreaterThan(nap.now, 4, "from empty it fills again")
        let best = try ok(day(3, charge: 100, sleeps: sleeps(11, naps: [(0.2, 160)])))
        XCTAssertLessThanOrEqual(best.now, 100)
    }

    func testAwakeForVeryLong() throws {
        let long = try ok(day(26)), usual = try ok(day(16))
        XCTAssertLessThan(long.now, usual.now)
        XCTAssertTrue(long.forecast.isEmpty)
        XCTAssertEqual(day(26, parts: [(15, 26, nil)]), .failure(.lastNight), "the strap was off overnight: probably slept")
        XCTAssertEqual(day(37), .failure(.lastNight))
    }

    func testWithoutEnoughDataThereIsNoNumber() throws {
        XCTAssertEqual(day(8, parts: [(0, 6, nil)]), .failure(.readings))
        XCTAssertEqual(day(8, charge: nil), .failure(.charge))
        XCTAssertEqual(day(8, sleeps: []), .failure(.night))
        XCTAssertEqual(day(8, sleeps: Array(sleeps().dropFirst())), .failure(.night), "the last night is missing")
        XCTAssertNoThrow(try ok(day(0.5, parts: [(0, 1, nil)])), "just up, the strap still charging")
        // An hour off costs no more than an hour.
        let off = try ok(day(8, parts: [(3, 4, nil)])), on = try ok(day(8))
        XCTAssertEqual(off.now, on.now, accuracy: 0.01)
        XCTAssertEqual(off.measured, 7.0 / 8, accuracy: 0.01)
    }

    func testAWatchWithAReadingEveryFiveMinutesReadsTheSameDay() throws {
        let dense = try ok(day(10, parts: [(4, 5, 150)]))
        let pulse = stride(from: 0, to: 600, by: 5).map { B.Pulse(ts: wake + $0 * 60, bpm: (240..<300).contains($0) ? 150 : 80) }
        let sparse = try ok(B.read(.init(wakeTs: wake, charge: 60, sleeps: sleeps(), pulse: pulse, stress: [], calmPulse: nil, restingHR: 55, maxHR: 190, sex: "male",
                                         bedtimeTs: wake + 57_600), now: wake + 36_000))
        XCTAssertEqual(sparse.measured, 1, accuracy: 0.02)
        XCTAssertEqual(sparse.now, dense.now, accuracy: 0.5)
    }

    func testTheForecastIsWhatACalmRestOfTheDayBecomes() throws {
        for h in [2.0, 7, 13] {
            let r = try ok(day(h, parts: [(1, 1.5, 150)])), end = try ok(day(16, parts: [(1, 1.5, 150)]))
            XCTAssertEqual(r.forecast.first?.value, r.now)
            XCTAssertEqual(r.forecast.last?.ts, wake + 57_600)
            XCTAssertEqual(try XCTUnwrap(r.atBedtime), end.now, accuracy: 0.1, "\(h) h")
        }
    }

    func testManyRandomDaysKeepTheRules() throws {
        var g = SystemRandomNumberGenerator()
        for _ in 0..<150 {
            let a = Double.random(in: 0...10, using: &g), b = a + Double.random(in: 0.2...3, using: &g)
            let bpm = Double.random(in: 60...188, using: &g), charge = Double.random(in: 0...100, using: &g), h = Double.random(in: 0.1...19, using: &g)
            let s = sleeps(Double.random(in: 4...9, using: &g), last: Double.random(in: 1...11, using: &g), naps: Bool.random() ? [(Double.random(in: 1...8, using: &g), 40)] : [])
            let stress = [(0.0, 20.0, Double?.some(Double.random(in: 0...3, using: &g)))]
            let r = try ok(day(h, charge: charge, sleeps: s, parts: [(a, b, bpm)], stress: stress))
            let harder = try ok(day(h, charge: charge, sleeps: s, parts: [(a, b, bpm + 2)], stress: stress))
            if bpm > 100 { XCTAssertLessThanOrEqual(harder.now, r.now + 1e-9) }
        }
    }

    // MARK: What the scale is for (written before the constants were changed)

    func testOrdinaryDaysStayClearOfBothEnds() throws {
        for charge in [50.0, 60, 70] {
            let calm = try ok(day(16, charge: charge)), hard = try ok(day(16, charge: charge, parts: [(10, 11, 150)]))
            XCTAssertGreaterThan(calm.now, 35, "a calm day after a usual night, Charge \(charge)")
            XCTAssertGreaterThan(hard.now, 20, "with an ordinary hard hour, Charge \(charge)")
            XCTAssertLessThan(hard.now, calm.now - 10, "which still shows")
        }
        // A poor night and an ordinary hour: low, not empty.
        XCTAssertGreaterThan(try ok(day(16, charge: 35, sleeps: sleeps(last: 5), parts: [(10, 11, 150)])).now, 8)
        // Near the floor only after a poor night and a very hard or very long day.
        XCTAssertLessThan(try ok(day(16, charge: 25, sleeps: sleeps(last: 4), parts: [(3, 6, 165)])).now, 5)
        XCTAssertLessThan(try ok(day(22, charge: 25, sleeps: sleeps(last: 4), parts: [(10, 11, 150)])).now, 8)
    }

    func testARestDayNeverSticksAtTheTop() throws {
        for charge in [85.0, 100] {
            for night in [8.0, 10] {
                let r = try ok(day(16, charge: charge, sleeps: sleeps(last: night), base: 60, stress: [(0, 16, 0.5)]))
                XCTAssertLessThan(r.start, 100)
                XCTAssertTrue(r.curve.allSatisfy { $0.value < 100 })
                XCTAssertLessThan(r.now, r.start - 15, "even a day on the sofa gets tiring")
            }
        }
    }

    func testFourHardDaysInARow() throws {
        var ends: [Double] = []
        // What four hard days do to the night and to Charge comes from the app; the battery starts from it.
        for (charge, night) in [(75.0, 8.0), (62, 7.5), (50, 7), (40, 7)] {
            let r = try ok(day(16, charge: charge, sleeps: sleeps(last: night), parts: [(10, 11.25, 155)]))
            XCTAssertGreaterThan(r.now, 5); ends.append(r.now)
        }
        XCTAssertEqual(ends, ends.sorted(by: >))
    }

    func testARaceDay() throws {
        let half = try ok(day(16, charge: 75, parts: [(3, 4.75, 170)])), full = try ok(day(16, charge: 75, parts: [(3, 7, 163)]))
        XCTAssertGreaterThan(half.now, 10); XCTAssertLessThan(half.now, 30)
        XCTAssertLessThan(full.now, half.now)
        XCTAssertLessThan(full.points(.load), -35)
        // More always costs more, and never more than it is allowed to.
        var last = 0.0
        for hours in [0.5, 1, 2, 4, 8, 12] {
            let r = try ok(day(14, charge: 100, parts: [(1, 1 + hours, 160)]))
            XCTAssertLessThan(r.points(.load), last); last = r.points(.load)
            XCTAssertGreaterThan(last, -50)
        }
    }

    func testANightShiftIsADayLikeAnyOther() throws {
        // Up at 14:00, working 22:00 to 06:00, no stress reading at night, asleep by day.
        let shift = try ok(day(17, stress: [(8, 17, nil)])), usual = try ok(day(17))
        XCTAssertEqual(shift.now, usual.now, accuracy: 0.01)
        // The first shift: up since 08:00, a nap before it, still up at 06:00.
        let first = try ok(day(22, sleeps: sleeps(naps: [(9, 90)]))), without = try ok(day(22))
        XCTAssertGreaterThan(first.now, without.now + 3); XCTAssertGreaterThan(without.now, 20)
    }

    func testANapDay() throws {
        let r = try ok(day(16, charge: 45, sleeps: sleeps(last: 5, naps: [(7, 80)]))), without = try ok(day(16, charge: 45, sleeps: sleeps(last: 5)))
        XCTAssertGreaterThan(r.points(.nap), 4); XCTAssertGreaterThan(r.now, without.now)
        XCTAssertLessThan(r.now, r.start, "a nap is no second night")
        XCTAssertTrue(r.stretches.contains { $0.phase == .nap && $0.end - $0.start == 4_800 })
    }

    // MARK: Stress and what comes after training

    func testWithoutTheOwnCalmPulseThereIsNoStress() throws {
        let r = try ok(day(10, stress: [(2, 8, 3)], calm: nil)), with = try ok(day(10, stress: [(2, 8, 3)]))
        XCTAssertFalse(r.stressKnown); XCTAssertEqual(r.points(.stress), 0)
        XCTAssertTrue(with.stressKnown); XCTAssertLessThan(with.points(.stress), -20)
        // Quiet needs no baseline: it is read against the resting heart rate.
        XCTAssertGreaterThan(try ok(day(10, parts: [(5, 6, 58)], calm: nil)).points(.quiet), 0)
    }

    func testThePulseComingDownAfterTrainingIsNotStress() throws {
        // An hour's run, then from 95 back to calm in 75 minutes. The hourly reading sees a tense hour in both.
        let down = (0..<15).map { n -> (Double, Double, Double?) in
            let from = 5 + Double(n) / 12
            return (from, from + 1.0 / 12, 95 - Double(n))
        }
        let r = try ok(day(9, parts: [(4, 5, 150)] + down, stress: [(4, 7, 2.5)]))
        let calm = try ok(day(9, parts: [(4, 5, 150)] + down))
        XCTAssertEqual(r.now, calm.now, accuracy: 0.8, "the hour is read again without those minutes")
        let after = try XCTUnwrap(r.stretches.first { $0.phase == .after })
        XCTAssertGreaterThanOrEqual(after.start, wake + 5 * 3_600); XCTAssertEqual(Double(after.end - after.start) / 60, 75, accuracy: 12)
        // Tension that starts once the pulse was back is stress again, and so is a pulse that never comes down.
        XCTAssertLessThan(try ok(day(12, base: 78, parts: [(4, 5, 150), (8, 10, 95)], stress: [(8, 10, 2.5)])).points(.stress), -5)
        let never = try ok(day(12, parts: [(4, 5, 150), (5, 12, 94)], stress: [(5, 12, 2.6)]))
        let phase = try XCTUnwrap(never.stretches.first { $0.phase == .after })
        XCTAssertEqual(phase.end - phase.start, 7_200, accuracy: 120); XCTAssertLessThan(never.points(.stress), -10)
        // Above the load threshold it is still counted as training: the pulse alone cannot tell a walk home from rest.
        let high = try ok(day(9, parts: [(4, 5, 150), (5, 5.5, 105)]))
        XCTAssertLessThan(high.points(.load), try ok(day(9, parts: [(4, 5, 150)])).points(.load)); XCTAssertEqual(high.points(.stress), 0)
        // Taking the stairs is no training.
        XCTAssertFalse(try ok(day(9, parts: [(4, 4.1, 120), (4.1, 5, 92)], stress: [(4, 5, 2.2)])).stretches.contains { $0.phase == .after })
    }

    // MARK: Maximum heart rate, gaps

    func testAMeasuredMaximumAboveTheProfileCounts() throws {
        let wrong = try ok(day(10, charge: 90, parts: [(4, 5, 176)], maxHR: 165)), right = try ok(day(10, charge: 90, parts: [(4, 5, 176)], maxHR: 176))
        XCTAssertEqual(wrong.measuredMaxHR, 176); XCTAssertNil(right.measuredMaxHR)
        XCTAssertEqual(wrong.now, right.now, accuracy: 1e-9)
        // Known from earlier training, without a high pulse today: the easy hour weighs less.
        let known = try ok(day(10, parts: [(4, 5, 140)], maxHR: 165, measuredMax: 188)), unknown = try ok(day(10, parts: [(4, 5, 140)], maxHR: 165))
        XCTAssertEqual(known.measuredMaxHR, 188); XCTAssertNil(unknown.measuredMaxHR)
        XCTAssertGreaterThan(known.points(.load), unknown.points(.load) + 3)
        XCTAssertNil(try ok(day(10, parts: [(4, 4.02, 180)], maxHR: 165)).measuredMaxHR, "one minute is a spike")
        XCTAssertNil(try ok(day(10, parts: [(4, 5, 215)], maxHR: 165)).measuredMaxHR, "no heart, a sensor's mistake")
        XCTAssertNil(try ok(day(10, maxHR: 190, measuredMax: 180)).measuredMaxHR, "below the profile it says nothing")
    }

    func testGapsAndLateHistoryNeverMakeItJump() throws {
        // The value may never move faster than the hardest minute of the day does.
        func steady(_ r: B.Reading, _ label: String) {
            for (a, b) in zip(r.curve, r.curve.dropFirst()) { XCTAssertLessThan(abs(a.value - b.value), 2.5, "\(label) at \((b.ts - wake) / 60) min") }
        }
        let whole = try ok(day(12, parts: [(4, 5, 150)], stress: [(7, 9, 2)]))
        steady(whole, "whole")
        var measured = 1.01
        for gap in [0.25, 1, 2, 4] {
            let r = try ok(day(12, parts: [(4, 5, 150), (6, 6 + gap, nil)], stress: [(7, 9, 2)]))
            steady(r, "gap \(gap)")
            XCTAssertLessThan(r.measured, measured); XCTAssertEqual(r.measured, 1 - gap / 12, accuracy: 0.01); measured = r.measured
            // Before the gap nothing changes, and a calm gap changes nothing at all.
            XCTAssertEqual(r.curve.prefix(72), whole.curve.prefix(72))
            XCTAssertEqual(try ok(day(12, parts: [(4, 5, 150), (10, 10 + min(2, gap), nil)])).now, try ok(day(12, parts: [(4, 5, 150)])).now, accuracy: 0.01)
        }
        // Read every minute over a restart with half an hour lost: from one reading to the next it moves by a minute's worth.
        var last: Double?
        for m in stride(from: 5 * 60, to: 8 * 60, by: 1) {
            let v = try ok(day(Double(m) / 60 + 0.001, parts: [(4, 5, 150), (6, 6.5, nil)])).now
            if let last { XCTAssertLessThan(abs(v - last), 0.4, "\(m)") }
            last = v
        }
        // Strap history that arrives late: a calm stretch changes nothing, a session exactly what the session costs.
        let missing = try ok(day(12, parts: [(4, 5, nil)])), calm = try ok(day(12)), trained = try ok(day(12, parts: [(4, 5, 150)]))
        XCTAssertEqual(missing.now, calm.now, accuracy: 0.01)
        XCTAssertEqual(trained.now - missing.now, trained.points(.load), accuracy: 0.05); steady(trained, "late")
    }

    // MARK: The picture

    func testTheBatteryShowsTheDayWithoutAGap() throws {
        let days = [day(0), day(4), day(12, parts: [(4, 5, 150)], stress: [(6, 9, 2.6)]), day(10, sleeps: sleeps(naps: [(6, 90)])), day(20), day(8, charge: 5, sleeps: sleeps(4))]
        for d in days {
            let r = try ok(d), p = r.picture
            XCTAssertEqual(p.filled, r.now / 100, accuracy: 1e-9)
            XCTAssertEqual(p.morning, r.start / 100, accuracy: 1e-9)
            XCTAssertTrue(p.used.allSatisfy { $0.share > 0 })
            // The slices fill exactly the room up to this morning's level, whatever a nap gave back.
            if !p.used.isEmpty { XCTAssertEqual(p.used.reduce(p.filled) { $0 + $1.share }, p.morning, accuracy: 1e-9) }
            if let b = p.bedtime { XCTAssertLessThanOrEqual(b, p.filled) }
            XCTAssertEqual(p.bedtime == nil, r.atBedtime == nil)
        }
        // Training takes its own slice, and a larger one the more it took.
        let trained = try ok(day(12, parts: [(4, 5, 150)])).picture, longer = try ok(day(12, parts: [(4, 7, 150)])).picture
        func load(_ p: B.Picture) -> Double { p.used.first { $0.cause == .load }?.share ?? 0 }
        XCTAssertGreaterThan(load(trained), 0); XCTAssertGreaterThan(load(longer), load(trained))
    }

    // MARK: Process C

    func testTheDayWithAndWithoutADailyRhythm() throws {
        // The three-process model adds 2.5 x cos of the clock, highest at 16:48, to a sleep process that spans about 12
        // of its points. On this scale that is a swing of 12.5 to either side.
        let r = try ok(day(16))
        func with(_ hour: Double) -> Double {
            let c = { (h: Double) -> Double in 12.5 * cos(2.0 * Double.pi * (7.0 + h - 16.8) / 24.0) }
            return r.curve.first { $0.ts == self.wake + Int(hour * 3_600) }!.value + c(hour) - c(0)
        }
        let line = [0.0, 3, 6, 9, 12, 16].map { h in "\(Int(7 + h)):00 \(Int(r.curve.first { $0.ts == self.wake + Int(h * 3_600) }!.value.rounded())) / \(Int(with(h).rounded()))" }
        print("without / with a daily rhythm: " + line.joined(separator: ", "))
        // With it the value would stand still from waking until late afternoon and then fall by a third, on a day in which
        // nothing happened, and no cause on the page could say why. Whether it is closer to how a person feels cannot be
        // told without answers from people.
        for h in [3.0, 6, 9] { XCTAssertEqual(with(h), with(0), accuracy: 3) }
        XCTAssertLessThan(with(16), with(9) - 20)
        XCTAssertLessThan(r.curve.first { $0.ts == self.wake + 9 * 3_600 }!.value, r.start - 15)
    }
}
