import XCTest
import SwiftUI
@testable import StrandDesign

/// The token extension of docs/fork/design/THEME_TOKEN_MAP.md: the radius ladder keeps the numbers the screens drew
/// before themes, a theme file may leave the ladder out, and literal text styles map to roles by one rule.
final class ThemeTokenLadderTests: XCTestCase {
    private typealias Profile = NoopVisualStyle.ForgeColorProfile

    func testEveryBundledThemeKeepsTheLadderDefaults() {
        // Lumen sets its own large corners (sheet, feature and hero card close to its 22 point card); every other
        // bundled theme draws the numbers the screens drew before themes.
        for theme in ThemeStore.all where theme.id != Profile.lumen.rawValue {
            let r = theme.radii
            let ladder = ["xs": r.xs, "s": r.s, "m": r.m, "l": r.l, "tile": r.tile, "sheet": r.sheet, "xl": r.xl,
                          "feature": r.feature, "xxl": r.xxl]
            XCTAssertEqual(ladder, ThemeRadii.ladderDefaults, theme.id)
        }
        let lumen = Profile.lumen.theme.radii
        XCTAssertEqual([lumen.sheet, lumen.xl, lumen.feature, lumen.xxl], [24, 22, 22, 24])
    }

    func testTheLadderDefaultsAreTheInitialiserDefaults() {
        let r = ThemeRadii(card: 1, inner: 1, control: 1, button: 1, panel: 1)
        XCTAssertEqual([r.xs, r.s, r.m, r.l, r.tile, r.sheet, r.xl, r.feature, r.xxl], [4, 6, 8, 16, 18, 20, 22, 24, 28])
    }

    func testAThemeFileWithoutTheLadderTakesItsDefaults() throws {
        let json = #"{"card": 22, "inner": 12, "control": 12, "button": 16, "panel": 22, "xl": 30}"#
        let r = try JSONDecoder().decode(ThemeRadii.self, from: Data(json.utf8))
        XCTAssertEqual(r.card, 22)
        XCTAssertEqual(r.xl, 30)
        XCTAssertEqual(r.xs, 4)
        XCTAssertEqual(r.xxl, 28)
        // And a round trip keeps every step.
        let back = try JSONDecoder().decode(ThemeRadii.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(back, r)
    }

    func testARoleIsStillRequired() {
        let json = #"{"card": 22, "inner": 12, "control": 12, "button": 16}"#
        XCTAssertThrowsError(try JSONDecoder().decode(ThemeRadii.self, from: Data(json.utf8)))
    }

    func testClampingReachesTheLadder() {
        let r = ThemeRadii(card: 14, inner: 10, control: 10, button: 12, panel: 14, xs: -2, xxl: 99)
            .clamped(to: ThemeLimits.radius)
        XCTAssertEqual(r.xs, 0)
        XCTAssertEqual(r.xxl, 32)
        XCTAssertEqual(r.l, 16)
    }

    func testLiteralStylesMapToRolesByRule() {
        typealias R = ThemeFonts.Role
        let cases: [(Font.TextStyle, Font.Weight?, Font.Design, R)] = [
            (.callout, .semibold, .default, .label),
            (.body, .semibold, .default, .label),
            (.subheadline, .semibold, .default, .label),
            (.footnote, .semibold, .default, .label),
            (.caption, .bold, .default, .label),
            (.callout, nil, .default, .body),
            (.subheadline, .medium, .default, .body),
            (.body, nil, .default, .body),
            (.footnote, .medium, .default, .caption),
            (.caption, nil, .default, .caption),
            (.caption2, nil, .default, .caption),
            (.headline, nil, .default, .headline),
            (.headline, .bold, .default, .headline),
            (.title2, .bold, .default, .section),
            (.title3, .semibold, .default, .section),
            (.headline, .bold, .rounded, .figure),
            (.caption, nil, .rounded, .figure),
            (.title2, .bold, .rounded, .title),
            (.largeTitle, .bold, .rounded, .title),
            (.body, nil, .serif, .editorial),
        ]
        for (style, weight, design, role) in cases {
            XCTAssertEqual(ThemeFonts.role(style: style, weight: weight, design: design), role,
                           "\(style) \(String(describing: weight)) \(design)")
        }
    }

    func testDefaultThemesDrawTheLiteral() {
        let colorful = Profile.colorful.theme
        XCTAssertEqual(ThemeFonts.text(.callout, weight: .semibold, theme: colorful),
                       Font.system(.callout, design: .default, weight: .semibold))
        XCTAssertEqual(ThemeFonts.text(.headline, design: .rounded, theme: colorful),
                       Font.system(.headline, design: .rounded, weight: nil))
        XCTAssertEqual(ThemeFonts.fixed(13, weight: .bold, theme: colorful), Font.system(size: 13, weight: .bold, design: .default))
        XCTAssertEqual(ThemeFonts.fixed(34, weight: .bold, design: .rounded, theme: colorful),
                       Font.system(size: 34, weight: .bold, design: .rounded))
    }
}
