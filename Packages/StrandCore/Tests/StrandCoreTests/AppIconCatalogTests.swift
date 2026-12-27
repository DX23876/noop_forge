import XCTest
@testable import StrandCore

final class AppIconCatalogTests: XCTestCase {
    func testEveryChoiceIsItsOwn() {
        let all = AppIconCatalog.all
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(Set(all.map(\.androidAlias)).count, all.count)
        XCTAssertEqual(Set(all.compactMap(\.appleIcon)).count, all.count - 1, "only the app's own icon has no name")
        XCTAssertNil(AppIconCatalog.standard.appleIcon)
    }

    /// Navy was one of the two icons of the old switch: whoever chose it keeps it, on both phones.
    func testAnExistingNavyChoiceStays() {
        XCTAssertEqual(AppIconCatalog.choice(appleIcon: "AppIcon-Navy").id, "navy")
        XCTAssertEqual(AppIconCatalog.choice(id: "navy").androidAlias, "com.noop.IconNavy")
    }

    func testAnUnknownIconIsTheAppsOwn() {
        XCTAssertEqual(AppIconCatalog.choice(appleIcon: nil).id, "default")
        XCTAssertEqual(AppIconCatalog.choice(appleIcon: "AppIcon-Gone").id, "default")
        XCTAssertEqual(AppIconCatalog.choice(id: "gone").id, "default")
    }
}
