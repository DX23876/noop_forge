import XCTest
@testable import StrandCore

/// #96: the wearer orders and hides the Training tab's sections. One rule for both platforms: a stored layout is
/// read back leniently, new sections appear where the default puts them, and the start button is not a section.
final class TrainingTabLayoutTests: XCTestCase {
    func testNothingStoredGivesTheDefaultOrderAllShown() {
        let layout = TrainingTabLayout.resolve(order: nil, hidden: nil)
        XCTAssertEqual(layout.order, TrainingTabLayout.Section.allCases)
        XCTAssertEqual(layout.visible, TrainingTabLayout.Section.allCases)
        XCTAssertTrue(layout.isDefault)
    }

    func testStoredOrderAndHiddenAreKept() {
        let layout = TrainingTabLayout.resolve(order: ["week", "muscles", "plans", "advice", "library", "body"],
                                               hidden: ["advice"])
        XCTAssertEqual(layout.order, [.week, .muscles, .plans, .advice, .library, .body])
        XCTAssertEqual(layout.visible, [.week, .muscles, .plans, .library, .body])
        XCTAssertFalse(layout.isDefault)
    }

    func testUnknownAndDoubledNamesAreDroppedAndMissingOnesFollowTheirDefaultNeighbour() {
        // "library" and "body" are missing (say, added after the wearer edited): each goes right after the section
        // that precedes it in the default order.
        let layout = TrainingTabLayout.resolve(order: ["week", "gone", "plans", "week", "advice", "muscles"], hidden: ["gone"])
        XCTAssertEqual(layout.order, [.week, .plans, .library, .advice, .muscles, .body])
        XCTAssertTrue(layout.hidden.isEmpty)
    }

    func testMovingAndHidingRoundTripThroughTheStoredForm() {
        var layout = TrainingTabLayout.resolve(order: nil, hidden: nil)
        layout.move(fromOffsets: IndexSet(integer: 4), toOffset: 0)   // body to the top
        layout.setHidden(.muscles, true)
        let again = TrainingTabLayout.resolve(order: layout.storedOrder, hidden: layout.storedHidden)
        XCTAssertEqual(again, layout)
        XCTAssertEqual(again.visible.first, .body)
        XCTAssertFalse(again.visible.contains(.muscles))
    }

    func testEverySectionCanBeHiddenAndResetRestoresTheDefault() {
        var layout = TrainingTabLayout.resolve(order: nil, hidden: nil)
        for s in TrainingTabLayout.Section.allCases { layout.setHidden(s, true) }
        XCTAssertTrue(layout.visible.isEmpty)
        layout = .standard
        XCTAssertTrue(layout.isDefault)
    }
}
