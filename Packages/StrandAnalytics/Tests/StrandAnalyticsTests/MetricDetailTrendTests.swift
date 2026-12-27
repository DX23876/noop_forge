import XCTest
@testable import StrandAnalytics

final class MetricDetailTrendTests: XCTestCase {
    private let day = 86_400.0
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func series(_ values: [Double]) -> [(date: Date, value: Double)] {
        values.enumerated().map { (now.addingTimeInterval(-Double(values.count - 1 - $0.offset) * day), $0.element) }
    }

    func testRollingMeanNeedsThreeReadingsAndDropsOldOnes() {
        let m = MetricDetailTrend.rollingMean(series([10, 20, 30, 40, 50, 60, 70, 80, 90]))
        XCTAssertEqual(m.count, 7)
        XCTAssertEqual(m.first?.value ?? 0, 20, accuracy: 1e-9)          // 10, 20, 30
        XCTAssertEqual(m.last?.value ?? 0, 60, accuracy: 1e-9)           // 30 ... 90, seven days
    }

    func testDirectionRoseFellAndSteady() {
        let rising = series((0..<30).map { 50 + Double($0) })
        XCTAssertEqual(MetricDetailTrend.direction(rising, now: now), .rose)
        XCTAssertEqual(MetricDetailTrend.direction(series(rising.map(\.value).reversed()), now: now), .fell)
        let wobble = series((0..<30).map { $0 % 2 == 0 ? 50 : 60 })
        XCTAssertEqual(MetricDetailTrend.direction(wobble, now: now), .steady)
        XCTAssertNil(MetricDetailTrend.direction(series([50, 51, 52]), now: now))
    }

    func testAPlungeOnTheLastDayIsNotSteady() {
        // Two even halves and then 20 ms down on the last day: neither "steady" nor a direction.
        let plunge = series((0..<29).map { $0 % 2 == 0 ? 76 : 80 } + [57])
        XCTAssertNil(MetricDetailTrend.direction(plunge, now: now))
    }
}

final class VitalPersonalRangeTests: XCTestCase {
    private func readings(_ values: [Double]) -> [(day: String, value: Double)] {
        values.enumerated().map { (String(format: "2026-%02d-%02d", 10 + $0.offset / 30, $0.offset % 30 + 1), $0.element) }
    }

    func testOneNightHasOneRangeWhereverItIsRead() throws {
        // 60 steady nights, then a hard drop. The range is what the nights before say, so the drop cannot widen the
        // range it is judged by, and a page reads the same edges as the Health tab's tile.
        let all = readings((0..<60).map { $0 % 2 == 0 ? 74 : 84 } + [57])
        let last = try XCTUnwrap(all.last)
        let range = try XCTUnwrap(VitalReadout.personalRange(key: "hrv", on: last.day, readings: all))
        let tile = try XCTUnwrap(VitalReadout.usualBand(
            key: "hrv", value: 57, history: VitalBands.calendarSeries(all.dropLast().map { ($0.day, Optional($0.value)) })))
        XCTAssertEqual(range.lowerBound, tile.low)
        XCTAssertEqual(range.upperBound, tile.high)
        XCTAssertEqual(range.contains(57), tile.isInside)
    }

    func testNoRangeBeforeTheUsualIsKnown() {
        let few = readings([50, 52, 48, 51, 50, 49, 53, 50])
        XCTAssertNil(VitalReadout.personalRange(key: "hrv", on: few.last!.day, readings: few))
        XCTAssertNil(VitalReadout.personalRange(key: "hrv", on: "2027-01-01", readings: few))
    }
}

final class MetricDetailRangeVerdictTests: XCTestCase {
    private func verdict(_ latest: Double, _ window: [Double]) -> MetricDetailTrend.RangeVerdict? {
        MetricDetailTrend.usualSpread(window).map { MetricDetailTrend.verdict(latest, against: $0) }
    }

    func testVerdictAgainstTheWindowSpread() {
        let window: [Double] = [40, 42, 44, 46, 48, 50, 52]   // mean 46, sd about 4.3
        XCTAssertEqual(verdict(52, window), .above)
        XCTAssertEqual(verdict(40, window), .below)
        XCTAssertEqual(verdict(47, window), .inRange)
    }

    func testNeedsAWeekAndSomeSpread() {
        XCTAssertNil(verdict(50, [40, 42, 44, 46, 48, 50]))
        XCTAssertNil(verdict(50, Array(repeating: 45, count: 7)))
    }
}
