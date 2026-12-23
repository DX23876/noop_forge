import XCTest
import SwiftUI
@testable import StrandDesign

/// The ring style and the page washes a theme carries: the older profiles draw as before, a themed one applies its own.
final class ThemeStyleTests: XCTestCase {
    func testTheOlderProfilesKeepTheStandardRing() {
        for id in ["colorful", "stone", "slate", "sage", "ember"] {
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

    func testWashesKeepTheirEarlierValues() {
        let colorful = ThemeCatalog.colorful.resolvedWashes
        XCTAssertEqual(colorful.today, ThemeColorPair(light: "#CFE4FF", dark: "#12335F"))
        XCTAssertEqual(colorful.training, ThemeColorPair(light: "#F2F2F7", dark: "#000000"))
        XCTAssertEqual(colorful.energy, ThemeColorPair(light: "#FFE4C2", dark: "#4A2509"))
        for theme in [ThemeCatalog.stone, ThemeCatalog.slate, ThemeCatalog.sage, ThemeCatalog.ember, ThemeCatalog.lumen] {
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
        let data = try JSONEncoder().encode(ThemeCatalog.stone)
        let back = try JSONDecoder().decode(Theme.self, from: data)
        XCTAssertEqual(back, ThemeCatalog.stone)
        // A theme document from before washes decodes with none.
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["washes"] = nil
        let old = try JSONDecoder().decode(Theme.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.washes)
    }
}
