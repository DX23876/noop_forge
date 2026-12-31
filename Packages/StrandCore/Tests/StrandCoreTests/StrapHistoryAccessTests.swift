import XCTest
@testable import StrandCore

final class StrapHistoryAccessTests: XCTestCase {
    private let now = 1_800_000_000

    /// An offload has ended on this link and nothing ever arrived, unless a test says otherwise.
    private func assess(isWhoop5: Bool, lockState: String?, historyEmpty: Bool, firmware: String?,
                        arrivedAt: Int? = nil, asked: Bool = true) -> StrapHistoryAccess {
        StrapHistoryAccess.assess(isWhoop5: isWhoop5, lockState: lockState, historyEmpty: historyEmpty, firmware: firmware,
                                  arrivedAt: arrivedAt, asked: asked, now: now)
    }

    /// The tester's strap (2026-12-28): the hello said locked while its night had just been stored.
    func testHistoryThatArrivedOutranksTheLockByte() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: false, firmware: "50.43.1.0", arrivedAt: now - 60), .open)
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: false, firmware: nil, arrivedAt: now - 30 * 3_600), .open)
        // The version's caution goes too: what it warns of did not happen.
        XCTAssertEqual(assess(isWhoop5: true, lockState: nil, historyEmpty: false, firmware: "50.43.1.0", arrivedAt: now - 60), .open)
    }

    func testAStrapThatLockedLaterIsStillNamed() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: false, firmware: nil, arrivedAt: now - 48 * 3_600), .locked)
    }

    func testTheLockByteWaitsForTheFirstOffload() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: false, firmware: nil, asked: false), .mayLock)
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: true, firmware: nil, asked: false), .locked)
    }

    func testTwoEmptyOffloadsAfterAnArrivalAreNotALock() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: true, firmware: nil, arrivedAt: now - 3_600), .heldBack)
    }

    func testTheStrapsOwnWordWins() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: false, firmware: "50.43.1.0"), .locked)
        XCTAssertEqual(assess(isWhoop5: true, lockState: "unlocked", historyEmpty: false, firmware: "50.44.1.0"), .open)
    }

    /// The tester's 5.0 on 50.42.1.0 (2026-12-31) called itself locked and synced. One that really sends nothing is
    /// still reported, by what it did.
    func testAFirmwareFromBeforeTheLockIsNotCalledLocked() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: false, firmware: "50.42.1.0"), .open)
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: false, firmware: "50.42.1.0", asked: false), .open)
        XCTAssertEqual(assess(isWhoop5: true, lockState: "locked", historyEmpty: true, firmware: "50.42.1.0"), .heldBack)
    }

    func testAnEmptyHistoryIsReportedEvenWhenUnlocked() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: "unlocked", historyEmpty: true, firmware: nil), .heldBack)
        XCTAssertEqual(assess(isWhoop5: true, lockState: nil, historyEmpty: true, firmware: "50.38.1.0"), .heldBack)
    }

    func testTheVersionOnlyRaisesACaution() {
        XCTAssertEqual(assess(isWhoop5: true, lockState: nil, historyEmpty: false, firmware: "50.43.1.0"), .mayLock)
        XCTAssertEqual(assess(isWhoop5: true, lockState: "not_initialised", historyEmpty: false, firmware: "50.44.1.0"), .mayLock)
        XCTAssertEqual(assess(isWhoop5: true, lockState: nil, historyEmpty: false, firmware: "50.42.0.0"), .open)
        XCTAssertEqual(assess(isWhoop5: true, lockState: nil, historyEmpty: false, firmware: nil), .open)
    }

    func testAWhoop4IsNeverWarned() {
        XCTAssertEqual(assess(isWhoop5: false, lockState: "locked", historyEmpty: true, firmware: "50.43.1.0"), .open)
    }
}
