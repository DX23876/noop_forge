import XCTest
@testable import WhoopStore

/// A wearer setting both platforms read and write through the core (v123), so it lives once, in the database the
/// backup carries, instead of once in UserDefaults and once in SharedPreferences.
final class CoreSettingStoreTests: XCTestCase {
    func testASettingIsAbsentUntilWrittenThenReadsBackAndIsReplaced() async throws {
        let store = try await WhoopStore.inMemory()
        let before = try await store.coreSetting("food.goal.kcal")
        XCTAssertNil(before)
        try await store.setCoreSetting("food.goal.kcal", 2_200)
        let first = try await store.coreSetting("food.goal.kcal")
        XCTAssertEqual(first, 2_200)
        try await store.setCoreSetting("food.goal.kcal", 0)
        let second = try await store.coreSetting("food.goal.kcal")
        XCTAssertEqual(second, 0, "a zero is a value, not an absence")
    }
}
