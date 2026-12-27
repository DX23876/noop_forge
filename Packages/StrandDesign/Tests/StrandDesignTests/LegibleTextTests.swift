import XCTest
import SwiftUI
@testable import StrandDesign

/// Words in an accent or state colour read in light appearance: at least 4.5:1 on a card and on a wash of the same
/// colour, measured as the wash is blended on the theme's own surfaces, for every theme, one the wearer wrote included.
final class LegibleTextTests: XCTestCase {
    private typealias RGB = LegibleText.RGB

    /// The colours the app tints buttons, chips and state words with, among them each entry of the photo round of
    /// 2026-12-27.
    private static let tints = ["#007AFF", "#F05A00", "#30B0C7", "#34C759", "#FF3B30", "#FFCC00", "#FF9500", "#00C7BE",
                                "#FF8A1F", "#1A9E7A", "#D42A1C", "#AF52DE", "#5856D6", "#E6D5B8", "#FFFFFF"]
    private static let washes = [0, 0.12, 0.14, 0.16, 0.18, 0.22]

    private func rgb(_ hex: String) -> RGB {
        let c = Color.sRGBComponents(hex: hex)
        return (c.r, c.g, c.b)
    }

    private func surfaces(_ theme: ResolvedTheme) -> [String] {
        let c = theme.colors
        return [c.canvas.light, c.surface.light, c.surfaceTop.light, c.surfaceBottom.light, c.inset.light]
    }

    /// A theme somebody wrote: tinted, darker light surfaces and its own accent.
    private func written() throws -> Theme {
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ThemeCatalog.anvil)) as! [String: Any]
        object["id"] = "sandstone"
        object["name"] = "Sandstone"
        var colors = object["colors"] as! [String: Any]
        for (role, light) in [("canvas", "#E3D3B8"), ("surface", "#EFE3CC"), ("inset", "#D8C6A6")] {
            var pair = colors[role] as? [String: Any] ?? ["dark": "#101010"]
            pair["light"] = light
            colors[role] = pair
        }
        colors["accent"] = ["light": "#E0A100", "dark": "#FFC933"]
        object["colors"] = colors
        return try JSONDecoder().decode(Theme.self, from: JSONSerialization.data(withJSONObject: object))
    }

    func testEveryTintReadsOnItsOwnWashOnEverySurfaceOfEveryTheme() throws {
        for theme in try ThemeCatalog.all + [written()] {
            let resolved = ResolvedTheme(theme)
            let ground = LegibleText.darkest(surfaces(resolved))
            let accent = [resolved.colors.accent?.light].compactMap { $0 }
            for hex in Self.tints + accent {
                for wash in Self.washes {
                    let words = LegibleText.readable(rgb(hex), on: ground, wash: wash)
                    for surface in surfaces(resolved) {
                        // A theme whose light surfaces run from dark to pale (Lumen is dark in both) is only held to
                        // its darkest one.
                        guard LegibleText.contrast(rgb(surface), (0, 0, 0)) > 7 else { continue }
                        let behind = LegibleText.blended(rgb(hex), over: rgb(surface), opacity: wash)
                        XCTAssertGreaterThanOrEqual(LegibleText.contrast(words, behind), LegibleText.minimumContrast,
                                                    "\(theme.id) \(hex) on \(surface) washed \(wash)")
                    }
                }
            }
        }
    }

    /// The bug itself: the plain colour on its own wash, as iOS draws a tinted button.
    func testThePlainColourDidNotReadThere() {
        for hex in ["#007AFF", "#F05A00", "#30B0C7", "#FFCC00"] {
            let behind = LegibleText.blended(rgb(hex), over: (1, 1, 1), opacity: LegibleText.systemWashOpacity)
            XCTAssertLessThan(LegibleText.contrast(rgb(hex), behind), 3.5, hex)
        }
    }

    /// Words on a solid button read in light and dark, for the accents of every theme and any colour a page chooses.
    func testWordsReadOnEverySolidFill() throws {
        for theme in try ThemeCatalog.all + [written()] {
            let c = ResolvedTheme(theme).colors, training = theme.palette?.areas?[.training]?.accent
            let white = "#FFFFFF"
            let light = [c.accent?.light ?? "#007AFF", training?.light ?? "#F05A00"] + Self.tints
            let dark = [c.accent?.dark ?? "#0A84FF", training?.dark ?? "#FF7A00"] + Self.tints
            for (fills, isDark, on) in [(light, false, c.onAccent?.light ?? white), (dark, true, c.onAccent?.dark ?? white)] {
                for hex in fills {
                    let ink = LegibleText.ink(rgb(on), on: rgb(hex), dark: isDark)
                    let fill = LegibleText.fill(rgb(hex), under: ink)
                    XCTAssertGreaterThanOrEqual(LegibleText.contrast(ink, fill), LegibleText.minimumContrast,
                                                "\(theme.id) \(on) on \(hex) dark \(isDark)")
                }
            }
        }
    }

    /// The same numbers as Android's `theSolidFillsMatchTheIPhones`.
    func testTheSolidFillsOfBlueAndOrange() {
        let white: RGB = (1, 1, 1), black: RGB = (0, 0, 0)
        for (hex, want) in [("#007AFF", "#0070EB"), ("#0A84FF", "#0974E0"), ("#F05A00", "#CA4C00")] {
            let fill = LegibleText.fill(rgb(hex), under: white)
            XCTAssertEqual(fill.r, rgb(want).r, accuracy: 0.006, hex)
            XCTAssertEqual(fill.g, rgb(want).g, accuracy: 0.006, hex)
            XCTAssertEqual(fill.b, rgb(want).b, accuracy: 0.006, hex)
        }
        // Training in dark: black on the bright orange, unchanged. White on it gives way to black there only.
        XCTAssertTrue(LegibleText.fill(rgb("#FF7A00"), under: black) == rgb("#FF7A00"))
        XCTAssertTrue(LegibleText.ink(white, on: rgb("#FF7A00"), dark: true) == black)
        XCTAssertTrue(LegibleText.ink(white, on: rgb("#0A84FF"), dark: true) == white)
        XCTAssertTrue(LegibleText.ink(white, on: rgb("#FFCC00"), dark: false) == white)
    }

    func testAnAlreadyReadableColourIsLeftAlone() {
        let c = LegibleText.readable((0.1, 0.1, 0.4), on: (1, 1, 1), wash: 0.18)
        XCTAssertTrue(c == (0.1, 0.1, 0.4))
    }

    func testDarkeningKeepsTheHueOrder() {
        let c = LegibleText.readable(rgb("#FFCC00"), on: (1, 1, 1), wash: 0.18)
        XCTAssertGreaterThan(c.r, c.g)
        XCTAssertGreaterThanOrEqual(c.g, c.b)
    }

    @MainActor
    func testTheGroundFollowsTheThemeDrawnNow() throws {
        let theme = try written()
        let expected = LegibleText.darkest(surfaces(ResolvedTheme(theme)))
        let ground = ThemeStore.drawingPreview(of: theme) { LegibleText.lightGround() }
        XCTAssertTrue(ground == expected)
        XCTAssertTrue(ground == rgb("#D8C6A6"))
    }

    #if os(macOS)
    /// In dark the colour comes back as it was; in light it is the darkened one.
    @MainActor
    func testOnlyLightAppearanceChanges() throws {
        func shown(_ color: Color, _ name: NSAppearance.Name) throws -> RGB {
            var out: RGB = (0, 0, 0)
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                let c = NSColor(color).usingColorSpace(.sRGB)!
                out = (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
            }
            return out
        }
        let orange = Color(light: "#F05A00", dark: "#FF9F36")
        for words in [orange.legibleText, orange.legibleOnWash()] {
            let dark = try shown(words, .darkAqua), light = try shown(words, .aqua)
            XCTAssertEqual(dark.r, rgb("#FF9F36").r, accuracy: 0.005)
            XCTAssertEqual(dark.g, rgb("#FF9F36").g, accuracy: 0.005)
            XCTAssertEqual(dark.b, rgb("#FF9F36").b, accuracy: 0.005)
            XCTAssertGreaterThanOrEqual(LegibleText.contrast(light, (1, 1, 1)), LegibleText.minimumContrast)
        }
    }
    #endif
}
