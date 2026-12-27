import XCTest
import StrandCore
@testable import NoopCore

/// The icon gallery's list as Android reads it: the shared list, every icon with its own name.
final class CoreAppIconsTests: XCTestCase {
    func testTheListIsTheSharedOneAndEveryIconIsNamed() async throws {
        let json = await CoreCall.run("about.icons", "{}")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let icons = try XCTUnwrap(object["icons"] as? [[String: Any]])
        XCTAssertEqual(icons.compactMap { $0["id"] as? String }, AppIconCatalog.all.map(\.id))
        XCTAssertEqual(Set(icons.compactMap { $0["name"] as? String }).count, AppIconCatalog.all.count)
        for key in ["title", "question", "whatHappens", "change", "cancel", "workoutRunning"] {
            XCTAssertFalse((object[key] as? String ?? "").isEmpty, key)
        }
    }
}
