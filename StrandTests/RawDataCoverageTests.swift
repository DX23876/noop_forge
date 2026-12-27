import XCTest
@testable import Strand

/// What a raw-data session says about its motion data (2026-12-27: the iPhone named no state and no way out).
final class RawDataCoverageTests: XCTestCase {
    private func coverage(_ covered: Int, of expected: Int, startup: Int = 0) -> RawDataCoverage {
        RawDataCoverage(coveredSeconds: covered, expectedSeconds: expected, startupSeconds: startup, bytes: 2_048)
    }

    func testTheFourStates() {
        XCTAssertEqual(coverage(60, of: 60).state(historyReaches: false, end: "10:15"), "Ready to export · complete")
        XCTAssertEqual(coverage(50, of: 60).state(historyReaches: true, end: "10:15"),
                       "Ready with 10 s missing · history may repair it")
        XCTAssertEqual(coverage(0, of: 60).state(historyReaches: false, end: "10:15"), "Waiting for history through 10:15")
        XCTAssertEqual(coverage(0, of: 60).state(historyReaches: true, end: "10:15"), "Ready without IMU data")
    }

    func testTheLineNamesGapsOnlyWhenThereAreSome() {
        XCTAssertNil(coverage(0, of: 60).line)
        XCTAssertFalse(coverage(60, of: 60).line?.contains("missing") ?? true)
        XCTAssertTrue(coverage(50, of: 60, startup: 1).line?.contains("10 s missing · 1 s startup") ?? false)
    }
}
