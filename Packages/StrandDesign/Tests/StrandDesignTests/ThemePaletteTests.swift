import XCTest
import SwiftUI
@testable import StrandDesign

/// The palette, controls and section label groups: the older themes keep today's drawing, Lumen brings its own.
final class ThemePaletteTests: XCTestCase {
    private var savedSkin = NoopVisualStyle.skin
    private var savedProfile = NoopVisualStyle.forgeProfile

    override func setUp() {
        savedSkin = NoopVisualStyle.skin
        savedProfile = NoopVisualStyle.forgeProfile
    }

    override func tearDown() {
        NoopVisualStyle.skin = savedSkin
        NoopVisualStyle.forgeProfile = savedProfile
    }

    func testOlderThemesKeepTodaysDrawing() {
        NoopVisualStyle.skin = .forge
        for profile in [NoopVisualStyle.ForgeColorProfile.colorful] {
            NoopVisualStyle.forgeProfile = profile
            XCTAssertNil(profile.theme.palette, profile.rawValue)
            XCTAssertNil(ThemePalette.active(\.chargeLine), profile.rawValue)
            XCTAssertNil(ThemePalette.activeCharge(.low), profile.rawValue)
            XCTAssertEqual(ThemeControls.active, .standard, profile.rawValue)
            XCTAssertTrue(ThemeSectionLabel.active.isStandard, profile.rawValue)
        }
    }

    func testLumenBringsItsOwn() {
        NoopVisualStyle.skin = .forge
        NoopVisualStyle.forgeProfile = .lumen
        XCTAssertNotNil(ThemePalette.active(\.chargeLine))
        XCTAssertNotNil(ThemePalette.active(\.ringRest))
        for band in [ChargeBand.depleted, .low, .moderate, .primed, .peak] {
            XCTAssertNotNil(ThemePalette.activeCharge(band), "\(band)")
        }
        XCTAssertEqual(ThemeControls.active, ThemeControls(buttons: .filledPill, icons: .plain))
        // Lumen's file still asks for tracked capitals; a shipped theme's titles are drawn in sentence case.
        XCTAssertTrue(ThemeSectionLabel.active.isStandard)
    }

    func testShippedDesignIgnoresTheTheme() {
        NoopVisualStyle.skin = .standard
        NoopVisualStyle.forgeProfile = .lumen
        XCTAssertNil(ThemePalette.active(\.chargeLine))
        XCTAssertEqual(ThemeControls.active, .standard)
        XCTAssertTrue(ThemeSectionLabel.active.isStandard)
    }

    func testGroupsSurviveCodable() throws {
        let lumen = NoopVisualStyle.ForgeColorProfile.lumen.theme
        let decoded = try JSONDecoder().decode(Theme.self, from: JSONEncoder().encode(lumen))
        XCTAssertEqual(decoded.palette, lumen.palette)
        XCTAssertEqual(decoded.controls, lumen.controls)
        XCTAssertEqual(decoded.sectionLabel, lumen.sectionLabel)
    }

    func testPartialGroupsDecodeWithDefaults() throws {
        let controls = try JSONDecoder().decode(ThemeControls.self, from: Data(#"{"icons":"plain"}"#.utf8))
        XCTAssertEqual(controls, ThemeControls(buttons: .tinted, icons: .plain, lines: .page, cards: .surface))
        let tinted = try JSONDecoder().decode(ThemeControls.self, from: Data(#"{"icons":"colored","lines":"measure","cards":"tinted"}"#.utf8))
        XCTAssertEqual(tinted, ThemeControls(buttons: .tinted, icons: .colored, lines: .measure, cards: .tinted))
        let label = try JSONDecoder().decode(ThemeSectionLabel.self, from: Data(#"{"uppercase":true}"#.utf8))
        XCTAssertEqual(label, ThemeSectionLabel(uppercase: true))
    }
}
