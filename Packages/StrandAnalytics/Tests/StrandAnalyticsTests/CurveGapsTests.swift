import XCTest
@testable import StrandAnalytics

final class CurveGapsTests: XCTestCase {
    private func every(_ step: Int, _ range: Range<Int>, _ v: (Int) -> Double = { _ in 60 }) -> [CurveGaps.Point] { stride(from: range.lowerBound, to: range.upperBound, by: step).map { .init(ts: $0, value: v($0)) } }
    private func kinds(_ s: [CurveGaps.Stretch]) -> [String] { s.map { "\($0.kind.rawValue) \($0.from)-\($0.to)" } }

    func testMeasuredBridgedAndEmpty() {
        // A strap: one reading a second. Two minutes missing, then twenty.
        let p = every(1, 0..<600) + every(1, 720..<1200) + every(1, 2400..<3000)
        let s = CurveGaps.lay(p, signal: .heartRate, from: 0, to: 3000)
        XCTAssertEqual(kinds(s), ["measured 0-599", "estimated 599-720", "measured 720-1199", "empty 1199-2400", "measured 2400-2999"])
        XCTAssertEqual(s[1].line, [60, 60]); XCTAssertEqual(s[3].why, .unclear)
        XCTAssertEqual(CurveGaps.measured(s), p, "an estimate never enters a calculation"); XCTAssertTrue(s[1].points.isEmpty)
    }

    func testTheRhythmIsTheCurvesOwn() {
        // A watch: five minutes apart is its rhythm and no gap; half an hour is.
        let p = every(300, 0..<3600) + every(300, 5400..<7200)
        XCTAssertEqual(kinds(CurveGaps.lay(p, signal: .heartRate, from: 0, to: 7200)), ["measured 0-3300", "empty 3300-5400", "measured 5400-6900"])
    }

    func testAKnownReasonIsNeverBridged() {
        let p = every(1, 0..<600) + every(1, 720..<1200)
        let s = CurveGaps.lay(p, signal: .heartRate, from: 0, to: 4000, known: [.init(from: 610, to: 715, why: .notWorn), .init(from: 1200, to: 4000, why: .notLoaded)])
        XCTAssertEqual(kinds(s), ["measured 0-599", "empty 599-720", "measured 720-1199", "empty 1199-4000"])
        XCTAssertEqual(s[1].why, .notWorn); XCTAssertEqual(s[3].why, .notLoaded)
        // Five minutes off the wrist in an hour without data do explain it; one second does not.
        XCTAssertNil(CurveGaps.reason(0, 3600, [.init(from: 0, to: 60, why: .notWorn)])); XCTAssertEqual(CurveGaps.reason(0, 3600, [.init(from: 0, to: 300, why: .notWorn)]), .notWorn)
    }

    func testBloodOxygenStandsAsDotsAndMovementIsNotGuessed() {
        let ox = every(1140, 0..<20_000) { _ in 96 }
        XCTAssertEqual(kinds(CurveGaps.lay(ox, signal: .bloodOxygen, from: 0, to: 20_000)).count, 1); XCTAssertFalse(CurveGaps.Signal.bloodOxygen.joins)
        XCTAssertEqual(CurveGaps.lay(every(60, 0..<600) + every(60, 780..<1200), signal: .movement, from: 0, to: 1200)[1].kind, .empty)
        XCTAssertEqual(CurveGaps.lay([], signal: .hrv, from: 0, to: 100, known: [.init(from: 0, to: 100, why: .notWorn)]), [.init(kind: .empty, from: 0, to: 100, why: .notWorn)])
    }

    func testTheLimits() {
        XCTAssertEqual(CurveGaps.Signal.allCases.map { "\($0.rawValue) \($0.bridge / 60)" }, ["heartRate 3", "hrv 5", "stress 61", "skinTemperature 20", "breathing 5", "bloodOxygen 0", "movement 0"])
    }

    /// On signals with a known correlation time the error of a bridge is what the formula says, for fast and slow ones.
    func testTheFormulaAgainstSignalsWithAKnownSpeed() throws {
        var g = SystemLikeGenerator(state: 7)
        for tau in [120.0, 360, 1200] {
            let step = 10.0, keep = exp(-step / tau)
            var x = 0.0
            let p: [CurveGaps.Point] = (0..<200_000).map { i in x = keep * x + (1 - keep * keep).squareRoot() * g.normal(); return .init(ts: i * 10, value: x) }
            for share in [0.25, 0.51, 1.5] {
                let gap = Int(tau * share)
                let got = try XCTUnwrap(CurveGaps.heldOut(p, gap: gap)), want = tanh(Double(gap) / (2 * tau)).squareRoot()
                XCTAssertEqual(got, want, accuracy: 0.05, "tau \(tau) gap \(gap)")
            }
        }
        XCTAssertNil(CurveGaps.heldOut(every(1, 0..<10), gap: 5))
    }

    func testTheWordsSurviveTheBridge() throws {
        let all: [ValueState] = [.measured, .estimated(.watch), .learning(daysLeft: 3), .wornTooLittle(secondsLeft: nil), .wornTooLittle(secondsLeft: 900), .moved, .notWorn, .neverRecorded, .notLoaded, .notConnected, .unclear]
        XCTAssertEqual(try JSONDecoder().decode([ValueState].self, from: JSONEncoder().encode(all)), all)
        XCTAssertEqual(try JSONDecoder().decode(ValueState.self, from: Data(#"{"id":"later"}"#.utf8)), .unclear)
    }
}

private struct SystemLikeGenerator {
    var state: UInt64
    mutating func unit() -> Double { state &+= 0x9E3779B97F4A7C15; var z = state; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53) }
    mutating func normal() -> Double { (-2 * log(max(unit(), 1e-300))).squareRoot() * cos(2 * .pi * unit()) }
}
