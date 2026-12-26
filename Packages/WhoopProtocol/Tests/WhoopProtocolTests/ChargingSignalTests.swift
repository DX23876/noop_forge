import XCTest
@testable import WhoopProtocol

/// The same cases as the Kotlin `ChargingSignalTest`.
final class ChargingSignalTests: XCTestCase {
    private let now = 1_798_300_000

    func testWhatEachEventStates() {
        XCTAssertEqual(ChargingSignal.stated(event: "BATTERY_LEVEL(3)", chargerFlag: 1), true)
        XCTAssertEqual(ChargingSignal.stated(event: "BATTERY_LEVEL(3)", chargerFlag: 0), false)
        XCTAssertNil(ChargingSignal.stated(event: "BATTERY_LEVEL(3)", chargerFlag: nil))
        XCTAssertEqual(ChargingSignal.stated(event: "STRAP_CONDITION_REPORT(29)", chargerFlag: 1), true)
        XCTAssertEqual(ChargingSignal.stated(event: "CHARGING_ON(7)", chargerFlag: nil), true)
        XCTAssertEqual(ChargingSignal.stated(event: "CHARGING_OFF(8)", chargerFlag: nil), false)
        XCTAssertEqual(ChargingSignal.stated(event: "BATTERY_PACK_CONNECTED(21)", chargerFlag: nil), true)
        XCTAssertEqual(ChargingSignal.stated(event: "BATTERY_PACK_REMOVED(22)", chargerFlag: nil), false)
        XCTAssertNil(ChargingSignal.stated(event: "WRIST_ON(9)", chargerFlag: 1))
    }

    func testAnEventOfThisMomentCountsWhileHistoryIsCopied() {
        var signal = ChargingSignal()
        XCTAssertEqual(signal.read(event: "CHARGING_ON(7)", chargerFlag: nil, eventAt: now - 2, withHistory: true, strapNow: now), true)
    }

    func testOldOrUndatedHistoryNeverMovesTheDisplay() {
        var signal = ChargingSignal()
        XCTAssertNil(signal.read(event: "CHARGING_ON(7)", chargerFlag: nil, eventAt: now - 601, withHistory: true, strapNow: now))
        XCTAssertNil(signal.read(event: "CHARGING_ON(7)", chargerFlag: nil, eventAt: nil, withHistory: true, strapNow: now))
        XCTAssertNil(signal.read(event: "BATTERY_LEVEL(3)", chargerFlag: 1, eventAt: now + 700, withHistory: true, strapNow: now))
    }

    /// The strap repeats its events with the history: a repeat from before the pack came off must not bring it back.
    func testARepeatFromBeforeTheLastEventIsIgnored() {
        var signal = ChargingSignal()
        XCTAssertEqual(signal.read(event: "CHARGING_OFF(8)", chargerFlag: nil, eventAt: now, withHistory: false, strapNow: now), false)
        XCTAssertNil(signal.read(event: "CHARGING_ON(7)", chargerFlag: nil, eventAt: now - 15, withHistory: true, strapNow: now + 60))
        XCTAssertEqual(signal.read(event: "CHARGING_OFF(8)", chargerFlag: nil, eventAt: now, withHistory: true, strapNow: now + 60), false)
        XCTAssertEqual(signal.read(event: "BATTERY_LEVEL(3)", chargerFlag: 1, eventAt: now + 30, withHistory: true, strapNow: now + 60), true)
    }

    /// A live event counts whatever its clock says, as before.
    func testALiveEventNeedsNoClock() {
        var signal = ChargingSignal()
        XCTAssertEqual(signal.read(event: "BATTERY_LEVEL(3)", chargerFlag: 1, eventAt: 1_000, withHistory: false, strapNow: now), true)
        XCTAssertEqual(signal.read(event: "BATTERY_LEVEL(3)", chargerFlag: 0, eventAt: nil, withHistory: false, strapNow: now), false)
        signal.reset()
        XCTAssertEqual(signal, ChargingSignal())
    }
}
