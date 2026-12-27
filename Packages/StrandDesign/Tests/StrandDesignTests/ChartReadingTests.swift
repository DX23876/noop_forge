#if !os(watchOS)
import XCTest
import SwiftUI
@testable import StrandDesign

/// Reading a chart: which place answers a finger, what a move is felt as and what a gap says. The same cases stand in
/// Android's `ForgeChartReadingMathTest`.
final class ChartReadingTests: XCTestCase {
    private func spots(_ at: [Double], gaps: [ChartGapMark] = []) -> [ChartSpot] {
        ChartReadingMath.spots(at.map { ($0, $0) }, gaps: gaps)
    }

    func testTheNearestReadingAnswersAndTheEarlierOfTwo() {
        let s = spots([0, 10, 20])
        XCTAssertEqual(ChartReadingMath.spot(at: 4, in: s), 0)
        XCTAssertEqual(ChartReadingMath.spot(at: 5, in: s), 0)
        XCTAssertEqual(ChartReadingMath.spot(at: 6, in: s), 1)
    }

    func testBeyondTheEndsTheEndsAnswer() {
        let s = spots([0, 10, 20])
        XCTAssertEqual(ChartReadingMath.spot(at: -50, in: s), 0)
        XCTAssertEqual(ChartReadingMath.spot(at: 500, in: s), 2)
    }

    func testOneReadingAndNone() {
        XCTAssertEqual(ChartReadingMath.spot(at: 99, in: spots([10])), 0)
        XCTAssertNil(ChartReadingMath.spot(at: 1, in: []))
        XCTAssertNil(ChartReadingMath.spot(at: .nan, in: spots([1])))
    }

    func testAShortGapReadsAsEstimatesBetweenItsReadings() {
        let s = spots([0, 30], gaps: [ChartGapMark(from: 0, to: 30, isEstimated: true, note: "estimated", step: 10)])
        XCTAssertEqual(s.map(\.at), [0, 10, 20, 30])
        XCTAssertEqual(s.map(\.value), [0, 10, 20, 30])
        XCTAssertEqual(s.map(\.note), [nil, "estimated", "estimated", nil])
        XCTAssertEqual(s.map(\.point), [0, nil, nil, 1])
        XCTAssertEqual(ChartReadingMath.spot(at: 11, in: s), 1)
    }

    func testALongGapHasNoValueAndSaysWhy() {
        let s = spots([0, 100], gaps: [ChartGapMark(from: 0, to: 100, isEstimated: false, note: "Strap not worn")])
        XCTAssertEqual(s.count, 3)
        XCTAssertNil(s[1].value)
        for x in [6.0, 30, 50, 94] { XCTAssertEqual(ChartReadingMath.spot(at: x, in: s), 1, "\(x)") }
        // The readings at its ends stay reachable.
        XCTAssertEqual(ChartReadingMath.spot(at: 3, in: s), 0)
        XCTAssertEqual(ChartReadingMath.spot(at: 98, in: s), 2)
    }

    func testAnOpenGapAtTheEndHasNoEstimate() {
        let s = spots([0, 10], gaps: [ChartGapMark(from: 10, to: 50, isEstimated: true, note: "estimated")])
        XCTAssertNil(s.last?.value)
        let empty = ChartReadingMath.spots([], gaps: [ChartGapMark(from: 0, to: 50, isEstimated: false, note: "No data")])
        XCTAssertEqual(ChartReadingMath.spot(at: 20, in: empty), 0)
    }

    func testSlotsForBarsAndTheirAxis() {
        XCTAssertEqual(ChartReadingMath.slot(at: 0, width: 100, count: 4), 0)
        XCTAssertEqual(ChartReadingMath.slot(at: 99, width: 100, count: 4), 3)
        XCTAssertEqual(ChartReadingMath.slot(at: 100, width: 100, count: 4), 3)
        XCTAssertEqual(ChartReadingMath.slot(at: 10, width: 120, inset: 20, count: 4), 0)
        XCTAssertEqual(ChartReadingMath.slot(at: 46, width: 120, inset: 20, count: 4), 1)
        XCTAssertNil(ChartReadingMath.slot(at: 10, width: 100, count: 0))
        XCTAssertNil(ChartReadingMath.slot(at: 10, width: 0, count: 4))
    }

    func testRightToLeftCountsFromTheOtherSide() {
        XCTAssertEqual(ChartReadingMath.slot(at: 1, width: 100, count: 4, rightToLeft: true), 3)
        XCTAssertEqual(ChartReadingMath.slot(at: 99, width: 100, count: 4, rightToLeft: true), 0)
        XCTAssertEqual(ChartReadingMath.edgePoint(at: 0, width: 100, count: 5, rightToLeft: true), 4)
    }

    func testALineFromEdgeToEdge() {
        XCTAssertEqual(ChartReadingMath.edgePoint(at: 0, width: 100, count: 5), 0)
        XCTAssertEqual(ChartReadingMath.edgePoint(at: 13, width: 100, count: 5), 1)
        XCTAssertEqual(ChartReadingMath.edgePoint(at: 100, width: 100, count: 5), 4)
        XCTAssertEqual(ChartReadingMath.edgePoint(at: 70, width: 100, count: 1), 0)
    }

    func testWhatAMoveIsFeltAs() {
        XCTAssertEqual(ChartReadingMath.felt(from: nil, to: 3, count: 7), .engage)
        XCTAssertEqual(ChartReadingMath.felt(from: 3, to: 4, count: 7), .tick)
        XCTAssertEqual(ChartReadingMath.felt(from: 5, to: 6, count: 7), .edge)
        XCTAssertEqual(ChartReadingMath.felt(from: 1, to: 0, count: 7), .edge)
        XCTAssertNil(ChartReadingMath.felt(from: 4, to: 4, count: 7))
    }

    func testVoiceOverStepsFromTheNewest() {
        XCTAssertEqual(ChartReadingMath.stepped(from: nil, by: -1, count: 7), 5)
        XCTAssertEqual(ChartReadingMath.stepped(from: 6, by: 1, count: 7), 6)
        XCTAssertEqual(ChartReadingMath.stepped(from: 0, by: -1, count: 7), 0)
        XCTAssertNil(ChartReadingMath.stepped(from: nil, by: 1, count: 0))
    }

    @MainActor
    func testLettingGoGoesBackToTheNewest() {
        let reader = ChartReader()
        reader.read(2, count: 7, felt: true)
        XCTAssertEqual(reader.index, 2)
        XCTAssertTrue(ChartReader.isHeld)
        reader.end()
        XCTAssertNil(reader.index)
        // A page that turns by swiping still waits a moment, so the end of a reading is no swipe.
        XCTAssertTrue(ChartReader.isHeld)
    }

    @MainActor
    func testStepsGoOnFromTheLastOne() {
        let reader = ChartReader()
        reader.step(-1, count: 7)
        reader.step(-1, count: 7)
        XCTAssertEqual(reader.index, 4)
        XCTAssertEqual(reader.place, 4)
        // A finger, or letting go, forgets where VoiceOver stood.
        reader.end()
        XCTAssertNil(reader.place)
        reader.step(-1, count: 7)
        XCTAssertEqual(reader.index, 5)
    }

    func testAStretchIsTheNumberOfGapsBeforeIt() {
        let gap = ChartGapMark(from: 100, to: 500, isEstimated: false, note: "")
        XCTAssertEqual([0.0, 100, 500, 600].map { TrendChart.stretch(Date(timeIntervalSince1970: $0), over: [gap]) }, ["0", "0", "1", "1"])
    }

    func testALineBreaksAtAGapAndKeepsItsColourName() {
        let day = 86_400.0
        let points = [0.0, 1, 5, 6].map { TrendPoint(date: Date(timeIntervalSince1970: $0 * day), value: $0, segment: "a") }
        let gap = ChartGapMark(from: day, to: 5 * day, isEstimated: true, note: "estimated", step: day)
        let broken = TrendChart.broken(points, at: [gap])
        XCTAssertEqual(broken.map(\.segment).first, "a")
        XCTAssertEqual(Set(broken.map(\.segment)).count, 2)
        XCTAssertEqual(TrendChart.bridges(points, over: [gap]).first?.ends.map(\.value), [1, 5])
        XCTAssertEqual(TrendChart.broken(points, at: []).map(\.segment), points.map(\.segment))
    }

    func testACompanionKeepsItsOwnScaleAndItsBreaks() {
        let at = { (s: Double) in Date(timeIntervalSince1970: s) }
        let c = ChartCompanion(name: "Breathing", points: [TrendPoint(date: at(0), value: 12), TrendPoint(date: at(60), value: 16),
                                                           TrendPoint(date: at(900), value: 14)],
                               color: .blue, joins: 120) { String(Int($0.rounded())) }
        XCTAssertEqual(c.stretches.map(\.count), [2, 1])
        XCTAssertEqual(c.share(14), 0.5, accuracy: 0.001)
        XCTAssertEqual(c.said(at: at(70)), "Breathing 16")
        XCTAssertNil(c.said(at: at(400)))
        XCTAssertEqual(ChartCompanion.scale([5, 5]), 4...6)
        XCTAssertEqual(ChartCompanion.scale([]), 0...1)
    }
}
#endif
