import XCTest
@testable import StrandDesign

/// Menu symbols take their colour by position (2026-12-18). Pins the order Android mirrors, the wrap after
/// ten, the clamp for a negative index, and that ten neighbours never share a colour.
final class MenuHuesTests: XCTestCase {
    func testOrderIsTheOwnersSequence() {
        XCTAssertEqual(MenuHues.order, [.blue, .orange, .green, .pink, .indigo, .teal, .red, .purple, .brown, .mint])
    }

    func testIndexWrapsAfterTen() {
        XCTAssertEqual(MenuHues.role(at: 0), .blue)
        XCTAssertEqual(MenuHues.role(at: 9), .mint)
        XCTAssertEqual(MenuHues.role(at: 10), .blue)
        XCTAssertEqual(MenuHues.role(at: 21), .orange)
    }

    func testNegativeIndexClampsToFirst() {
        XCTAssertEqual(MenuHues.role(at: -1), .blue)
        XCTAssertEqual(MenuHues.role(at: -25), .blue)
    }

    func testTenRowsNeverRepeat() {
        let roles = (0..<10).map { MenuHues.role(at: $0) }
        XCTAssertEqual(Set(roles.map(\.rawValue)).count, 10)
        XCTAssertFalse(roles.contains(.gray))
    }
}
