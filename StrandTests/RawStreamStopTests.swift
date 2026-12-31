import XCTest
@testable import Strand

/// The fail-safe that stops a raw stream left running acts only while no capture is in flight, so the 5/MG send list
/// has to let its two OFF commands through then, and still nothing that starts a stream.
final class RawStreamStopTests: XCTestCase {
    func testTheStopReachesTheStrapWithoutACapture() {
        XCTAssertTrue(BLEManager.admitsRawStream(.stopRawData, payload: [0x01], captureInFlight: false))
        XCTAssertTrue(BLEManager.admitsRawStream(.toggleIMUMode, payload: [0x01, 0x00], captureInFlight: false))
    }

    func testNothingStartsWithoutACapture() {
        XCTAssertFalse(BLEManager.admitsRawStream(.startRawData, payload: [0x01], captureInFlight: false))
        XCTAssertFalse(BLEManager.admitsRawStream(.toggleIMUMode, payload: [0x01, 0x01], captureInFlight: false))
        XCTAssertTrue(BLEManager.admitsRawStream(.startRawData, payload: [0x01], captureInFlight: true))
        XCTAssertTrue(BLEManager.admitsRawStream(.toggleIMUMode, payload: [0x01, 0x01], captureInFlight: true))
        XCTAssertFalse(BLEManager.admitsRawStream(.rebootStrap, payload: [0x01], captureInFlight: true))
    }
}
