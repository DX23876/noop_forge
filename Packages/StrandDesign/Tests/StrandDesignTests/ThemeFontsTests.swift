import XCTest
import SwiftUI
import CoreText
@testable import StrandDesign

/// The bundled fonts: their catalogue, their files in the resource bundle and their registration with CoreText.
final class ThemeFontsTests: XCTestCase {
    func testAFamilyIsRegisteredOnDemand() {
        // Asked for before any background pass: the lookup registers it on the spot.
        let name = ThemeFonts.resolvedFamily("Bricolage Grotesque")
        XCTAssertNotNil(name)
        XCTAssertEqual(ThemeFonts.registry.register(ThemeFonts.bundledFamily("Bricolage Grotesque")!).name, name)
    }

    func testTheCatalogueListsTheBundledFamilies() {
        let catalog = ThemeFonts.catalog
        XCTAssertEqual(catalog.count, 75)
        XCTAssertEqual(Set(catalog.map(\.family)).count, catalog.count, "a family is listed twice")
        let inter = ThemeFonts.bundledFamily("Inter")
        XCTAssertEqual(inter?.variable, true)
        XCTAssertEqual(inter?.tabularFigures, true)
        XCTAssertEqual(inter?.scripts.contains(.cyrillic), true)
        XCTAssertEqual(inter?.weights, ThemeFontWeight.allCases)
        // Case and spaces do not matter when a theme names a family.
        XCTAssertEqual(ThemeFonts.bundledFamily("instrumentsans")?.family, "Instrument Sans")
        XCTAssertNil(ThemeFonts.bundledFamily("system"))
    }

    func testStaticFamiliesOfferTheirFilesWeights() {
        let mono = ThemeFonts.bundledFamily("IBM Plex Mono")
        XCTAssertEqual(mono?.variable, false)
        XCTAssertEqual(mono?.weights, [.regular, .medium, .bold])
        XCTAssertEqual(ThemeFonts.bundledFamily("Instrument Serif")?.weights, [.regular])
    }

    func testScriptsAnAppLanguageNeeds() {
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "de"), [.latin])
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "pl"), [.latin, .latinExtended])
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "ru-RU"), [.latin, .cyrillic])
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "pt_BR"), [.latin])
        let outfit = ThemeFonts.bundledFamily("Outfit")
        XCTAssertEqual(outfit?.supports(language: "pl"), true)
        XCTAssertEqual(outfit?.supports(language: "ru"), false)
        XCTAssertEqual(outfit?.missingScripts([.latin, .cyrillic]), [.cyrillic])
    }

    func testEveryBundledFileIsInTheResourceBundle() throws {
        let root = try XCTUnwrap(ThemeFonts.bundledFontsURL, "the Fonts folder is not in the resource bundle")
        for family in ThemeFonts.catalog {
            let folder = root.appendingPathComponent(family.directory)
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("OFL.txt").path), family.family)
            for file in family.files {
                XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(file.name).path),
                              "\(family.directory)/\(file.name)")
            }
        }
    }

    func testRegistrationMakesTheBundledFamiliesDrawable() {
        ThemeFonts.registerBundled()
        ThemeFonts.registerBundled() // a second call starts nothing
        XCTAssertEqual(ThemeFonts.registerBundledNow(), [], "every bundled file registers")
        XCTAssertEqual(ThemeFonts.registerBundledNow(), [], "and a second pass finds them registered")
        for family in ["Outfit", "Instrument Sans", "Instrument Serif"] {
            let name = ThemeFonts.resolvedFamily(family)
            XCTAssertNotNil(name, family)
            XCTAssertTrue(ThemeFonts.isInstalled(family), family)
            // CoreText draws the family under that name, not a substitute.
            let font = CTFontCreateWithName((name ?? family) as CFString, 17, nil)
            XCTAssertEqual(CTFontCopyFamilyName(font) as String, name, family)
        }
        XCTAssertNil(ThemeFonts.resolvedFamily("system-rounded"))
        XCTAssertNil(ThemeFonts.resolvedFamily("Not A Bundled Font"))
        XCTAssertFalse(ThemeFonts.isInstalled("Not A Bundled Font"))
    }

    func testEveryThemeFontIsBundledOrASystemFace() {
        for theme in ThemeStore.all {
            for role in ThemeFonts.Role.allCases {
                let family = ThemeFonts.role(role, in: theme.fonts).family
                XCTAssertTrue(ThemeFonts.isSystem(family) || ThemeFonts.bundledFamily(family) != nil,
                              "\(theme.id)/\(role): \(family)")
            }
        }
    }

    // MARK: Script fallback (Lumen's Latin-only families draw Cyrillic in Onest)

    private var lumen: Theme { ThemeStore.theme(id: "lumen")! }

    /// Lumen without its fallbacks: the same fonts, nothing else changed.
    private func withoutFallbacks(_ t: Theme) -> Theme {
        Theme(id: t.id, name: t.name, scheme: t.scheme, colors: t.colors, fonts: t.fonts, radii: t.radii,
              spacing: t.spacing, card: t.card, ring: t.ring, washes: t.washes, scene: t.scene, chrome: t.chrome,
              palette: t.palette, controls: t.controls, sectionLabel: t.sectionLabel, pageGlow: t.pageGlow,
              tabBar: t.tabBar, scriptFallbacks: nil)
    }

    func testRussianDrawsLumensRolesInOnest() {
        XCTAssertEqual(lumen.scriptFallbacks, ["cyrillic": "Onest"])
        XCTAssertEqual(lumen.fallbackFamily(for: .cyrillic), "Onest")
        for role in [ThemeFonts.Role.body, .title, .figure, .editorial, .label] {
            let drawn = ThemeFonts.choice(role, theme: lumen, language: "ru")
            XCTAssertEqual(drawn.family, "Onest", "\(role)")
            // Onest is variable from 100 to 900: the role keeps its weight.
            XCTAssertEqual(drawn.weight, ThemeFonts.role(role, in: lumen.fonts).weight, "\(role)")
        }
        XCTAssertEqual(ThemeFonts.choice(.body, theme: lumen, language: "ru-RU").family, "Onest")
        // A figure's derived weight is kept too.
        XCTAssertEqual(ThemeFonts.choice(.figure, weight: .medium, theme: lumen, language: "uk"),
                       ThemeFontChoice(family: "Onest", weight: .medium))
        XCTAssertNotNil(ThemeFonts.resolvedFamily("Onest"), "Onest is drawable")
    }

    func testALatinLanguageKeepsTheThemesFamily() {
        XCTAssertEqual(ThemeFonts.choice(.body, theme: lumen, language: "de"),
                       ThemeFontChoice(family: "Instrument Sans", weight: .regular))
        XCTAssertEqual(ThemeFonts.choice(.figure, theme: lumen, language: "de").family, "Outfit")
        XCTAssertEqual(ThemeFonts.choice(.title, theme: lumen, language: "pl").family, "Outfit")
    }

    /// The five themes from before the theme engine.
    private static let older: Set<String> = ["colorful"]

    func testAThemeWithoutFallbacksIsUnchanged() {
        let bare = withoutFallbacks(lumen)
        XCTAssertEqual(ThemeFonts.choice(.body, theme: bare, language: "ru").family, "Instrument Sans")
        for theme in ThemeStore.all where Self.older.contains(theme.id) {
            XCTAssertNil(theme.scriptFallbacks, theme.id)
            for role in ThemeFonts.Role.allCases {
                XCTAssertEqual(ThemeFonts.choice(role, theme: theme, language: "ru").family,
                               ThemeFonts.role(role, in: theme.fonts).family, "\(theme.id)/\(role)")
            }
        }
    }

    func testAnUnknownLanguageIsSafe() {
        for code in ["", "xx", "zz-ZZ", "-", "Base"] {
            XCTAssertEqual(ThemeFonts.choice(.body, theme: lumen, language: code).family, "Instrument Sans", code)
        }
        XCTAssertFalse(ThemeFonts.uiLanguage.isEmpty)
    }

    func testAFallbackWeightIsMovedToOneTheFamilyHas() {
        XCTAssertEqual(ThemeFonts.bundledFamily("Instrument Serif")?.nearestWeight(.black), .regular)
        XCTAssertEqual(ThemeFonts.bundledFamily("Instrument Sans")?.nearestWeight(.thin), .regular)
        XCTAssertEqual(ThemeFonts.bundledFamily("Onest")?.nearestWeight(.thin), .thin)
    }

    func testAFallbackThatIsNotBundledOrLacksTheScriptIsIgnored() {
        let t = lumen
        func with(_ fallbacks: [String: String]) -> Theme {
            Theme(id: t.id, name: t.name, scheme: t.scheme, colors: t.colors, fonts: t.fonts, radii: t.radii,
                  spacing: t.spacing, card: t.card, ring: t.ring, scriptFallbacks: fallbacks)
        }
        XCTAssertEqual(ThemeFonts.choice(.body, theme: with(["cyrillic": "Not A Font"]), language: "ru").family,
                       "Instrument Sans")
        XCTAssertEqual(ThemeFonts.choice(.body, theme: with(["cyrillic": "Outfit"]), language: "ru").family,
                       "Instrument Sans")
    }

    func testScriptFallbacksDecodeFromAThemeFile() throws {
        let data = try JSONEncoder().encode(lumen)
        let decoded = try JSONDecoder().decode(Theme.self, from: data)
        XCTAssertEqual(decoded.scriptFallbacks, ["cyrillic": "Onest"])
        XCTAssertEqual(lumen.clamped().scriptFallbacks, ["cyrillic": "Onest"])
    }
}
