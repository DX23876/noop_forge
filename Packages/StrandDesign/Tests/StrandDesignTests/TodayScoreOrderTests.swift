import XCTest
@testable import StrandDesign

final class TodayScoreOrderTests: XCTestCase {
    func testEveryOrderIsOfferedOnceWithTheStandardFirst() {
        XCTAssertEqual(TodayScoreOrder.all.count, 6)
        XCTAssertEqual(Set(TodayScoreOrder.all.map(TodayScoreOrder.word)).count, 6)
        XCTAssertEqual(TodayScoreOrder.all.first, TodayScoreOrder.standard)
    }

    func testAChoiceComesBackAsStored() {
        for order in TodayScoreOrder.all {
            XCTAssertEqual(TodayScoreOrder.resolve(TodayScoreOrder.word(order)), order)
        }
    }

    func testAWordThatDoesNotNameEachScoreOnceLeavesTheStandardOrder() {
        for word in [nil, "", "rest", "rest,rest,charge", "effort,charge,rest,charge", "sleep,charge,rest"] {
            XCTAssertEqual(TodayScoreOrder.resolve(word), TodayScoreOrder.standard, word ?? "nil")
        }
    }
}
