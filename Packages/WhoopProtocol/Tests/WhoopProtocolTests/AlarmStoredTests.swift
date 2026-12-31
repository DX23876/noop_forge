import XCTest
@testable import WhoopProtocol

/// Which alarm a 5/MG says it holds. The same cases as Kotlin `AlarmPayloadTest`.
final class AlarmStoredTests: XCTestCase {
    func testTheStoredAlarmIsReadBackOnlyFromTheDocumentedRecord() {
        let sent = AlarmPayload.setAlarmRev4(wakeEpochMs: 1_800_000_000_000)
        XCTAssertEqual(AlarmPayload.stored(in: sent + [0]), .time(1_800_000_000))
        XCTAssertEqual(AlarmPayload.stored(in: sent + [0, 0, 0]), .time(1_800_000_000), "with the frame's padding")
        XCTAssertEqual(AlarmPayload.stored(in: [4, 1] + [UInt8](repeating: 0, count: 19)), .zero)
        XCTAssertNil(AlarmPayload.stored(in: [4, 2] + [UInt8](repeating: 0, count: 19)), "another alarm's record")
        XCTAssertNil(AlarmPayload.stored(in: [1] + sent))
        XCTAssertNil(AlarmPayload.stored(in: [4, 10]), "a refusal carries no record")
        XCTAssertNil(AlarmPayload.stored(in: [4, 1, 1, 0, 0, 0] + [UInt8](repeating: 0, count: 15)), "a time in 1970")
        XCTAssertEqual(AlarmPayload.getAlarmRev4(), [4, 1])
    }
}
