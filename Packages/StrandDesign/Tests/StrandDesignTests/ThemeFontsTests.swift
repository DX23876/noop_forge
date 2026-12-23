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
}
