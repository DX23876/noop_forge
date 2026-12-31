import WhoopProtocol
import XCTest
@testable import StrandAnalytics

final class StrengthSessionHeartRateTests: XCTestCase {
    func testSoFarThinsTheLineAndScoresEverySample() {
        let samples = (0..<1_200).map { HRSample(ts: 1_000 + $0, bpm: 130 + $0 % 20) }
        let soFar = StrengthSessionHeartRate.soFar(samples, maxHR: 190, points: 240)
        XCTAssertEqual(soFar.trace.count, 240)
        XCTAssertEqual(soFar.trace.first, samples.first)
        XCTAssertEqual(soFar.strain, StrainScorer.strain(samples, maxHR: 190, lowIntensity: .counted))
        XCTAssertNotNil(soFar.strain)
    }

    func testNothingRecordedHasNoEffort() {
        let soFar = StrengthSessionHeartRate.soFar([], maxHR: 190)
        XCTAssertNil(soFar.strain)
        XCTAssertTrue(soFar.trace.isEmpty)
    }
}
