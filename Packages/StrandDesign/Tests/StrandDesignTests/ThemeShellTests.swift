import XCTest
@testable import StrandDesign

/// The page glow and the tab bar (`ThemeShell.swift`): absent from the five older themes, so they draw as before;
/// Lumen brings both; a theme file may leave them out or name only some keys.
final class ThemeShellTests: XCTestCase {
    private typealias Profile = NoopVisualStyle.ForgeColorProfile

    func testColorfulDrawsNoGlowAndTheStandardBar() {
        // Colorful's bar is the platform's, with each tab in its area's colour (`tint: areas`).
        let t = Profile.colorful.theme
        XCTAssertNil(t.pageGlow)
        XCTAssertEqual(t.resolvedTabBar, ThemeTabBar(tint: .areas))
        XCTAssertEqual(t.resolvedTabBar.contentFade, 0)
        XCTAssertEqual(Profile.lumen.theme.resolvedTabBar.tint, .accent)
    }

    func testLumenBringsItsGlowAndBar() throws {
        let t = Profile.lumen.theme
        let glow = try XCTUnwrap(t.pageGlow)
        XCTAssertGreaterThan(glow.opacity, 0)
        XCTAssertEqual(glow.color(forTab: \.today), glow.color)
        XCTAssertNotEqual(glow.color(forTab: \.sleep), glow.color)
        XCTAssertGreaterThan(t.resolvedTabBar.contentFade, 0)
        XCTAssertFalse(t.resolvedTabBar.isStandard)
    }

    func testAPartialTabBarTakesTheStandardKeys() throws {
        let bar = try JSONDecoder().decode(ThemeTabBar.self, from: Data(#"{"contentFade": 40}"#.utf8))
        XCTAssertNil(bar.fillOpacity)
        XCTAssertNil(bar.strokeOpacity)
        XCTAssertEqual(bar.contentFade, 40)
    }

    func testClampingHoldsTheShellInItsRanges() {
        let t = Profile.lumen.theme
        let wild = Theme(id: "wild", name: "Wild", scheme: .dark, colors: t.colors, fonts: t.fonts, radii: t.radii,
                         spacing: t.spacing, card: t.card, ring: t.ring,
                         pageGlow: ThemePageGlow(color: t.colors.accent!, height: 9, opacity: -1),
                         tabBar: ThemeTabBar(fillOpacity: 3, strokeOpacity: -2, contentFade: 999))
            .clamped()
        XCTAssertEqual(wild.pageGlow?.height, ThemeLimits.glowHeight.upperBound)
        XCTAssertEqual(wild.pageGlow?.opacity, 0)
        XCTAssertEqual(wild.tabBar?.fillOpacity, 1)
        XCTAssertEqual(wild.tabBar?.strokeOpacity, 0)
        XCTAssertEqual(wild.tabBar?.contentFade, ThemeLimits.contentFade.upperBound)
    }
}
