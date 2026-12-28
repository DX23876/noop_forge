import XCTest
@testable import StrandAnalytics

/// Which scale a wearer's own nights fit better for the Charge term, HRV as measured or its logarithm
/// (DX23876/noop_forge#142). The check only reports; Charge keeps its scale.
final class HRVScaleCheckTests: XCTestCase {
    /// 121 nights spread evenly over a normal distribution and taken in a fixed mixed order.
    private var normalNights: [Double] {
        (0..<121).map { i in
            let p = (Double((i * 47) % 121) + 0.5) / 121
            // Logistic approximation of the normal quantile, close enough to be symmetric.
            return log(p / (1 - p)) / 1.702
        }
    }

    func testNightsWithALongUpperTailFitTheLogarithm() throws {
        for spread in [0.3, 0.45] {
            let r = try XCTUnwrap(HRVScaleCheck.compare(normalNights.map { exp(log(45) + spread * $0) }))
            XCTAssertGreaterThan(r.skewMeasured, 0.4, "\(spread)")
            XCTAssertLessThan(abs(r.skewLog), abs(r.skewMeasured) / 2, "\(spread)")
        }
    }

    func testNightsSpreadEvenlyFitTheMeasuredValue() throws {
        let r = try XCTUnwrap(HRVScaleCheck.compare(normalNights.map { 60 + 14 * $0 }))
        XCTAssertLessThan(abs(r.skewMeasured), abs(r.skewLog))
    }

    func testTooFewNightsSayNothing() {
        XCTAssertNil(HRVScaleCheck.compare(Array(repeating: 50, count: HRVScaleCheck.minNights - 1)))
        XCTAssertNil(HRVScaleCheck.compare([]))
        XCTAssertNil(HRVScaleCheck.compare(Array(repeating: 50, count: 90)), "no spread, no skew")
    }

    func testTheLogLineNamesItsNights() throws {
        let nights: [Double?] = normalNights.map { 60 + 14 * $0 } + [nil, nil]
        let line = try XCTUnwrap(HRVScaleCheck.logLine(nights))
        XCTAssertTrue(line.hasPrefix("charge hrvScale nights="), line)
        XCTAssertNil(HRVScaleCheck.logLine([nil, 50]))
    }
}
