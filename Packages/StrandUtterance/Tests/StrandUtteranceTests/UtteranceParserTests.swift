import XCTest
@testable import StrandUtterance

final class UtteranceParserTests: XCTestCase {
    func testEmptySentenceGivesNothing() {
        XCTAssertFalse(UtteranceParser.parse("   ", locale: "de-DE").isUsable)
    }
}
