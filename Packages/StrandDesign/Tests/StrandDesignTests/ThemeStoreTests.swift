import XCTest
import SwiftUI
@testable import StrandDesign

/// The theme catalogue and its resolver: every colour profile has its bundled theme, unknown ids fall back to
/// Colorful, the five profiles that existed before themes kept their values, and every theme's text is readable.
final class ThemeStoreTests: XCTestCase {
    private typealias Profile = NoopVisualStyle.ForgeColorProfile

    func testEveryProfileHasItsTheme() {
        for profile in Profile.allCases {
            XCTAssertNotNil(ThemeStore.theme(id: profile.rawValue), "no bundled theme for \(profile.rawValue)")
            XCTAssertEqual(profile.theme.id, profile.rawValue)
        }
        // And every bundled theme is a profile, so no theme is unreachable from the picker.
        XCTAssertEqual(Set(ThemeStore.all.map(\.id)), Set(Profile.allCases.map(\.rawValue)))
    }

    func testThemesAreInPickerOrderAndUnique() {
        let ids = ThemeStore.all.map(\.id)
        XCTAssertEqual(ids, Profile.allCases.map(\.rawValue))
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testUnknownIdsFallBackToColorful() {
        XCTAssertEqual(ThemeStore.resolve(nil).id, "colorful")
        XCTAssertEqual(ThemeStore.resolve("").id, "colorful")
        XCTAssertEqual(ThemeStore.resolve("gone").id, "colorful")
        XCTAssertEqual(ThemeStore.resolve("lumen").id, "lumen")
        XCTAssertEqual(Profile.resolve("lumen"), .lumen)
        XCTAssertEqual(Profile.resolve("LUMEN"), .colorful)
    }

    func testForcedSchemes() {
        XCTAssertEqual(Profile.ember.theme.scheme, .light)
        XCTAssertEqual(Profile.lumen.theme.scheme, .dark)
        XCTAssertEqual(ThemeScheme.dark.colorScheme, .dark)
        XCTAssertNil(ThemeScheme.system.colorScheme)
        for profile in [Profile.colorful, .stone, .slate, .sage] {
            XCTAssertEqual(profile.theme.scheme, .system, "\(profile)")
        }
    }

    /// The values the five profiles carried before they became themes, so the move changed nothing on screen.
    func testTheOlderProfilesKeptTheirValues() {
        let colorful = Profile.colorful.hex
        XCTAssertEqual(colorful.canvas, .init(light: "#F2F2F7", dark: "#000000"))
        XCTAssertEqual(colorful.borderHighlight, .init(light: "#FFFFFF", dark: "#48484A"))
        XCTAssertNil(colorful.accent)
        XCTAssertNil(colorful.onAccent)
        XCTAssertEqual(Profile.stone.hex.canvas, NoopVisualStyle.ForgeHex.canvas)
        XCTAssertEqual(Profile.stone.hex.surfaceBottom, NoopVisualStyle.ForgeHex.surfaceBottom)
        XCTAssertEqual(Profile.stone.hex.borderHighlight, NoopVisualStyle.ForgeHex.borderHighlight)
        XCTAssertEqual(Profile.stone.hex.accent, .init(light: "#9A3E1C", dark: "#E8B64A"))
        XCTAssertEqual(Profile.slate.hex.inset, .init(light: "#E4E8EE", dark: "#202730"))
        XCTAssertEqual(Profile.sage.hex.onAccent, .init(light: "#FFFFFF", dark: "#0D2214"))
        XCTAssertEqual(Profile.ember.hex.accent, .init(light: "#B8501A", dark: "#F0924A"))
        for profile in [Profile.colorful, .stone, .slate, .sage, .ember] {
            let t = profile.theme
            XCTAssertEqual(t.colors.primaryText, NoopVisualStyle.ForgeHex.primaryText, "\(profile)")
            XCTAssertEqual(t.colors.secondaryText, NoopVisualStyle.ForgeHex.secondaryText, "\(profile)")
            XCTAssertEqual(t.colors.tertiaryText, NoopVisualStyle.ForgeHex.tertiaryText, "\(profile)")
            XCTAssertEqual(t.fonts, ThemeCatalog.defaultFonts, "\(profile)")
            XCTAssertEqual(t.radii.card, 14, "\(profile)")
            XCTAssertEqual(t.radii.inner, 10, "\(profile)")
            XCTAssertEqual(t.card, ThemeCardStyle(borderWidth: 0, borderOpacity: 0, shadow: true, topHighlight: true, glass: nil))
            XCTAssertEqual(t.colors.charge, .init(light: "#13896B", dark: "#3DDC97"))
        }
    }

    func testLumenIsDarkWithItsOwnLook() {
        let t = Profile.lumen.theme
        XCTAssertEqual(t.colors.canvas.dark, "#0A0C0B")
        XCTAssertEqual(t.colors.surface.dark, "#141817")
        XCTAssertEqual(t.colors.accent?.dark, "#17A2E6")
        XCTAssertEqual(t.radii.card, 22)
        XCTAssertFalse(t.card.shadow)
        // A hint of glass: over the flat canvas a stronger white lifted every card to a light grey.
        XCTAssertEqual(t.card.glass, ThemeGlass(top: 0.025, bottom: 0))
        XCTAssertEqual(t.fonts.figure.family, "Outfit")
        XCTAssertFalse(ThemeFonts.isDefault(.figure, theme: t))
        XCTAssertTrue(ThemeFonts.isDefault(.figure, theme: Profile.colorful.theme))
    }

    func testClampingHoldsEveryNumberInItsRange() {
        let t = Profile.lumen.theme
        let wild = Theme(
            id: "wild", name: "Wild", scheme: .system, colors: t.colors,
            fonts: ThemeFontSet(figure: .init(family: "x", weight: .light, tracking: 99), title: t.fonts.title,
                                section: t.fonts.section, headline: t.fonts.headline, body: t.fonts.body,
                                label: t.fonts.label, caption: t.fonts.caption, editorial: t.fonts.editorial),
            radii: ThemeRadii(card: 500, inner: -3, control: 12, button: 16, panel: 40),
            spacing: ThemeSpacing(gutter: -1, cardPadding: 100, cardGap: 12),
            card: ThemeCardStyle(borderWidth: 9, borderOpacity: 2, shadow: false, topHighlight: false,
                                 glass: ThemeGlass(top: -1, bottom: 3)),
            ring: ThemeRingStyle(trackOpacity: 5, cap: .butt, thickness: 0))
        let c = wild.clamped()
        XCTAssertEqual(c.fonts.figure.tracking, ThemeLimits.tracking.upperBound)
        XCTAssertEqual(c.radii.card, 32)
        XCTAssertEqual(c.radii.inner, 0)
        XCTAssertEqual(c.radii.panel, 32)
        XCTAssertEqual(c.spacing.gutter, 0)
        XCTAssertEqual(c.spacing.cardPadding, 40)
        XCTAssertEqual(c.card.borderWidth, 4)
        XCTAssertEqual(c.card.borderOpacity, 1)
        XCTAssertEqual(c.card.glass, ThemeGlass(top: 0, bottom: 1))
        XCTAssertEqual(c.ring.trackOpacity, 1)
        XCTAssertEqual(c.ring.thickness, ThemeLimits.ringThickness.lowerBound)
        // A bundled theme lies inside the ranges already.
        for theme in ThemeStore.all { XCTAssertEqual(theme.clamped(), theme, theme.id) }
    }

    func testFontWeightsStepInsideTheScale() {
        XCTAssertEqual(ThemeFontWeight.light.stepped(1), .regular)
        XCTAssertEqual(ThemeFontWeight.light.stepped(2), .medium)
        XCTAssertEqual(ThemeFontWeight.black.stepped(3), .black)
        XCTAssertEqual(ThemeFontWeight.ultraLight.stepped(-1), .ultraLight)
        XCTAssertEqual(ThemeFontWeight.regular.numeric, 400)
        let colorful = Profile.colorful.theme
        XCTAssertEqual(ThemeFonts.figureWeight(size: 48, theme: colorful), .light)
        XCTAssertEqual(ThemeFonts.figureWeight(size: 28, theme: colorful), .regular)
        XCTAssertEqual(ThemeFonts.figureWeight(size: 17, theme: colorful), .medium)
    }

    func testMissingFamiliesFallBack() {
        XCTAssertTrue(ThemeFonts.isInstalled(ThemeFonts.systemFamily))
        XCTAssertTrue(ThemeFonts.isInstalled(ThemeFonts.systemRoundedFamily))
        XCTAssertFalse(ThemeFonts.isInstalled("No Such Family 12345"))
        XCTAssertEqual(ThemeFonts.fallbackDesign(.figure), .rounded)
        XCTAssertEqual(ThemeFonts.fallbackDesign(.editorial), .serif)
        XCTAssertEqual(ThemeFonts.fallbackDesign(.body), .default)
    }

    /// The themes encode and decode unchanged, which a later export and import rely on.
    func testThemesRoundTripThroughJSON() throws {
        for theme in ThemeStore.all {
            let data = try JSONEncoder().encode(theme)
            XCTAssertEqual(try JSONDecoder().decode(Theme.self, from: data), theme, theme.id)
        }
    }
}
