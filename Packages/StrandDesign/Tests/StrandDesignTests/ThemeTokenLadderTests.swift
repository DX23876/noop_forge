import XCTest
import SwiftUI
@testable import StrandDesign

/// The token extension of docs/fork/design/THEME_TOKEN_MAP.md: the radius ladder keeps the numbers the screens drew
/// before themes, a theme file may leave the ladder out, and literal text styles map to roles by one rule.
final class ThemeTokenLadderTests: XCTestCase {
    private typealias Profile = NoopVisualStyle.ForgeColorProfile
    /// The five themes from before the theme engine.
    private static let older: Set<String> = ["colorful"]

    /// The corners the screens drew before themes, written out so a change of the generated defaults fails here.
    private static let ladderBeforeThemes: [String: Double] = ["xs": 4, "s": 6, "m": 8, "l": 16, "tile": 18, "sheet": 20,
                                                               "xl": 22, "feature": 24, "xxl": 28]

    func testEveryBundledThemeKeepsTheLadderDefaults() {
        // Lumen sets its own corners (a board tile at its 22 point card, the hero card 24, a sheet and the largest
        // stage 26, as the reference reads), and so do the later themes; Colorful draws the numbers the screens drew before themes.
        for theme in ThemeStore.all where Self.older.contains(theme.id) {
            let r = theme.radii
            let ladder = ["xs": r.xs, "s": r.s, "m": r.m, "l": r.l, "tile": r.tile, "sheet": r.sheet, "xl": r.xl,
                          "feature": r.feature, "xxl": r.xxl]
            XCTAssertEqual(ladder, Self.ladderBeforeThemes, theme.id)
        }
        let d = ThemeDefaults.Radius.self
        XCTAssertEqual(["xs": d.xs, "s": d.s, "m": d.m, "l": d.l, "tile": d.tile, "sheet": d.sheet, "xl": d.xl,
                        "feature": d.feature, "xxl": d.xxl], Self.ladderBeforeThemes, "the generated defaults")
        let lumen = Profile.lumen.theme.radii
        XCTAssertEqual([lumen.tile, lumen.sheet, lumen.xl, lumen.feature, lumen.xxl], [22, 26, 22, 24, 26])
    }

    func testTheOlderThemesKeepEachPagesSpacing() {
        // Today 22, a pushed page 16, the card stacks 14 and 16: the numbers each page drew before themes.
        for theme in ThemeStore.all where Self.older.contains(theme.id) {
            let s = theme.spacing
            XCTAssertEqual([s.gutter, s.gutterToday, s.gutterDetail, s.cardGapTab, s.cardGapDetail], [16, 22, 16, 14, 16],
                           theme.id)
            XCTAssertNil(theme.typography, theme.id)
        }
        let lumen = Profile.lumen.theme.spacing
        XCTAssertEqual([lumen.gutter, lumen.gutterToday, lumen.gutterDetail, lumen.cardGapTab, lumen.cardGapDetail],
                       [20, 20, 20, 12, 12])
    }

    func testAThemeFileWithoutThePageSpacingTakesItsDefaults() throws {
        let json = #"{"gutter": 18, "cardPadding": 16, "cardGap": 12, "cardGapTab": 10}"#
        let s = try JSONDecoder().decode(ThemeSpacing.self, from: Data(json.utf8))
        XCTAssertEqual([s.gutterToday, s.gutterDetail, s.cardGapTab, s.cardGapDetail], [22, 16, 10, 16])
    }

    func testTypographyDefaultsAndFigureWeightStep() throws {
        let standard = try JSONDecoder().decode(ThemeTypography.self, from: Data("{}".utf8))
        XCTAssertEqual(standard, .standard)
        XCTAssertNil(standard.unitScale)
        XCTAssertEqual(standard.unitSize(figureSize: 22), 11)
        XCTAssertEqual(ThemeTypography(headerTitleScale: 5, unitScale: 0.1, figureWeightStep: 9).clamped(),
                       ThemeTypography(headerTitleScale: 2, unitScale: 0.3, figureWeightStep: 2))
        let lumen = Profile.lumen.theme
        XCTAssertEqual(lumen.typography?.figureWeightStep, 0)
        // Step 0: every figure at the theme's light weight; the standard step keeps light, regular and medium.
        XCTAssertEqual([20, 30, 46].map { ThemeFonts.figureWeight(size: $0, theme: lumen) }, [.light, .light, .light])
        let colorful = Profile.colorful.theme
        XCTAssertEqual([20, 30, 46].map { ThemeFonts.figureWeight(size: $0, theme: colorful) }, [.medium, .regular, .light])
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
