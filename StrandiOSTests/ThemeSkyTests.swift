import StrandDesign
import XCTest
@testable import NOOP_Staging

/// A tester: every time an own theme was saved, the day sky was back on.
@MainActor final class ThemeSkyTests: XCTestCase {
    private let keys = [NoopVisualStyle.ForgeColorProfile.storageKey, SceneBackgroundPrefs.enabledKey]
    private var before: [String: Any] = [:]

    override func setUp() async throws {
        for k in keys { before[k] = UserDefaults.standard.object(forKey: k) }
    }

    override func tearDown() async throws {
        for k in keys { UserDefaults.standard.set(before[k], forKey: k) }
        ThemeStore.select(before[keys[0]] as? String)
    }

    private var isSkyOn: Bool { UserDefaults.standard.bool(forKey: SceneBackgroundPrefs.enabledKey) }

    func testSavingLeavesTheWearersSwitchAlone() {
        let store = UserThemeStore.shared
        store.select("colorful")
        XCTAssertTrue(isSkyOn, "the theme brings it")
        UserDefaults.standard.set(false, forKey: SceneBackgroundPrefs.enabledKey)
        store.select("colorful", adoptsRings: false, isSaved: true)
        XCTAssertFalse(isSkyOn)
        store.select("colorful")
        XCTAssertTrue(isSkyOn, "choosing it is another matter")
    }

    func testASavedThemeWithAnotherSkyBringsIt() throws {
        let store = UserThemeStore.shared
        let calm = try XCTUnwrap(ThemeCatalog.all.first { !$0.daySky })
        store.select("colorful")
        store.select(calm.id, isSaved: true)
        XCTAssertFalse(isSkyOn)
    }
}
