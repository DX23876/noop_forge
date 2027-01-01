import StrandDesign
import XCTest
@testable import NOOP_Staging

/// The editor's draft: the switch for the rings' own colours. A tester lost the colours by switching it off and on.
final class ThemeDraftTests: XCTestCase {
    private func draft(_ change: (inout [String: Any]) -> Void = { _ in }, dark: Bool = true) throws -> ThemeDraft {
        let theme = try XCTUnwrap(ThemeCatalog.all.first { $0.id == "forge-heat" })
        var file = UserThemeStore.encodedObject(theme)
        change(&file)
        return ThemeDraft(theme: try XCTUnwrap(UserThemeFiles.decode(file)), prefersDark: dark)
    }

    func testRingColoursComeBackWhenTheirSwitchGoesOffAndOn() throws {
        var d = try draft()
        d.setOwnRings(true)
        (d.ringCharge, d.ringEffort, d.ringRest) = ("#00AA55", "#3366FF", "#AA33CC")
        let picked = d
        d.setOwnRings(false)
        XCTAssertFalse(d.ringsAreOwn)
        XCTAssertNil(d.ringCharge)
        d.effort = "#FFFFFF"
        d.setOwnRings(true)
        XCTAssertEqual(d.ringEffort, "#3366FF", "the score's colour changed meanwhile, the ring's did not")
        d.effort = picked.effort
        XCTAssertEqual(d, picked)
    }

    func testASwitchGoingOnAndOffAgainChangesNothing() throws {
        let start = try draft()
        var d = start
        d.setOwnRings(true)
        d.setOwnRings(false)
        XCTAssertEqual(d, start)
    }

    func testKeptRingColoursSurviveASave() throws {
        let start = try draft()
        var d = start
        d.setOwnRings(true)
        d.ringEffort = "#3366FF"
        d.setOwnRings(false)
        let saved = try draft { file in d.apply(to: &file, from: start) }
        XCTAssertFalse(saved.ringsAreOwn)
        XCTAssertEqual(saved.keptRings?[1], "#3366FF")
    }
}
