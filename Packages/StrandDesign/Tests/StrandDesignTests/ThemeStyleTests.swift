import XCTest
import SwiftUI
@testable import StrandDesign

/// The ring style and the page washes a theme carries: the older profiles draw as before, a themed one applies its own.
final class ThemeStyleTests: XCTestCase {
    func testTheOlderProfilesKeepTheStandardRing() {
        for id in ["colorful"] {
            XCTAssertTrue(ThemeStore.theme(id: id)?.ring.isStandard == true, id)
        }
        let standard = ThemeRingStyle.standard
        XCTAssertEqual(standard.lineWidth(7), 7)
        XCTAssertEqual(standard.lineCap(.butt), .butt, "the standard style keeps a call site's own ends")
        XCTAssertEqual(standard.track(.red), .red)
    }

    func testAThemedRingAppliesItsTrackEndsAndThickness() {
        let lumen = ThemeCatalog.lumen.ring
        XCTAssertFalse(lumen.isStandard)
        XCTAssertEqual(lumen.lineCap(.butt), .round)
        XCTAssertEqual(lumen.track(.red), Color.white.opacity(0.06))
        let thick = ThemeRingStyle(trackOpacity: nil, cap: .butt, thickness: 1.5)
        XCTAssertEqual(thick.lineWidth(4), 6)
        XCTAssertEqual(thick.stroke(4).lineCap, .butt)
        XCTAssertEqual(thick.track(.red), .red)
    }

    /// Today's rings keep the dark chamber under Colorful only; a rim without a shadow is a flat card too, also with the
    /// light edge the editor's glass cards have.
    func testWhichCardsAreFlat() {
        XCTAssertFalse(ThemeCatalog.colorful.card.isFlat)
        XCTAssertTrue(ThemeCatalog.lumen.card.isFlat)
        XCTAssertTrue(ThemeCatalog.anvil.card.isFlat)
        let glass = ThemeCardStyle(borderWidth: 0.75, borderOpacity: 0.2, shadow: false, topHighlight: true, glass: nil)
        XCTAssertTrue(glass.isFlat)
        XCTAssertFalse(ThemeCardStyle(borderWidth: 0.75, borderOpacity: 0.2, shadow: true, topHighlight: true, glass: nil).isFlat)
    }

    func testWashesKeepTheirEarlierValues() {
        let colorful = ThemeCatalog.colorful.resolvedWashes
        XCTAssertEqual(colorful.today, ThemeColorPair(light: "#CFE4FF", dark: "#12335F"))
        XCTAssertEqual(colorful.training, ThemeColorPair(light: "#F2F2F7", dark: "#000000"))
        XCTAssertEqual(colorful.energy, ThemeColorPair(light: "#FFE4C2", dark: "#4A2509"))
        for theme in [ThemeCatalog.lumen] {
            XCTAssertNotNil(theme.washes, theme.id)
            XCTAssertEqual(theme.resolvedWashes.energy, theme.resolvedWashes.health, theme.id)
        }
        XCTAssertEqual(ThemeCatalog.lumen.resolvedWashes.sleep, ThemeColorPair(light: "#14172A", dark: "#14172A"))
    }

    func testAThemeWithoutWashesDerivesThem() {
        let t = ThemeCatalog.lumen
        let bare = Theme(id: "bare", name: "Bare", scheme: t.scheme, colors: t.colors, fonts: t.fonts, radii: t.radii,
                         spacing: t.spacing, card: t.card, ring: t.ring)
        XCTAssertNil(bare.washes)
        let w = bare.resolvedWashes
        XCTAssertEqual(w.health, t.colors.canvas.mixed(with: t.colors.charge, amount: 0.14))
        XCTAssertEqual(ThemeColorPair.mix("#000000", "#FFFFFF", 0.5), "#808080")
        XCTAssertEqual(ThemeColorPair.mix("#000000", "#FFFFFF80", 1), "#808080", "the hue's alpha is composited")
        XCTAssertEqual(ThemeColorPair.mix("#102030", "#FFFFFF", 0), "#102030")
    }

    func testWashesSurviveCoding() throws {
        let data = try JSONEncoder().encode(ThemeCatalog.colorful)
        let back = try JSONDecoder().decode(Theme.self, from: data)
        XCTAssertEqual(back, ThemeCatalog.colorful)
        // A theme document from before washes decodes with none.
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["washes"] = nil
        let old = try JSONDecoder().decode(Theme.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.washes)
    }

    func testTheOlderThemesDrawTheSceneAndChromeAsBefore() {
        for theme in [ThemeCatalog.colorful] {
            // The scene's colours are the defaults; only its switches turn on what the code did by name before
            // (the day sky).
            XCTAssertEqual(theme.scene, ThemeScene(daySky: true), theme.id)
            XCTAssertEqual(theme.daySky, theme.id == "colorful", theme.id)
            XCTAssertEqual(theme.drawsAtmosphere, false, theme.id)
            XCTAssertNil(theme.chrome, theme.id)
            let chrome = theme.resolvedChrome
            XCTAssertEqual(chrome.shadowTint, ThemeColorPair(light: "#5C3D1F", dark: "#5C3D1F"), theme.id)
            XCTAssertEqual(chrome.tileGloss, ThemeColorPair(light: "#FFFFFF", dark: "#FFFFFF"), theme.id)
            XCTAssertEqual(chrome.onAccentFixed, ThemeColorPair(light: "#FFFFFF", dark: "#FFFFFF"), theme.id)
            XCTAssertEqual(chrome.segmentThumb, ThemeColorPair(light: "#FFFFFF", dark: theme.colors.surfaceTop.dark), theme.id)
            XCTAssertEqual(chrome.tabToday, ThemeColorPair(light: "#007AFF", dark: "#0A84FF"), theme.id)
            XCTAssertEqual(chrome.tabSleep, ThemeColorPair(light: "#5856D6", dark: "#7D7AFF"), theme.id)
            let scene = theme.resolvedScene
            XCTAssertEqual(scene.sky.count, 10, theme.id)
            XCTAssertEqual(scene.sky.first?.top, ThemeColorPair(light: "#DCE3ED", dark: "#191A1F"), theme.id)
            XCTAssertEqual(scene.settle, ThemeColorPair(light: "#F2F2F7", dark: "#1D1E23"), theme.id)
            XCTAssertEqual(scene.atmosphereFoot, ThemeColorPair(light: "#DBBD8F", dark: "#DBBD8F"), theme.id)
        }
    }

    func testLumenTurnsTheGlossOffAndKeepsTheRest() {
        let lumen = ThemeCatalog.lumen
        XCTAssertEqual(lumen.resolvedChrome.tileGloss, ThemeColorPair(light: "#FFFFFF00", dark: "#FFFFFF00"))
        XCTAssertEqual(lumen.resolvedChrome.ringHighlight, ThemeColorPair(light: "#FFFFFF00", dark: "#FFFFFF00"))
        XCTAssertEqual(lumen.resolvedChrome.onAccentFixed, lumen.colors.onAccent)
        XCTAssertEqual(lumen.resolvedChrome.shadowTint, ThemeCatalog.defaultChrome.shadowTint, "a key left out takes the default")
        XCTAssertEqual(lumen.resolvedScene.settle, lumen.colors.canvas)
        XCTAssertEqual(lumen.resolvedScene.atmosphereGlow, ThemeCatalog.defaultScene.atmosphereGlow)
    }

    func testSceneAndChromeSurviveCoding() throws {
        let data = try JSONEncoder().encode(ThemeCatalog.lumen)
        XCTAssertEqual(try JSONDecoder().decode(Theme.self, from: data), ThemeCatalog.lumen)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["scene"] = nil
        object["chrome"] = nil
        let old = try JSONDecoder().decode(Theme.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.chrome)
        XCTAssertEqual(old.resolvedChrome.tileGloss, ThemeColorPair(light: "#FFFFFF", dark: "#FFFFFF"))
    }

    /// Choosing a theme that brings its own rings hands the setting back to the theme; one without leaves the wearer's.
    func testChoosingAThemeWithRingsHandsTheSettingBack() throws {
        let suite = "ThemeStyleTests.rings"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("classic", forKey: ScoreRingStyle.storageKey)
        ScoreRingStyle.adopt(from: ThemeStore.resolve("colorful"), defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: ScoreRingStyle.storageKey), "classic")
        let t = ThemeCatalog.lumen
        let segmented = Theme(id: "segmented", name: "Segmented", scheme: t.scheme, colors: t.colors, fonts: t.fonts,
                              radii: t.radii, spacing: t.spacing, card: t.card,
                              ring: ThemeRingStyle(trackOpacity: nil, cap: .butt, thickness: 1, style: .segments))
        ScoreRingStyle.adopt(from: segmented, defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: ScoreRingStyle.storageKey), ScoreRingStyle.followsTheme)
        XCTAssertNil(ThemeStore.resolve("lumen").ring.style)
    }

    /// The numbers both phones draw the block ring with (Android `ForgeStyledRing`).
    func testSegmentRingSums() {
        XCTAssertEqual(StyledRingGeometry.segments(diameter: 100), 36)
        XCTAssertEqual(StyledRingGeometry.segments(diameter: 60), 28)
        XCTAssertEqual(StyledRingGeometry.lit(fraction: 0.57, of: 36), 21)
        XCTAssertEqual(StyledRingGeometry.lit(fraction: 0.001, of: 36), 1)
        XCTAssertEqual(StyledRingGeometry.lit(fraction: 0, of: 36), 0)
        XCTAssertEqual(StyledRingGeometry.lit(fraction: 1.4, of: 36), 36)
    }
}
