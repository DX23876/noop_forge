import XCTest
@testable import Strand
import StrandAnalytics

/// A feed with nothing in it is an answer. The Momentum page waited for `updatedAt` for ever, since publishing an empty
/// list over an empty list counted as no change.
@MainActor
final class MomentumStoreTests: XCTestCase {
    func testAnEmptyFirstFeedIsResolved() {
        let store = MomentumStore()
        XCTAssertNil(store.updatedAt)
        store.publish([], recentDays: [], day: "2026-12-27")
        XCTAssertNotNil(store.updatedAt)
        XCTAssertEqual(store.day, "2026-12-27")
        XCTAssertTrue(store.messages.isEmpty)
    }
}
