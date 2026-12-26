import XCTest
@testable import Strand
import WhoopProtocol

/// The charging state on its two routes: a live event, and the same event travelling with history during a sync, which
/// used to leave the display empty (issue 189). The rule itself is tested in `ChargingSignalTests`.
final class FrameRouterChargingTests: XCTestCase {

    /// The captured WHOOP 5 DOUBLE_TAP(14) frame of `FrameRouterDoubleTapDedupTests`; `event_timestamp` = 1780910464.
    private let doubleTapHex = "aa0110000100208130340e008089266a3d2a000030b8df92"
    private let eventTs = 1_780_910_464

    /// That frame carrying another event: its event byte replaced and its payload CRC32 recomputed.
    private func frame(_ event: UInt8) -> [UInt8] {
        var f = stride(from: 0, to: doubleTapHex.count, by: 2).map {
            let i = doubleTapHex.index(doubleTapHex.startIndex, offsetBy: $0)
            return UInt8(doubleTapHex[i..<doubleTapHex.index(i, offsetBy: 2)], radix: 16)!
        }
        f[10] = event
        let crc = crc32(f, 8, f.count - 4)
        f.replaceSubrange(f.count - 4..<f.count, with: withUnsafeBytes(of: crc.littleEndian, Array.init))
        return f
    }
    private let chargingOn: UInt8 = 7
    private let packRemoved: UInt8 = 22

    @MainActor
    private func router() -> (LiveState, FrameRouter) {
        let live = LiveState()
        let router = FrameRouter(state: live)
        router.family = .whoop5
        return (live, router)
    }

    @MainActor
    func testALiveEventSetsTheState() {
        let (live, router) = router()
        router.handle(frame: frame(chargingOn))
        XCTAssertEqual(live.charging, true)
        live.packSocPct = 40
        router.handle(frame: frame(packRemoved))
        XCTAssertEqual(live.charging, false)
        XCTAssertNil(live.packSocPct)
    }

    @MainActor
    func testARecentEventDuringASyncSetsItAndAnOldOneDoesNot() {
        let (live, router) = router()
        router.dispatchLiveGestureIfFresh(frame: frame(chargingOn), now: eventTs + 3_600)
        XCTAssertNil(live.charging)
        router.dispatchLiveGestureIfFresh(frame: frame(chargingOn), now: eventTs + 60)
        XCTAssertEqual(live.charging, true)
    }
}
