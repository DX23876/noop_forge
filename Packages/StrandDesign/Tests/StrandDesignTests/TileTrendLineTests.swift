import XCTest
@testable import StrandDesign

/// The eased tile line; Android's `KeyMetricSparkTest` holds the same figures.
final class TileTrendLineTests: XCTestCase {
    func testTheEndsStayExactAndTheMiddleIsEased() {
        let line = TileTrendLine.eased([10, 20, 10, 20, 10])
        XCTAssertEqual(line.count, 17)
        XCTAssertEqual(line.first, 10)
        XCTAssertEqual(line.last, 10)
        XCTAssertEqual(line[4], 13.75, accuracy: 1e-9)
        XCTAssertEqual(line[8], 15, accuracy: 1e-9)
        XCTAssertEqual(line[2], 11.796875, accuracy: 1e-9)
    }

    func testAFlatOrShortLineIsLeftAlone() {
        XCTAssertEqual(TileTrendLine.eased([5, 5, 5, 5, 5, 5]), Array(repeating: 5, count: 21))
        XCTAssertEqual(TileTrendLine.eased([1, 9, 2]), [1, 9, 2])
        XCTAssertEqual(TileTrendLine.eased([]), [])
    }
}
