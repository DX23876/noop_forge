import XCTest
@testable import Strand

/// The switch behind the silent "strap not synced" reminder; its rule is tested in StrandCore (`SyncReminderPolicyTests`).
final class SyncReminderSettingTests: XCTestCase {

    /// Existing notification permission is not consent to a new automation; only a saved ON opts in.
    @MainActor
    func testReminderIsOptInAndPreservesSavedChoices() {
        let defaults = UserDefaults.standard
        let key = "behavior.syncReminder"
        let saved = defaults.object(forKey: key)
        defer {
            if let saved { defaults.set(saved, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        defaults.removeObject(forKey: key)
        let fresh = BehaviorStore()
        XCTAssertFalse(fresh.syncReminder)
        XCTAssertNil(defaults.object(forKey: key), "Reading the default must not save a user choice")
        fresh.syncReminder = true
        XCTAssertTrue(BehaviorStore().syncReminder, "A user's saved ON survives relaunch/update")
        fresh.syncReminder = false
        XCTAssertFalse(BehaviorStore().syncReminder, "A user's saved OFF survives relaunch/update")
    }
}
