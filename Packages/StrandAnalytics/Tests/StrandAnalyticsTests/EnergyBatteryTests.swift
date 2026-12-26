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
        } + naps.map { B.Sleep(start: wake + Int($0.0 * 3_600), end: wake + Int($0.0 * 3_600 + $0.1 * 60), asleepMinutes: $0.1) }
    }
    /// Pulse a minute; `parts` are (from hour, to hour, bpm), nil bpm for a strap that is off.
    private func day(_ hours: Double, charge: Double? = 60, sleeps s: [B.Sleep]? = nil, base: Double = 80, parts: [(Double, Double, Double?)] = [],
                     stress: [(Double, Double, Double?)] = [], sex: String = "male", bedtime: Double = 16) -> Result<B.Reading, B.Missing> {
        let pulse = (0..<Int(hours * 60)).compactMap { m -> B.Pulse? in
            let h = Double(m) / 60, part = parts.last { h >= $0.0 && h < $0.1 }
            guard let bpm = part == nil ? base : part!.2 else { return nil }
            return B.Pulse(ts: wake + m * 60, bpm: bpm)
        }
        let levels = (0..<Int(hours.rounded(.up))).map { h in B.StressHour(startTs: wake + h * 3_600, level: (stress.last { Double(h) >= $0.0 && Double(h) < $0.1 }).map(\.2) ?? 1.0) }
        return B.read(.init(wakeTs: wake, charge: charge, sleeps: s ?? sleeps(), pulse: pulse, stress: levels, restingHR: 55, maxHR: 190,
                            sex: sex, bedtimeTs: wake + Int(bedtime * 3_600)), now: wake + Int(hours * 3_600))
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
            XCTAssertEqual(r.points(.awake), -100 * (B.risen(B.usualMorning, hours: h) - B.usualMorning), accuracy: 0.2)
        }
        let r = try ok(day(16))
        XCTAssertEqual(r.start, 72.6, accuracy: 0.5)
        XCTAssertEqual(r.change, -53, accuracy: 1)
        XCTAssertTrue(r.forecast.isEmpty)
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
            XCTAssertEqual(r.points(.load), -0.2 * minutes * x * 0.64 * exp(1.92 * x), accuracy: 0.6, "\(minutes) at \(bpm)")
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
        XCTAssertLessThanOrEqual(try ok(day(16, base: 57, stress: [(0, 16, 0.4)])).points(.quiet), 12, "a whole day on the sofa does not charge")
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
        let marathon = try ok(day(12, charge: 40, sleeps: sleeps(last: 4), parts: [(2, 6, 165)], stress: [(6, 12, 3)]))
        XCTAssertEqual(marathon.now, 0, accuracy: 1e-9)
        XCTAssertEqual(marathon.forecast.last?.value, 0)
        let nap = try ok(day(13, charge: 40, sleeps: sleeps(last: 4, naps: [(12, 60)]), parts: [(2, 6, 165)]))
        XCTAssertGreaterThan(nap.now, 5, "from empty it fills again")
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
        let sparse = try ok(B.read(.init(wakeTs: wake, charge: 60, sleeps: sleeps(), pulse: pulse, stress: [], restingHR: 55, maxHR: 190, sex: "male",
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
}
