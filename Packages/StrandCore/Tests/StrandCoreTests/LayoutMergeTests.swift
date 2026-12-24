import XCTest
@testable import StrandCore

final class LayoutMergeTests: XCTestCase {
    private func restore(_ base: [String], _ full: [String]) -> [String] {
        LayoutMerge.restore(base: base, full: full, id: { $0 }, hidden: { $0.hasPrefix("x") })
    }

    func testAnUntouchedCopyGivesTheWholeListBack() {
        XCTAssertEqual(restore(["a", "b", "c"], ["x1", "a", "x2", "b", "c", "x3"]), ["x1", "a", "x2", "b", "c", "x3"])
    }

    func testTheCopysOrderWinsAndHiddenOnesFollowTheirNeighbour() {
        // An older build moved c to the front and removed b.
        XCTAssertEqual(restore(["c", "a"], ["a", "x1", "b", "x2", "c"]), ["c", "a", "x1", "x2"])
    }

    func testAWidgetAddedByAnOlderBuildStays() {
        XCTAssertEqual(restore(["a", "b", "n"], ["a", "x1", "b"]), ["a", "x1", "b", "n"])
    }

    func testAnEmptiedCopyKeepsOnlyTheHiddenOnes() {
        XCTAssertEqual(restore([], ["a", "x1", "b", "x2"]), ["x1", "x2"])
    }

    func testNothingIsRepeated() {
        XCTAssertEqual(restore(["a", "x1"], ["x1", "a", "x1"]), ["a", "x1"])
    }
}
