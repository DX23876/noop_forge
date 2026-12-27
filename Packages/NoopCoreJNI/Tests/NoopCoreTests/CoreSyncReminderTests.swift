import XCTest
@testable import NoopCore

/// The wire of the "strap not synced" reminder; the rule itself is tested in StrandCore (`SyncReminderPolicyTests`).
final class CoreSyncReminderTests: XCTestCase {
    private func fireAt(_ args: [String: Any]) throws -> Int? {
        let json = try XCTUnwrap(CoreSyncReminder.run(args))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        return object["fireAt"] as? Int
    }

    func testThreeHoursAfterTheMomentThatArmedIt() throws {
        XCTAssertEqual(try fireAt(["enabled": true, "lastSyncedAt": 1_789_999_000, "now": 1_790_000_000]), 1_790_010_800)
    }

    func testAbsentWhenOffOrNeverSynced() throws {
        XCTAssertNil(try fireAt(["enabled": false, "lastSyncedAt": 1_789_999_000, "now": 1_790_000_000]))
        XCTAssertNil(try fireAt(["enabled": true, "now": 1_790_000_000]))
    }
}
