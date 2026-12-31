import XCTest
@testable import Strand

/// An alarm switched off while the strap is away has to be taken from the strap when it returns, also when the app was
/// closed in between.
@MainActor
final class AlarmDisarmOwedTests: XCTestCase {
    private var before: Any?

    override func setUp() async throws {
        before = UserDefaults.standard.object(forKey: BLEManager.disarmOwedKey)
        UserDefaults.standard.removeObject(forKey: BLEManager.disarmOwedKey)
    }

    override func tearDown() async throws {
        UserDefaults.standard.set(before, forKey: BLEManager.disarmOwedKey)
    }

    func testAnUnsentDisarmIsStillOwedAfterARestart() {
        let first = BLEManager(state: LiveState(), deviceId: "strap-a", collector: nil)
        XCTAssertFalse(first.disarmPending)
        first.disableStrapAlarm()                   // no link: `send` drops it
        XCTAssertTrue(first.disarmPending)
        XCTAssertTrue(BLEManager(state: LiveState(), deviceId: "strap-a", collector: nil).disarmPending)
        XCTAssertFalse(BLEManager(state: LiveState(), deviceId: "strap-b", collector: nil).disarmPending)
    }
}
