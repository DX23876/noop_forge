import XCTest
@testable import StrandAnalytics

/// The day page's trail: what is drawn at each moment, and which rows stand along it.
final class DayTrailTests: XCTestCase {
    private let midnight = 1_798_416_000
    private func at(_ hour: Double) -> Int { midnight + Int(hour * 3600) }
    private let anchors = [50.0, 100, 120, 140, 160, 180]

    // MARK: The trail

    func testTheLineIsColdAheadOfNowAndSilentWithoutReadings() {
        let points = DayTrail.points(samples: [(ts: at(8), bpm: 50), (ts: at(8) + 300, bpm: 50)], asleep: [], from: at(8), to: at(12),
                                     now: at(10), anchors: anchors)
        XCTAssertEqual(points.first?.state, .awake)
        XCTAssertEqual(points.first?.level, 0)
        XCTAssertEqual(points.last { $0.ts < at(10) }?.state, .silent, "no reading is a gap, never a calm pulse")
        XCTAssertEqual(points.first { $0.ts >= at(10) }?.state, .ahead)
        XCTAssertNil(points.last?.level)
    }

    func testAHigherPulseIsAHigherLevelAndSleepIsMarked() {
        let samples = stride(from: at(0), to: at(12), by: 300).map { (ts: $0, bpm: $0 < at(10) ? 55.0 : 170.0) }
        let points = DayTrail.points(samples: samples, asleep: [at(0)...at(7)], from: at(0), to: at(12), now: at(12), anchors: anchors)
        XCTAssertEqual(points.first { $0.ts == at(3) }?.state, .asleep)
        XCTAssertEqual(points.first { $0.ts == at(9) }?.state, .awake)
        XCTAssertGreaterThan(points.first { $0.ts == at(11) }!.level!, 4)
        XCTAssertLessThan(points.first { $0.ts == at(9) }!.level!, 1)
    }

    // MARK: The rows

    private func rows(_ items: [DayTrail.Item], from: Double = 7, to: Double = 24, now: Double) -> [DayTrail.Row] {
        DayTrail.rows(items: items, from: at(from), to: at(to), now: at(now))
    }

    /// Whatever the day holds, the rows cover it once, in order, without a hole: the line runs through all of them.
    func testTheRowsCoverTheDayOnceInOrder() {
        var seed: UInt64 = 7
        func random(_ below: Int) -> Int { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Int(seed >> 33) % below }
        for _ in 0..<500 {
            let items = (0..<random(9)).map { n -> DayTrail.Item in
                let start = at(5) + random(20 * 3600)
                return .init(id: "\(n)", start: start, end: random(2) == 0 ? nil : start + random(3 * 3600))
            }
            let now = 7 + Double(random(18))
            let made = rows(items, now: now)
            XCTAssertEqual(made.first?.from, at(7))
            XCTAssertEqual(made.last?.to, at(24))
            for (a, b) in zip(made, made.dropFirst()) { XCTAssertEqual(a.to, b.from) }
            for row in made { XCTAssertLessThanOrEqual(row.from, row.to) }
            let shown = made.compactMap(\.itemId)
            XCTAssertEqual(Set(shown), Set(items.filter { ($0.end ?? $0.start) >= at(7) && $0.start < at(24) }.map(\.id)))
            XCTAssertEqual(shown.count, Set(shown).count)
            XCTAssertEqual(made.filter { $0.kind == .now }.count, now < 24 ? 1 : 0)
        }
    }

    func testAnEmptyStretchIsARowToLogInAndAShortOneIsNot() {
        let made = rows([.init(id: "coffee", start: at(9), end: nil), .init(id: "lunch", start: at(9.5), end: nil)], now: 24)
        XCTAssertEqual(made.map(\.kind), [.free, .item("coffee"), .item("lunch"), .free])
    }

    func testSomethingThatLastsIsAsTallAsItsTimeUpToALimit() {
        let made = rows([.init(id: "short", start: at(8), end: at(8.25)), .init(id: "sauna", start: at(10), end: at(11.5)),
                         .init(id: "tour", start: at(12), end: at(22))], now: 24)
        func height(_ id: String) -> Double { made.first { $0.itemId == id }!.minHeight }
        XCTAssertLessThan(height("short"), height("sauna"))
        XCTAssertLessThan(height("sauna"), height("tour"))
        XCTAssertLessThanOrEqual(height("tour"), DayTrail.tallest)
    }

    func testANightDoesNotPushTheDayOffTheScreen() {
        let made = rows([.init(id: "night", start: at(0), end: at(7.5))], from: 0, now: 24)
        XCTAssertLessThanOrEqual(made[0].minHeight, 140)
        XCTAssertLessThanOrEqual(made[1].minHeight, 100, "nor does an empty stretch")
    }

    func testASmallThingIsAQuietLineAndStillATarget() {
        let made = rows([.init(id: "water", start: at(9), end: nil, quiet: true), .init(id: "lunch", start: at(12), end: nil)], now: 24)
        func row(_ id: String) -> DayTrail.Row { made.first { $0.itemId == id }! }
        XCTAssertTrue(row("water").quiet)
        XCTAssertFalse(row("lunch").quiet)
        XCTAssertLessThan(row("water").minHeight, row("lunch").minHeight)
        XCTAssertGreaterThanOrEqual(row("water").minHeight, 44)
    }

    func testNowStandsBetweenWhatWasAndWhatComes() {
        let made = rows([.init(id: "bed", start: at(22.5), end: nil)], now: 15)
        XCTAssertEqual(made.map(\.kind), [.free, .now, .free, .item("bed"), .free])
        XCTAssertEqual(made.map(\.ahead), [false, false, true, true, true])
    }

    func testATapOnAnEmptyStretchPicksAQuarterHourInsideIt() {
        let row = rows([], from: 7, to: 15, now: 24)[0]
        XCTAssertEqual(DayTrail.moment(in: row, at: 0.5), at(11))
        XCTAssertEqual(DayTrail.moment(in: row, at: 0.51), at(11))
        XCTAssertEqual(DayTrail.moment(in: row, at: -1), at(7))
        XCTAssertEqual(DayTrail.moment(in: row, at: 2), at(15))
    }

    // MARK: The window and what the pulse did

    func testTheDayRunsFromFallingAsleepToFallingAsleep() {
        let nights = [at(-1)...at(7), at(23)...at(31)]
        let next = midnight + 86_400
        XCTAssertEqual(DayTrail.window(midnight: midnight, nextMidnight: next, nights: nights), at(-1)...at(23))
        XCTAssertEqual(DayTrail.window(midnight: midnight, nextMidnight: next, nights: []), midnight...next)
        XCTAssertEqual(DayTrail.window(midnight: midnight, nextMidnight: next, nights: [at(0.5)...at(8), at(25)...at(32)]), at(0.5)...at(25),
                       "a day that ran past midnight ends when it ended")
        XCTAssertEqual(DayTrail.window(midnight: midnight, nextMidnight: next, nights: [at(-1)...at(7), at(37)...at(44)]), at(-1)...next,
                       "a night of the day after next is not this day's end")
    }

    func testAroundSaysThePulseBeforeDuringAndAfterOnlyWhenMeasured() {
        let samples = stride(from: at(14), to: at(17), by: 300).map { (ts: $0, bpm: $0 < at(15) ? 60.0 : $0 < at(16) ? 90.0 : 70.0) }
        let hour = DayTrail.around(start: at(15), end: at(16), samples: samples, now: at(17))
        XCTAssertEqual(hour.before, 60)
        XCTAssertEqual(hour.during, 90)
        XCTAssertEqual(hour.after, 70)
        let moment = DayTrail.around(start: at(15), end: nil, samples: samples, now: at(17))
        XCTAssertNil(moment.during)
        XCTAssertEqual(moment.after, 90)
        XCTAssertNil(DayTrail.around(start: at(15), end: nil, samples: samples, now: at(15.25)).after, "the half hour after is not over")
        XCTAssertNil(DayTrail.around(start: at(20), end: nil, samples: samples, now: at(22)).before)
    }

    // MARK: The week and a moment between two points

    func testAWholeDayInHoursLeavesUnmeasuredHoursOpen() {
        let anchors = [50.0, 100, 120, 140, 160, 180]
        let samples = [(ts: at(3), bpm: 50.0), (ts: at(3.5), bpm: 100.0), (ts: at(18), bpm: 180.0), (ts: at(25), bpm: 180.0)]
        let hours = DayTrail.hours(samples: samples, midnight: midnight, nextMidnight: midnight + 86_400, anchors: anchors)
        XCTAssertEqual(hours.count, 24)
        XCTAssertEqual(hours[3] ?? -1, 0.5, accuracy: 0.001)
        XCTAssertEqual(hours[18], 5)
        XCTAssertNil(hours[1], "the next day's readings are not this day's")
    }

    func testALevelBetweenTwoPointsIsBetweenTheirLevels() {
        let points = [DayTrail.Point(ts: 0, level: 1, state: .awake), .init(ts: 300, level: 3, state: .awake), .init(ts: 600, level: nil, state: .ahead)]
        XCTAssertEqual(DayTrail.level(at: 150, in: points), 2)
        XCTAssertEqual(DayTrail.level(at: 400, in: points), 3)
        XCTAssertNil(DayTrail.level(at: 700, in: points))
        XCTAssertNil(DayTrail.level(at: 0, in: []))
    }

    /// Five minutes without a reading between two readings are a gap; its neighbours never fill it with a pulse.
    func testAGapBesideReadingsStaysAGap() {
        let points = DayTrail.points(samples: [(ts: 0, bpm: 60), (ts: 600, bpm: 60)], asleep: [], from: 0, to: 900, now: 900,
                                     anchors: [50, 100, 120, 140, 160, 180])
        XCTAssertEqual(points.map(\.state), [.awake, .silent, .awake])
        XCTAssertNil(points[1].level)
    }

    /// Now stands for a moment: what is close after it does not stretch it, the time between stays its own row.
    func testAShortStretchAfterNowIsItsOwnRow() {
        let rows = DayTrail.rows(items: [.init(id: "run", start: 11_200, end: 14_800)], from: 0, to: 20_000, now: 10_000)
        let now = rows.first { $0.kind == .now }
        XCTAssertEqual(now?.from, 10_000)
        XCTAssertEqual(now?.to, 10_000)
        XCTAssertTrue(rows.contains { $0.kind == .free && $0.from == 10_000 && $0.to == 11_200 && $0.ahead })
    }

    /// An average of the half hour needs at least half of it measured: three readings of five minutes, not two.
    func testAroundNeedsHalfOfTheHalfHour() {
        func around(_ count: Int) -> DayTrail.Around {
            DayTrail.around(start: 1_800, end: nil, samples: (0..<count).map { (ts: $0 * 300, bpm: 60) }, now: 10_000)
        }
        XCTAssertNil(around(2).before)
        XCTAssertEqual(around(3).before, 60)
    }
}
