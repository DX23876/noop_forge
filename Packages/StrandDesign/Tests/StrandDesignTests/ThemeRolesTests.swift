import SwiftUI
import XCTest
@testable import StrandDesign

/// How a theme draws the building blocks (`ThemeRoles`, `ThemeBackdrop`): a theme without the groups draws exactly what
/// the code drew before them, a theme with them reaches the shared readers, and the shipped design reads none.
final class ThemeRolesTests: XCTestCase {
    private static let places: Set<String> = ["tarn", "alpine", "oldtown"]

    private var savedSelection = ""
    private var savedSkin = NoopVisualStyle.ChromeSkin.standard

    override func setUp() {
        super.setUp()
        savedSelection = ThemeStore.selectedId
        savedSkin = NoopVisualStyle.skin
    }

    override func tearDown() {
        for theme in ThemeStore.all where !ThemeStore.isBundled(theme.id) { ThemeStore.unregister(id: theme.id) }
        ThemeStore.select(savedSelection)
        NoopVisualStyle.skin = savedSkin
        super.tearDown()
    }

    private func draw(_ groups: [String: Any]) throws {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ThemeCatalog.colorful)) as? [String: Any])
        object["id"] = "workbench"
        object.merge(groups) { _, new in new }
        let theme = try JSONDecoder().decode(Theme.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(ThemeStore.register(theme))
        ThemeStore.select("workbench")
        NoopVisualStyle.skin = .forge
    }

    // MARK: Nothing changes without the groups

    /// The fixtures were written before the groups: each still decodes to the catalogue's theme, brings none of them,
    /// and every shared reader answers the literal it had.
    func testAThemeFileFromBeforeTheGroupsResolvesToTheOldLiterals() throws {
        var fixtures = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { fixtures.deleteLastPathComponent() }
        fixtures.appendPathComponent("StrandCore/Tests/ThemeFixtures/canonical")
        NoopVisualStyle.skin = .forge
        for bundled in ThemeCatalog.all {
            let data = try Data(contentsOf: fixtures.appendingPathComponent("\(bundled.id).json"))
            let theme = try JSONDecoder().decode(Theme.self, from: data)
            XCTAssertEqual(theme, bundled)
            XCTAssertNil(theme.charts)
            // Forge is the one shipped theme with stage colours of its own.
            XCTAssertEqual(theme.sleepStages != nil, bundled.id == "forge-heat")
            XCTAssertNil(theme.rating)
            // Three themes stand on a place and bring their own header.
            XCTAssertEqual(theme.header != nil, Self.places.contains(bundled.id))
            XCTAssertNil(theme.night)
            XCTAssertEqual(theme.background != nil, Self.places.contains(bundled.id))

            ThemeStore.select(bundled.id)
            XCTAssertEqual(ChartLook.line, StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            XCTAssertEqual(ChartLook.line(or: 1), StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            XCTAssertEqual(ChartLook.grid, StrokeStyle(lineWidth: 0.5))
            XCTAssertEqual(ChartLook.endDot, 8)
            XCTAssertEqual(ChartLook.endSymbol, 50)
            XCTAssertEqual(ChartLook.past, 0.4)
            XCTAssertEqual(ChartLook.range, 0.16)
            XCTAssertEqual(ChartLook.barRadius(or: 2), 2)
            XCTAssertEqual(ChartLook.lineTone(.red), .red)
            for stage in SleepStage.allCases { XCTAssertEqual(ThemeSleepStages.activeColor(stage) != nil, bundled.id == "forge-heat") }
            XCTAssertEqual(ThemeSleepStages.active.mark, .plain)
            XCTAssertEqual(ThemeHeader.active.surface, .plain)
            XCTAssertEqual(ThemeHeader.active.figure(.largeTitle), .largeTitle)
            XCTAssertEqual(ThemeNight.activeTop, .standard)
            XCTAssertEqual(ThemeBackdropKind.active, Self.places.contains(bundled.id) ? .scene(bundled.id) : .none)
        }
    }

    func testTheShippedDesignReadsNoGroup() throws {
        try draw(["charts": ["lineWidth": 4, "endPoint": false], "header": ["surface": "card"], "background": "gradient",
                  "night": ["top": "plain"], "sleepStages": ["mark": "height"]])
        NoopVisualStyle.skin = .standard
        XCTAssertEqual(ChartLook.endDot, 8)
        XCTAssertEqual(ChartLook.line.lineWidth, 2.5)
        XCTAssertNil(ChartLook.grid)
        XCTAssertEqual(ThemeHeader.active, .standard)
        XCTAssertEqual(ThemeNight.activeTop, .standard)
        XCTAssertEqual(ThemeBackdropKind.active, .none)
        XCTAssertEqual(ThemeSleepStages.active, .standard)
    }

    // MARK: A good verdict

    /// A theme without `palette.status.good` draws a good verdict in the call site's own colour, as before the key.
    func testAGoodVerdictKeepsTheCallSitesColourWithoutTheKey() throws {
        try draw(["palette": ["status": ["warning": ["light": "#8A3000", "dark": "#FFC05E"]]]])
        XCTAssertEqual(ThemePalette.good(or: .red), .red)
        for theme in ThemeCatalog.all where theme.palette?.status?.good == nil {
            ThemeStore.select(theme.id)
            XCTAssertEqual(ThemePalette.good(or: .red), .red, theme.id)
        }
        XCTAssertNil(ThemeCatalog.all.first { $0.id == "lumen" }?.palette?.status?.good)
    }

    func testAGoodVerdictTakesTheThemesColourInTheNewDesignOnly() throws {
        let pair = ThemeColorPair(light: "#2B7A60", dark: "#9FD8BE")
        try draw(["palette": ["status": ["good": ["light": pair.light, "dark": pair.dark]]]])
        XCTAssertEqual(ThemeStore.current.palette?.status?.good, pair)
        XCTAssertNotEqual(ThemePalette.good(or: .red), .red)
        XCTAssertEqual(StrandPalette.statusPositive, ThemePalette.good(or: .red), "one green for one meaning")
        NoopVisualStyle.skin = .standard
        XCTAssertEqual(ThemePalette.good(or: .red), .red)
    }

    // MARK: Charts

    func testAThemesChartsReachTheOneReader() throws {
        try draw(["charts": ["line": "neutral", "lineWidth": 4, "endPoint": false, "gridWidth": 0, "rangeOpacity": 0.3,
                             "pastOpacity": 0.6, "barRadius": 0, "estimated": "dotted"]])
        XCTAssertEqual(ChartLook.line.lineWidth, 4)
        XCTAssertEqual(ChartLook.endDot, 4, "without a dot the line ends at its own width")
        XCTAssertEqual(ChartLook.endSymbol, .pi * 4, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(ChartLook.grid).lineWidth, 0.001)
        XCTAssertEqual(ChartLook.range, 0.3)
        XCTAssertEqual(ChartLook.past, 0.6)
        XCTAssertEqual(ChartLook.barRadius(or: 6), 0)
        XCTAssertNotEqual(ChartLook.lineTone(.red), .red, "a neutral line takes the main text colour")
    }

    /// Dashes and dots differ from a full line and from each other by shape alone.
    func testAnEstimatedStretchIsAlwaysBroken() throws {
        for mark in ThemeEstimateMark.allCases {
            try draw(["charts": ["estimated": mark.rawValue]])
            let stroke = ChartLook.estimated()
            XCTAssertEqual(stroke.lineWidth, 2.5)
            XCTAssertEqual(stroke.dash.count, 2)
            XCTAssertGreaterThan(stroke.dash[1], stroke.lineWidth, "the gap must outlast the round ends")
            XCTAssertEqual(stroke.dash[0] < 0.1, mark == .dotted)
        }
    }

    func testARegisteredThemesChartsAreClamped() throws {
        try draw(["charts": ["lineWidth": 40, "gridWidth": -3, "rangeOpacity": 0, "pastOpacity": 9, "barRadius": 99]])
        XCTAssertEqual(ThemeCharts.active, ThemeCharts(lineWidth: 5, gridWidth: 0, rangeOpacity: 0.08, pastOpacity: 1, barRadius: 12))
    }

    // MARK: Sleep stages

    func testStageColoursAreASetAndTheMarkNeedsNoColour() throws {
        let colors = ["awake": "#F2F2F2", "rem": "#A98BE0", "light": "#4A69BC", "deep": "#2B3E86"]
            .mapValues { ["light": $0, "dark": $0] }
        try draw(["sleepStages": ["colors": colors, "mark": "height"]])
        XCTAssertEqual(StrandPalette.sleepStageColor(.rem), Color(light: "#A98BE0", dark: "#A98BE0"))
        XCTAssertEqual(ThemeSleepStages.active.mark, .height)
        let shares = [SleepStage.awake, .rem, .light, .deep].map(ThemeStageMark.height.share)
        XCTAssertEqual(shares, shares.sorted(by: >))
        XCTAssertEqual(Set(shares).count, 4)

        let size = CGSize(width: 40, height: 8)
        let patterns = SleepStage.allCases.map { ThemeStageMark.pattern.pattern($0, in: size).description }
        XCTAssertEqual(Set(patterns).count, 4)
        for stage in SleepStage.allCases {
            XCTAssertTrue(ThemeStageMark.height.pattern(stage, in: size).isEmpty)
            XCTAssertEqual(ThemeStageMark.pattern.share(of: stage), 1)
        }
    }

    // MARK: Rating

    func testAValueFallsIntoOneOfFiveSteps() {
        XCTAssertEqual([0, 19.9, 20, 50, 79, 80, 100, 140, -5].map { ThemeRatingStep($0, in: 0...100)?.place },
                       [1, 1, 2, 3, 4, 5, 5, 5, 1])
        XCTAssertNil(ThemeRatingStep(.nan, in: 0...100))
        XCTAssertNil(ThemeRatingStep(3, in: 5...5))
        let colours = ThemeRatingStep.allCases.map { ThemeDefaults.rating[$0] }
        XCTAssertEqual(Set(colours).count, 5)
    }

    // MARK: Pulse and trail

    func testAPulseHasTheThemesColoursOnEveryCurveAndTheAppsWithoutAll() {
        let tone = { ThemeColorPair(light: $0, dark: $0) }
        let levels = ThemePulse(calm: tone("#000000"), hot: tone("#306090"), peak: tone("#FFFFFF")).levels
        XCTAssertEqual(levels?.map(\.light), ["#000000", "#102030", "#204060", "#306090", "#98B0C8", "#FFFFFF"])
        XCTAssertNil(ThemePulse(calm: tone("#000000"), hot: tone("#306090")).levels)
        XCTAssertNil(ThemeCatalog.colorful.pulse, "the standard look keeps the scale from blue to red")
    }

    func testEveryBundledThemeWithItsOwnLookDrawsTheTrailInItsOwnMaterial() {
        let styles = ThemeCatalog.all.filter { $0.id != "colorful" }.map { $0.trail?.style }
        XCTAssertFalse(styles.contains(nil))
        // The photographed places share one material; every other look has a trail of its own.
        let places: Set = ["alpine", "oldtown", "tarn"]
        let own = ThemeCatalog.all.filter { $0.id != "colorful" && !places.contains($0.id) }.map { $0.trail?.style }
        XCTAssertEqual(Set(own).count, own.count)
        for theme in ThemeCatalog.all where theme.trail != nil { XCTAssertNotNil(theme.pulse?.levels, theme.id) }
    }

    // MARK: Header and night

    func testTheHeaderRoleReachesTheSharedFigures() throws {
        let plain = StrandFont.heroNumber
        try draw(["header": ["surface": "tint", "figureWeight": "bold", "figureWidth": "condensed"]])
        XCTAssertEqual(ThemeHeader.active.surface, .tint)
        XCTAssertNotEqual(StrandFont.heroNumber, plain)
        XCTAssertEqual(ThemeHeader.active.figure(.largeTitle), Font.largeTitle.weight(.bold).width(.condensed))
    }

    func testTheNightFallsBackToTheSkyWithoutAScene() throws {
        try draw(["night": ["top": "scene"]])
        XCTAssertEqual(ThemeNight.activeTop, .sky)
        try draw(["night": ["top": "scene"], "background": "scene:test"])
        XCTAssertEqual(ThemeNight.activeTop, .scene)
    }

    // MARK: Background

    func testOnlyAShippedNameNamesABackground() {
        XCTAssertEqual(ThemeBackdropKind(nil), .none)
        XCTAssertEqual(ThemeBackdropKind("gradient"), .gradient)
        XCTAssertEqual(ThemeBackdropKind("scene:test"), .scene("test"))
        for name in ["scene:beach", "scene:", "https://example.com/a.png", "/tmp/a.png", "SCENE:TEST"] {
            XCTAssertEqual(ThemeBackdropKind(name), .none, name)
        }
        // Every scene the generator lists has its file in the bundle.
        XCTAssertEqual(ThemeDefaults.backgrounds, ["none", "gradient"] + ThemeSceneData.all.keys.sorted().map { "scene:" + $0 })
    }

    func testWhenASceneMovesHoldsOrStandsStill() {
        func drawn(supported: Bool = true, reduce: Bool = false, low: Bool = false, front: Bool = true, scroll: Bool = false) -> ThemeSceneDrawing {
            .resolve(supported: supported, reduceMotion: reduce, lowPower: low, inFront: front, scrolling: scroll)
        }
        XCTAssertEqual(drawn(), .live)
        XCTAssertEqual(drawn(front: false), .paused)
        XCTAssertEqual(drawn(scroll: true), .paused)
        for still in [drawn(supported: false), drawn(reduce: true), drawn(low: true), drawn(reduce: true, scroll: true)] {
            XCTAssertEqual(still, .still)
        }
    }

    func testTheRenderersAndWhatTheyReadAreTheSharedList() {
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: ThemeSceneRenderer.all.map { ($0.name, $0.needs.sorted()) }),
                       ThemeDefaults.sceneRenderers)
        for scene in ThemeSceneData.all.values {
            XCTAssertEqual((Array(scene.place.colors.keys) + Array(scene.place.numbers.keys)).sorted(),
                           ThemeDefaults.sceneRenderers[scene.renderer], scene.id)
        }
    }

    /// The renderer draws the place it is given: the shipped file and a second place through the same renderer.
    @MainActor func testOneRendererDrawsSeveralPlaces() throws {
        let test = try XCTUnwrap(ThemeSceneData.all["test"])
        XCTAssertEqual(test.light.side, .left)
        XCTAssertEqual(test.light.color, ThemeColorPair(light: "#FFD9A0", dark: "#F2B872"))
        let other = ThemeSceneData(id: "other", renderer: test.renderer, light: test.light, place: .init(
            colors: ["sky": ThemeColorPair(light: "#205020", dark: "#205020"), "ground": ThemeColorPair(light: "#102010", dark: "#102010")],
            numbers: test.place.numbers))
        func picture(_ scene: ThemeSceneData) throws -> Data {
            let renderer = try XCTUnwrap(ThemeSceneRenderer.named(scene.renderer))
            XCTAssertNotNil(ImageRenderer(content: scene.stillView().frame(width: 60, height: 120)).cgImage)
            let image = try XCTUnwrap(ImageRenderer(content: renderer.live(scene, true).frame(width: 60, height: 120)).cgImage)
            return try XCTUnwrap(image.dataProvider?.data as Data?)
        }
        XCTAssertNotEqual(try picture(test), try picture(other))
        XCTAssertEqual(ThemeGlowScene.glow(at: 3, breath: 12), 1, accuracy: 0.001)
        XCTAssertEqual(ThemeGlowScene.glow(at: 9, breath: 12), 0, accuracy: 0.001)
    }

    func testTheFourNamedCorners() {
        let r = ThemeRadii(card: 14, inner: 10, control: 10, button: 12, panel: 14)
        XCTAssertEqual(ThemeCorner.allCases.map { r[$0] }, [6, 10, 14, 20])
    }

    // MARK: Vibration

    func testTheLevelsLetTheRightOnesThrough() {
        XCTAssertEqual(StrandHapticLevel(stored: nil), .full)
        XCTAssertEqual(StrandHapticLevel(stored: "loud"), .full)
        XCTAssertEqual(StrandHapticLevel(stored: "subtle"), .subtle)
        for haptic in StrandHaptic.allCases {
            XCTAssertTrue(StrandHapticLevel.full.plays(haptic))
            XCTAssertFalse(StrandHapticLevel.off.plays(haptic))
            XCTAssertEqual(StrandHapticLevel.subtle.plays(haptic), haptic != .tick)
        }
    }

    /// The wearer's way to see the scores outlives a change of theme; without one, or with a word this build does not
    /// know, the theme's proposal holds.
    func testTheWearersHeaderWinsOverTheThemes() {
        XCTAssertEqual(ThemeHeaderScores.resolve(nil, proposed: .bars), .bars)
        XCTAssertEqual(ThemeHeaderScores.resolve("", proposed: .bars), .bars)
        XCTAssertEqual(ThemeHeaderScores.resolve("hologram", proposed: .bars), .bars)
        for kind in ThemeHeaderScores.allCases { XCTAssertEqual(ThemeHeaderScores.resolve(kind.rawValue, proposed: .bars), kind) }
        XCTAssertEqual(ThemeHeaderScores.allCases.map(\.rawValue), ["rings", "large", "bars", "sentence", "figures"])
        for theme in ThemeCatalog.all { XCTAssertEqual((theme.header ?? .standard).scores, Self.places.contains(theme.id) ? .figures : .rings, theme.id) }
    }
}
