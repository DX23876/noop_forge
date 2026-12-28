import XCTest
import SwiftUI
@testable import StrandDesign

/// Themes that do not ship with the app (`ThemeStore.register`): a registered theme resolves its colours, corners and
/// fonts like a bundled one, choosing it replaces the one reference the app reads (`ThemeStore.current`), a bundled id
/// cannot be taken over, and an unknown id draws the fallback. Every test leaves the store as it found it.
final class ThemeRegistryTests: XCTestCase {
    private typealias Profile = NoopVisualStyle.ForgeColorProfile

    private var savedSelection = ""
    private var savedSkin = NoopVisualStyle.ChromeSkin.standard

    override func setUp() {
        super.setUp()
        savedSelection = ThemeStore.selectedId
        savedSkin = NoopVisualStyle.skin
    }

    override func tearDown() {
        for theme in ThemeStore.all where !ThemeStore.isBundled(theme.id) { ThemeStore.unregister(id: theme.id) }
        for theme in ThemeCatalog.all { ThemeStore.reset(theme.id) }
        ThemeStore.select(savedSelection)
        NoopVisualStyle.skin = savedSkin
        super.tearDown()
    }

    /// A theme as an import would bring it: a JSON document with Colorful's values under a new id, its own accent, corners,
    /// figure face, day sky and area tints, and every optional group left out.
    private func imported(id: String = "harbour", accent: String = "#1E6FA8") -> Theme {
        var object = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(ThemeCatalog.colorful)) as! [String: Any]
        object["id"] = id
        object["name"] = "Harbour"
        object["scheme"] = "dark"
        var colors = object["colors"] as! [String: Any]
        colors["accent"] = ["light": accent, "dark": accent]
        object["colors"] = colors
        var fonts = object["fonts"] as! [String: Any]
        fonts["figure"] = ["family": "Outfit", "weight": "regular"]
        object["fonts"] = fonts
        object["radii"] = ["card": 20, "inner": 12, "control": 10, "button": 14, "panel": 24, "tile": 15]
        object["scene"] = ["daySky": true]
        object["tabBar"] = ["tint": "areas"]
        let data = try! JSONSerialization.data(withJSONObject: object)
        return try! JSONDecoder().decode(Theme.self, from: data)
    }

    func testABundledThemeIsDrawnAsTheWearerChangedItUntilItIsReset() {
        let shipped = ThemeCatalog.lumen
        ThemeStore.select("lumen")
        XCTAssertFalse(ThemeStore.adjust(imported()), "only a theme that ships is adjusted")
        XCTAssertTrue(ThemeStore.adjust(imported(id: "lumen")))
        XCTAssertTrue(ThemeStore.isAdjusted("lumen"))
        XCTAssertEqual(ThemeStore.theme(id: "lumen")?.radii.card, 20)
        XCTAssertEqual(ThemeStore.current.radii.card, 20)
        XCTAssertEqual(ThemeStore.all.map(\.id), ThemeCatalog.all.map(\.id), "it is no second theme")
        XCTAssertEqual(ThemeStore.shipped("lumen"), shipped)

        ThemeStore.reset("lumen")
        XCTAssertFalse(ThemeStore.isAdjusted("lumen"))
        XCTAssertEqual(ThemeStore.selectedId, "lumen", "it stays chosen")
        XCTAssertEqual(ThemeStore.current.radii.card, shipped.radii.card)
    }

    func testARegisteredThemeResolvesItsColoursCornersAndFonts() {
        XCTAssertTrue(ThemeStore.register(imported()))
        XCTAssertEqual(ThemeStore.all.map(\.id), ThemeCatalog.all.map(\.id) + ["harbour"])
        XCTAssertEqual(Profile(rawValue: "harbour")?.rawValue, "harbour")
        XCTAssertTrue(Profile.allCases.contains(Profile(rawValue: "harbour")!))

        ThemeStore.select("harbour")
        NoopVisualStyle.skin = .forge
        let current = ThemeStore.current
        XCTAssertEqual(current.id, "harbour")
        XCTAssertEqual(NoopVisualStyle.forgeProfile.rawValue, "harbour")
        XCTAssertEqual(current.colors.accent, ThemeColorPair(light: "#1E6FA8", dark: "#1E6FA8"))
        XCTAssertEqual(current.scheme, .dark)
        XCTAssertEqual(current.radii.card, 20)
        XCTAssertEqual(current.radii.tile, 15)
        XCTAssertEqual(current.radii.sheet, ThemeDefaults.Radius.sheet, "a corner left out takes the default")
        XCTAssertFalse(current.isDefault(.figure))
        XCTAssertTrue(current.isDefault(.body))
        XCTAssertEqual(ThemeFonts.choice(.figure).family, "Outfit")
        XCTAssertNotNil(ThemeFonts.resolvedFamily("Outfit"))
        // What the code did by theme name before comes from the theme's own data.
        XCTAssertTrue(current.theme.daySky)
        XCTAssertFalse(current.theme.drawsAtmosphere)
        XCTAssertEqual(current.resolvedTabBar.tint, .areas)
        XCTAssertFalse(current.theme.followsWearerAccent)
    }

    func testChoosingAThemeReplacesTheOneReference() {
        ThemeStore.register(imported())
        ThemeStore.select("anvil")
        let anvil = ThemeStore.current
        XCTAssertTrue(ThemeStore.current === anvil, "reading again hands out the same reference")
        ThemeStore.select("anvil")
        XCTAssertTrue(ThemeStore.current === anvil, "choosing the same theme again keeps it")

        ThemeStore.select("harbour")
        let harbour = ThemeStore.current
        XCTAssertFalse(harbour === anvil)
        XCTAssertEqual(harbour.id, "harbour")

        // Registering the chosen theme again (an editor's next step) replaces the reference with the new values.
        XCTAssertTrue(ThemeStore.register(imported(accent: "#2A7F62")))
        XCTAssertFalse(ThemeStore.current === harbour)
        XCTAssertEqual(ThemeStore.current.colors.accent?.light, "#2A7F62")
        XCTAssertEqual(ThemeStore.all.filter { $0.id == "harbour" }.count, 1)

        // Removing it chooses the fallback in its place; registering it again does not take the choice back.
        XCTAssertTrue(ThemeStore.unregister(id: "harbour"))
        XCTAssertEqual(ThemeStore.current.id, ThemeCatalog.fallbackId)
        XCTAssertEqual(ThemeStore.selectedId, ThemeCatalog.fallbackId)
        ThemeStore.register(imported())
        XCTAssertEqual(ThemeStore.current.id, ThemeCatalog.fallbackId)
    }

    /// The revision a root view keys its redraw on moves when the chosen theme's content changes under its id, and not
    /// for a change of selection or for a theme that is not chosen.
    func testTheRevisionCountsContentChangesOfTheChosenThemeOnly() {
        ThemeStore.select("anvil")
        let start = ThemeStore.revision
        ThemeStore.register(imported())
        XCTAssertEqual(ThemeStore.revision, start, "a theme that is not chosen")
        ThemeStore.select("harbour")
        XCTAssertEqual(ThemeStore.revision, start, "a change of selection")
        ThemeStore.register(imported(accent: "#2A7F62"))
        XCTAssertEqual(ThemeStore.revision, start + 1, "the chosen theme saved again")
        ThemeStore.unregister(id: "harbour")
        XCTAssertEqual(ThemeStore.revision, start + 2, "the chosen theme removed")
    }

    func testAChangePostsTheNotice() {
        ThemeStore.select("anvil")
        let posted = expectation(forNotification: ThemeStore.didChange, object: nil)
        ThemeStore.select("lumen")
        wait(for: [posted], timeout: 1)
    }

    func testABundledIdCannotBeTakenOver() {
        XCTAssertFalse(ThemeStore.register(imported(id: "colorful")))
        XCTAssertFalse(ThemeStore.register(imported(id: "lumen")))
        XCTAssertEqual(ThemeStore.theme(id: "colorful"), ThemeCatalog.colorful)
        XCTAssertFalse(ThemeStore.unregister(id: "anvil"))
        XCTAssertEqual(ThemeStore.theme(id: "anvil"), ThemeCatalog.anvil)
        // An id outside the schema's pattern is refused as well.
        for bad in ["", "x", "Harbour", "9lives", "has space", String(repeating: "a", count: 33)] {
            XCTAssertFalse(ThemeStore.register(imported(id: bad)), bad)
        }
        XCTAssertEqual(ThemeStore.all.map(\.id), ThemeCatalog.all.map(\.id))
    }

    /// An id no theme is known by is never chosen: the fallback is, so every reader of the choice names a theme that
    /// exists (a deleted theme's tile, a stored id whose file is gone).
    func testAnUnknownIdFallsBack() {
        ThemeStore.select("anvil")
        ThemeStore.select("never-registered")
        XCTAssertEqual(ThemeStore.selectedId, ThemeCatalog.fallbackId)
        XCTAssertEqual(ThemeStore.current.id, "colorful")
        XCTAssertEqual(NoopVisualStyle.forgeProfile, .colorful)
        XCTAssertNil(Profile(rawValue: "never-registered"))
        XCTAssertEqual(Profile.resolve("never-registered"), .colorful)
        ThemeStore.select(nil)
        XCTAssertEqual(ThemeStore.current.id, "colorful")
    }

    func testARegisteredThemeIsClamped() {
        let wild = Theme(id: "wild", name: "Wild", scheme: .system, colors: ThemeCatalog.colorful.colors,
                         fonts: ThemeCatalog.defaultFonts, radii: ThemeRadii(card: 500, inner: -3, control: 12, button: 16, panel: 20),
                         spacing: ThemeCatalog.colorful.spacing, card: ThemeCatalog.colorful.card, ring: ThemeCatalog.colorful.ring)
        XCTAssertTrue(ThemeStore.register(wild))
        XCTAssertEqual(ThemeStore.theme(id: "wild")?.radii.card, ThemeLimits.radius.upperBound)
        XCTAssertEqual(ThemeStore.theme(id: "wild")?.radii.inner, 0)
    }

    /// The token values the bundled themes draw through the one reference are exactly their catalogue values, so the
    /// move to the reference changed nothing on screen.
    func testTheBundledThemesDrawTheirCatalogueValues() {
        NoopVisualStyle.skin = .forge
        for theme in ThemeCatalog.all {
            ThemeStore.select(theme.id)
            let current = ThemeStore.current
            XCTAssertEqual(current.theme, theme, theme.id)
            XCTAssertEqual(current.radii, theme.radii, theme.id)
            XCTAssertEqual(current.spacing, theme.spacing, theme.id)
            XCTAssertEqual(current.colors, theme.colors, theme.id)
            XCTAssertEqual(current.resolvedWashes, theme.resolvedWashes, theme.id)
            XCTAssertEqual(current.resolvedChrome, theme.resolvedChrome, theme.id)
            XCTAssertEqual(current.resolvedScene, theme.resolvedScene, theme.id)
            XCTAssertEqual(ThemeControls.active, theme.controls ?? .standard, theme.id)
            XCTAssertEqual(ThemeTypography.active, theme.typography ?? .standard, theme.id)
            for role in ThemeFonts.Role.allCases {
                XCTAssertEqual(current.isDefault(role), ThemeFonts.role(role, in: theme.fonts) == ThemeFonts.defaultRole(role),
                               "\(theme.id) \(role)")
            }
        }
    }

    func testTheColourMemoStaysBounded() {
        let memo = DynamicColorMemo()
        for i in 0..<(DynamicColorMemo.generation * 5) {
            let hex = String(format: "#%06X", i)
            memo.store(.clear, .init(light: hex, dark: hex))
        }
        XCTAssertLessThanOrEqual(memo.count, 2 * DynamicColorMemo.generation)
        // A colour asked for again is kept as the newer ones arrive.
        let kept = DynamicColorMemo.Pair(light: "#ABCDEF", dark: "#ABCDEF")
        memo.store(.clear, kept)
        for i in 0..<(DynamicColorMemo.generation * 3) {
            let hex = String(format: "#%06X", 0x100000 + i)
            memo.store(.clear, .init(light: hex, dark: hex))
            if i % 100 == 0 { XCTAssertNotNil(memo.color(kept)) }
        }
        XCTAssertNotNil(memo.color(kept))
    }

    func testTheLanguageScriptsComeFromTheGeneratedTable() {
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "ru"), [.latin, .cyrillic])
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "pt-BR"), [.latin])
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "pl"), [.latin, .latinExtended])
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "el"), [.latin, .greek])
        XCTAssertEqual(ThemeFontScript.required(forLanguage: "vi"), [.latin, .vietnamese])
        XCTAssertEqual(ThemeFonts.familyKey("Instrument Sans"), "instrumentsans")
    }

    /// Rounding the corners moves the whole ladder in proportion to the card, and from square cards it takes the
    /// fallback theme's proportions, so no corner (the rings' card, `xxl`, among them) stays square.
    func testCornersScaleAsOneLadderAlsoFromSquare() {
        let lumen = ThemeCatalog.lumen.radii
        let square = lumen.scaled(toCard: 0)
        XCTAssertEqual(square.card, 0)
        XCTAssertEqual(square.xxl, 0)
        XCTAssertEqual(square.inner, 0)
        let round = square.scaled(toCard: 14)
        let reference = ThemeCatalog.colorful.radii
        XCTAssertEqual(round.card, 14)
        XCTAssertEqual(round.inner, reference.inner)
        XCTAssertEqual(round.xxl, reference.xxl)
        XCTAssertGreaterThan(round.feature, 0)
        let doubled = reference.scaled(toCard: 28)
        XCTAssertEqual(doubled.inner, reference.inner * 2)
        XCTAssertEqual(doubled.xxl, ThemeLimits.radius.upperBound, "held in the limits")
    }
}
