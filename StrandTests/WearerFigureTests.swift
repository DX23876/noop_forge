import XCTest
@testable import Strand

final class WearerFigureTests: XCTestCase {
    func testTheProfileDecides() {
        XCTAssertEqual(WearerFigure.resolve(profileSex: "female", chosen: "male"), .female)
        XCTAssertEqual(WearerFigure.resolve(profileSex: "male", chosen: "female"), .male)
    }

    func testWithoutASexTheChoiceDecides() {
        XCTAssertEqual(WearerFigure.resolve(profileSex: "nonbinary", chosen: "female"), .female)
        XCTAssertEqual(WearerFigure.resolve(profileSex: "", chosen: ""), .male)
    }
}
