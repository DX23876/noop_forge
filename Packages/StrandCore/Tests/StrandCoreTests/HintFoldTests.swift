import XCTest
@testable import StrandCore

final class HintFoldTests: XCTestCase {
    func testAWarningNeverWaitsAndDoesNotTakeThePlaceOfTheFirstHint() {
        XCTAssertEqual(HintFold.shown(present: [1, 2, 5, 8], warnings: 2), [1, 2])
        XCTAssertEqual(HintFold.shown(present: [0, 1, 4, 6], warnings: 2), [0, 1, 4])
        XCTAssertEqual(HintFold.shown(present: [0, 1], warnings: 2), [0, 1])
    }

    func testWithoutAWarningTheFirstHintStandsAlone() {
        XCTAssertEqual(HintFold.shown(present: [3, 4, 8], warnings: 2), [3])
        XCTAssertEqual(HintFold.shown(present: [], warnings: 2), [])
    }
}
