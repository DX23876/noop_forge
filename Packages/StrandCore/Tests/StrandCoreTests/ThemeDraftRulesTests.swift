import XCTest
@testable import StrandCore

/// The theme editor's write-back (`ThemeDraftRules`): an untouched draft leaves the file as it was, each rule group
/// writes only its own keys, the corners scale over the whole ladder (also from square cards), and the colour sums
/// match the theme check's contrast maths.
final class ThemeDraftRulesTests: XCTestCase {
    private static var lumenURL: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }   // test file, StrandCoreTests, Tests, StrandCore
        return url.appendingPathComponent("StrandDesign/Themes/lumen.json")
    }

    private func lumen() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.lumenURL)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func colour(_ value: Any?) -> String {
        if let s = value as? String { return s }
        return ((value as? [String: Any])?["dark"] as? String) ?? "#000000"
    }

    /// The values the editor would read from `file` for its dark appearance.
    private func values(_ file: [String: Any]) -> ThemeDraftValues {
        let c = file["colors"] as? [String: Any] ?? [:]
        let fonts = file["fonts"] as? [String: Any] ?? [:]
        func family(_ role: String) -> String { ((fonts[role] as? [String: Any])?["family"] as? String) ?? "system" }
        return ThemeDraftValues(
            name: file["name"] as? String ?? "", dark: (file["scheme"] as? String) != "light",
            accent: c["accent"] is NSNull ? nil : colour(c["accent"]), canvas: colour(c["canvas"]),
            surface: colour(c["surface"]), primaryText: colour(c["primaryText"]),
            secondaryText: colour(c["secondaryText"]), tertiaryText: colour(c["tertiaryText"]),
            charge: colour(c["charge"]), effort: colour(c["effort"]), rest: colour(c["rest"]),
            titleFamily: family("title"), figureFamily: family("figure"), textFamily: family("body"),
            cornerRadius: ((file["radii"] as? [String: Any])?["card"] as? NSNumber)?.doubleValue ?? 0,
            pageMargin: ((file["spacing"] as? [String: Any])?["gutter"] as? NSNumber)?.doubleValue ?? 0,
            uppercaseLabels: ((file["sectionLabel"] as? [String: Any])?["uppercase"] as? Bool) ?? false,
            glowOn: file["pageGlow"] != nil, glowColor: colour((file["pageGlow"] as? [String: Any])?["color"]),
            sourceScheme: file["scheme"] as? String ?? "system")
    }

    private func apply(_ draft: ThemeDraftValues, _ original: ThemeDraftValues, to file: [String: Any]) throws -> [String: Any] {
        let data = try JSONSerialization.data(withJSONObject: file)
        let out = try XCTUnwrap(ThemeDraftRules.apply(draft, from: original, to: data))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: out) as? [String: Any])
    }

    private func canonical(_ file: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: file)
        return try ThemeJSON.parse(data, maxDepth: 16).canonicalText
    }

    private func canonical(_ data: Data) throws -> String { try ThemeJSON.parse(data, maxDepth: 16).canonicalText }

    /// Every top-level group of `a` and `b` that differs.
    private func changedGroups(_ a: [String: Any], _ b: [String: Any]) throws -> Set<String> {
        var out = Set<String>()
        for key in Set(a.keys).union(b.keys) {
            let l = try a[key].map { try canonical(["v": $0]) }, r = try b[key].map { try canonical(["v": $0]) }
            if l != r { out.insert(key) }
        }
        return out
    }

    func testAnUntouchedDraftKeepsEveryKeyIncludingUnknownOnes() throws {
        var file = try lumen()
        file["futureGroup"] = ["anything": [1, 2, 3]]
        let v = values(file)
        let data = try JSONSerialization.data(withJSONObject: file)
        let out = try XCTUnwrap(ThemeDraftRules.apply(v, from: v, to: data))
        XCTAssertEqual(try canonical(out), try canonical(data))
    }

    func testANameIsTrimmedAndNothingElseMoves() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.name = "  Harbour \n"
        let out = try apply(d, v, to: file)
        XCTAssertEqual(out["name"] as? String, "Harbour")
        XCTAssertEqual(try changedGroups(file, out), ["name"])
    }

    func testACardColourDerivesItsEndsAndInset() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.surface = "#336699"
        let out = try apply(d, v, to: file)
        let colors = try XCTUnwrap(out["colors"] as? [String: Any])
        XCTAssertEqual(colors["surface"] as? String, "#336699")
        XCTAssertEqual(colors["surfaceTop"] as? String, ThemeColours.mix("#336699", toward: "#FFFFFF", amount: 0.02))
        XCTAssertEqual(colors["surfaceBottom"] as? String, ThemeColours.mix("#336699", toward: "#000000", amount: 0.02))
        XCTAssertEqual(colors["inset"] as? String, ThemeColours.mix("#336699", toward: v.primaryText, amount: 0.06))
        XCTAssertEqual(try changedGroups(file, out), ["colors"])
        let before = try XCTUnwrap(file["colors"] as? [String: Any])
        for key in ["canvas", "primaryText", "charge", "accent"] {
            XCTAssertEqual(try canonical(["v": colors[key] as Any]), try canonical(["v": before[key] as Any]), key)
        }
    }

    func testAnAccentWritesItsReadableInkAndTheFixedOne() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.accent = "#FFD60A"
        let out = try apply(d, v, to: file)
        let colors = try XCTUnwrap(out["colors"] as? [String: Any])
        XCTAssertEqual(colors["accent"] as? String, "#FFD60A")
        XCTAssertEqual(colors["onAccent"] as? String, "#0A0A0A")
        XCTAssertEqual((out["chrome"] as? [String: Any])?["onAccentFixed"] as? String, "#0A0A0A")
        d.accent = nil
        let none = try apply(d, v, to: file)
        XCTAssertTrue((none["colors"] as? [String: Any])?["accent"] is NSNull)
        XCTAssertTrue((none["colors"] as? [String: Any])?["onAccent"] is NSNull)
    }

    func testANewCanvasRecoloursTheSkyDrawnInIt() throws {
        var file = try lumen()
        let v = values(file)
        file["scene"] = ["settle": v.canvas.lowercased(), "atmosphereGlow": "#123456"]
        var d = v
        d.canvas = "#101820"
        let out = try apply(d, v, to: file)
        let scene = try XCTUnwrap(out["scene"] as? [String: Any])
        XCTAssertEqual(scene["settle"] as? String, "#101820")
        XCTAssertEqual(scene["atmosphereGlow"] as? String, "#123456")
    }

    func testADataColourWritesItsInkLineAndRing() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.effort = "#FF8800"
        let out = try apply(d, v, to: file)
        let colors = try XCTUnwrap(out["colors"] as? [String: Any])
        let palette = try XCTUnwrap(out["palette"] as? [String: Any])
        XCTAssertEqual(colors["effort"] as? String, "#FF8800")
        XCTAssertEqual(colors["effortInk"] as? String, ThemeColours.mix("#FF8800", toward: "#FFFFFF", amount: 0.3))
        XCTAssertEqual(palette["effortLine"] as? String, "#FF8800")
        XCTAssertEqual(palette["ringEffort"] as? String, "#FF8800")
        XCTAssertEqual(try changedGroups(file, out), ["colors", "palette"])
    }

    func testASystemThemeTakesOneAppearanceOnceAColourIsSet() throws {
        var file = try lumen()
        file["scheme"] = "system"
        let v = values(file)
        var d = v
        d.charge = "#00FF88"
        let out = try apply(d, v, to: file)
        XCTAssertEqual(out["scheme"] as? String, "dark")
        let colors = try XCTUnwrap(out["colors"] as? [String: Any])
        // Every colour is written for the one appearance.
        XCTAssertEqual(colors["canvas"] as? String, v.canvas)
        XCTAssertEqual(colors["primaryText"] as? String, v.primaryText)
    }

    func testSwitchingTheAppearanceDropsTheGroupsTunedForTheOldOne() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.dark = false
        let out = try apply(d, v, to: file)
        XCTAssertEqual(out["scheme"] as? String, "light")
        for key in ["tabBar", "chrome", "washes", "scene"] { XCTAssertNil(out[key], key) }
        XCTAssertNil((out["palette"] as? [String: Any])?["areas"])
        XCTAssertNotNil((out["palette"] as? [String: Any])?["status"])
        let card = try XCTUnwrap(out["card"] as? [String: Any])
        XCTAssertEqual(card["shadow"] as? Bool, true)
        XCTAssertTrue(card["glass"] is NSNull)
        XCTAssertTrue((out["ring"] as? [String: Any])?["trackOpacity"] is NSNull)
        XCTAssertNotNil((out["ring"] as? [String: Any])?["cap"])
        // The data inks move toward black for a light theme.
        let colors = try XCTUnwrap(out["colors"] as? [String: Any])
        XCTAssertEqual(colors["restInk"] as? String, ThemeColours.mix(v.rest, toward: "#000000", amount: 0.3))
    }

    /// A theme that stands on a photograph, its copy made light: no colour tuned for the dark stays, and no dark picture.
    func testALightCopyOfAPlaceLeavesItsPictureAndDarkColours() throws {
        let url = Self.lumenURL.deletingLastPathComponent().appendingPathComponent("alpine.json")
        let file = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let old = values(file)
        var new = old
        new.dark = false
        let out = try apply(new, old, to: file)
        for key in ["background", "pulse", "burn", "age", "intake"] { XCTAssertNil(out[key], key) }
        let trail = try XCTUnwrap(out["trail"] as? [String: Any])
        XCTAssertNil(trail["asleep"])
        XCTAssertEqual(trail["style"] as? String, "line")
    }

    func testFontsSetTheirRolesAndKeepTheirWeights() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.textFamily = "Inter"
        let out = try apply(d, v, to: file)
        let fonts = try XCTUnwrap(out["fonts"] as? [String: Any])
        let before = try XCTUnwrap(file["fonts"] as? [String: Any])
        for role in ["headline", "body", "label", "caption"] {
            let entry = try XCTUnwrap(fonts[role] as? [String: Any])
            XCTAssertEqual(entry["family"] as? String, "Inter")
            XCTAssertEqual(entry["weight"] as? String, (before[role] as? [String: Any])?["weight"] as? String)
        }
        XCTAssertEqual(try canonical(["v": fonts["title"] as Any]), try canonical(["v": before["title"] as Any]))
        XCTAssertEqual(try changedGroups(file, out), ["fonts"])
    }

    func testCornersScaleOverTheWholeLadder() throws {
        var file = try lumen()
        file["radii"] = ["card": 20, "inner": 10, "control": 10, "button": 16, "panel": 20, "custom": 3]
        let v = values(file)
        var d = v
        d.cornerRadius = 10
        let radii = try XCTUnwrap(try apply(d, v, to: file)["radii"] as? [String: Any])
        func n(_ k: String) -> Double? { (radii[k] as? NSNumber)?.doubleValue }
        XCTAssertEqual(n("card"), 10)
        XCTAssertEqual(n("inner"), 5)
        XCTAssertEqual(n("button"), 8)
        // The steps the file left to their defaults are written too, in the same proportion.
        XCTAssertEqual(n("xxl"), 14)
        XCTAssertEqual(n("xs"), 2)
        XCTAssertEqual(n("s"), 3)
        // A key this app does not know stays.
        XCTAssertEqual(n("custom"), 3)
    }

    func testCornersComeBackFromSquareCards() throws {
        var file = try lumen()
        file["radii"] = ["card": 0, "inner": 0, "control": 0, "button": 0, "panel": 0, "xs": 0, "s": 0, "m": 0, "l": 0,
                         "tile": 0, "sheet": 0, "xl": 0, "feature": 0, "xxl": 0]
        let v = values(file)
        var d = v
        d.cornerRadius = 28
        let radii = try XCTUnwrap(try apply(d, v, to: file)["radii"] as? [String: Any])
        // The fallback theme's proportions (card 14): every corner doubles from it.
        for (key, standard) in ThemeDocumentRules.standardRadii {
            let expected = min((standard * 2).rounded(), 32)
            XCTAssertEqual((radii[key] as? NSNumber)?.doubleValue, expected, key)
        }
    }

    func testUnreadableCornersAreLeftAlone() throws {
        var file = try lumen()
        file["radii"] = ["card": 20, "inner": "soft"]
        let v = values(file)
        var d = v
        d.cornerRadius = 10
        let out = try apply(d, v, to: file)
        XCTAssertEqual(try canonical(["v": out["radii"] as Any]), try canonical(["v": file["radii"] as Any]))
    }

    func testTheMarginMovesTheOtherMarginsByTheSameStep() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.pageMargin = v.pageMargin + 4
        let spacing = try XCTUnwrap(try apply(d, v, to: file)["spacing"] as? [String: Any])
        let before = try XCTUnwrap(file["spacing"] as? [String: Any])
        func n(_ o: [String: Any], _ k: String) -> Double? { (o[k] as? NSNumber)?.doubleValue }
        XCTAssertEqual(n(spacing, "gutter"), v.pageMargin + 4)
        XCTAssertEqual(n(spacing, "gutterToday"), n(before, "gutterToday").map { min($0 + 4, 40) })
        XCTAssertEqual(n(spacing, "gutterDetail"), n(before, "gutterDetail").map { min($0 + 4, 40) })
        XCTAssertEqual(n(spacing, "cardGap"), n(before, "cardGap"))
    }

    func testLabelsAndGlow() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.uppercaseLabels = !v.uppercaseLabels
        let labelled = try apply(d, v, to: file)
        XCTAssertEqual((labelled["sectionLabel"] as? [String: Any])?["uppercase"] as? Bool, !v.uppercaseLabels)
        XCTAssertEqual(try changedGroups(file, labelled), ["sectionLabel"])

        d = v
        d.glowColor = "#AA3366"
        let glow = try XCTUnwrap(try apply(d, v, to: file)["pageGlow"] as? [String: Any])
        XCTAssertEqual(glow["color"] as? String, "#AA3366")
        XCTAssertNil(glow["tabs"])
        XCTAssertNotNil(glow["height"])

        d = v
        d.glowOn = false
        XCTAssertNil(try apply(d, v, to: file)["pageGlow"])

        var plain = file
        plain["pageGlow"] = nil
        var off = values(plain)
        off.glowColor = "#0F6E96"
        d = off
        d.glowOn = true
        let fresh = try XCTUnwrap(try apply(d, off, to: plain)["pageGlow"] as? [String: Any])
        XCTAssertEqual(fresh["color"] as? String, "#0F6E96")
        XCTAssertEqual((fresh["height"] as? NSNumber)?.doubleValue, 0.5)
        XCTAssertEqual((fresh["opacity"] as? NSNumber)?.doubleValue, 0.35)
    }

    /// The figure size belongs to the face it was set for: another number font starts at 1, and nothing else moves.
    func testANewNumberFontDropsTheOldOnesSize() throws {
        var file = try lumen()
        var typography = (file["typography"] as? [String: Any]) ?? [:]
        typography["figureScale"] = 1.18
        file["typography"] = typography
        let v = values(file)
        var d = v
        d.titleFamily = "system"
        let titled = try apply(d, v, to: file)
        XCTAssertEqual(((titled["typography"] as? [String: Any])?["figureScale"] as? NSNumber)?.doubleValue, 1.18)

        d.figureFamily = "system"
        let out = try XCTUnwrap(try apply(d, v, to: file)["typography"] as? [String: Any])
        XCTAssertEqual((out["figureScale"] as? NSNumber)?.doubleValue, 1)
        XCTAssertEqual(out.count, typography.count)
    }

    func testAnEditedThemeStillPassesTheCheck() throws {
        let file = try lumen()
        let v = values(file)
        var d = v
        d.dark = false
        d.surface = "#F4F4F4"
        d.canvas = "#FFFFFF"
        d.primaryText = "#111111"
        d.cornerRadius = 0
        let data = try JSONSerialization.data(withJSONObject: file)
        let out = try XCTUnwrap(ThemeDraftRules.apply(d, from: v, to: data))
        XCTAssertNotNil(ThemeDocument.validate(out, knownFontFamilies: [], reservedIds: []).json)
    }

    func testNotAThemeObjectIsNil() {
        let v = ThemeDraftValues(name: "", dark: true, accent: nil, canvas: "#000000", surface: "#000000",
                                 primaryText: "#FFFFFF", secondaryText: "#FFFFFF", tertiaryText: "#FFFFFF",
                                 charge: "#FFFFFF", effort: "#FFFFFF", rest: "#FFFFFF", titleFamily: "system",
                                 figureFamily: "system", textFamily: "system", cornerRadius: 0, pageMargin: 0,
                                 uppercaseLabels: false, glowOn: false, glowColor: "#FFFFFF", sourceScheme: "dark")
        XCTAssertNil(ThemeDraftRules.apply(v, from: v, to: Data("[1]".utf8)))
        XCTAssertNil(ThemeDraftRules.apply(v, from: v, to: Data("{".utf8)))
        XCTAssertNil(ThemeDraftRules.apply(v, from: v, to: Data(count: ThemeDocument.maxBytes + 1)))
    }

    func testACardPresetWritesTheWholeCardAndNothingElse() throws {
        let file = try lumen()
        XCTAssertNil(ThemeCardPreset.matching(file: try JSONSerialization.data(withJSONObject: file)),
                     "Lumen's own card is none of the presets, so the editor leaves it alone")
        let v = values(file)
        XCTAssertNil(v.cardStyle)
        for preset in ThemeCardPreset.allCases {
            var d = v
            d.cardStyle = preset.rawValue
            let out = try apply(d, v, to: file)
            XCTAssertEqual(try changedGroups(file, out), ["card"], preset.rawValue)
            let card = try XCTUnwrap(out["card"] as? [String: Any])
            let p = preset.values
            XCTAssertEqual((card["borderWidth"] as? NSNumber)?.doubleValue, p.borderWidth)
            XCTAssertEqual((card["borderOpacity"] as? NSNumber)?.doubleValue, p.borderOpacity)
            XCTAssertEqual(card["shadow"] as? Bool, p.shadow)
            XCTAssertEqual(card["topHighlight"] as? Bool, p.topHighlight)
            XCTAssertEqual(card["glass"] is NSNull, p.glass == nil)
            XCTAssertEqual(ThemeCardPreset.matching(file: try JSONSerialization.data(withJSONObject: out)), preset)
        }
    }

    func testAPresetSurvivesASwitchOfAppearance() throws {
        let file = try lumen()
        var v = values(file)
        v.cardStyle = ThemeCardPreset.glass.rawValue
        var d = v
        d.dark.toggle()
        let out = try apply(d, v, to: file)
        XCTAssertEqual(ThemeCardPreset.matching(file: try JSONSerialization.data(withJSONObject: out)), .glass)
        // Without a preset the switch takes the standard card, as before.
        v.cardStyle = nil
        d.cardStyle = nil
        let plain = try apply(d, v, to: file)
        XCTAssertEqual((plain["card"] as? [String: Any])?["shadow"] as? Bool, true)
    }

    func testTheColourResetTakesBackColoursOnly() throws {
        let v = values(try lumen())
        var d = v
        XCTAssertFalse(d.coloursDiffer(from: v))
        d.canvas = "#101010"
        d.rest = "#00C7BE"
        d.glowColor = "#123456"
        d.cornerRadius = v.cornerRadius + 4
        d.name = "Other"
        XCTAssertTrue(d.coloursDiffer(from: v))
        let reset = d.withColours(of: v)
        XCTAssertFalse(reset.coloursDiffer(from: v))
        XCTAssertEqual(reset.canvas, v.canvas)
        XCTAssertEqual(reset.rest, v.rest)
        XCTAssertEqual(reset.cornerRadius, v.cornerRadius + 4)
        XCTAssertEqual(reset.name, "Other")
    }

    /// Lumen draws its upper Charge bands as shades of its Recovery colour: a new colour moves them (the ring follows),
    /// keeps their lightness steps and leaves the warning bands; the reset gives back the file's own bands.
    func testShadedChargeBandsFollowTheRecoveryColour() throws {
        let file = try lumen()
        let before = try XCTUnwrap(file["palette"] as? [String: Any])
        let v = values(file)
        var d = v
        d.charge = "#E0465A"
        let out = try apply(d, v, to: file)
        let palette = try XCTUnwrap(out["palette"] as? [String: Any])
        XCTAssertEqual(palette["chargeDepleted"] as? String, before["chargeDepleted"] as? String)
        XCTAssertEqual(palette["chargeLow"] as? String, before["chargeLow"] as? String)
        let base = ThemeColours.hsl(d.charge), old = ThemeColours.hsl(v.charge)
        for key in ["chargeModerate", "chargePrimed", "chargePeak"] {
            let band = try XCTUnwrap(palette[key] as? String, key)
            XCTAssertNotEqual(band, before[key] as? String, key)
            let was = ThemeColours.hsl(try XCTUnwrap(before[key] as? String))
            let now = ThemeColours.hsl(band)
            XCTAssertLessThanOrEqual(abs(ThemeColours.hueStep(from: base.h, to: now.h)), ThemeColours.shadeHueTolerance, key)
            XCTAssertEqual(now.l - base.l, was.l - old.l, accuracy: 0.01, key)
        }
        // The other groups and colours are the ones a Recovery change writes anyway.
        XCTAssertEqual(try changedGroups(file, out), ["colors", "palette"])

        // The reset takes the colour back, so nothing is written and the file keeps its bands.
        let reset = d.withColours(of: v)
        let restored = try apply(reset, v, to: file)
        XCTAssertEqual(try canonical(restored), try canonical(file))

        // Choosing the old colour again in a later session brings the bands back to within a rounding step.
        let again = try apply(v, values(out), to: out)
        let back = try XCTUnwrap(again["palette"] as? [String: Any])
        for key in ["chargeModerate", "chargePrimed", "chargePeak"] {
            let a = Contrast.rgba(try XCTUnwrap(back[key] as? String)), b = Contrast.rgba(try XCTUnwrap(before[key] as? String))
            for (x, y) in [(a.0, b.0), (a.1, b.1), (a.2, b.2)] { XCTAssertEqual(x, y, accuracy: 3.0 / 255, key) }
        }
    }

    /// Under a traffic-light ramp (a hue per band), or without bands, the ring still takes the Recovery colour the
    /// wearer picks: the upper bands become its shades. The two warning bands stay as the file has them.
    func testAPickedRecoveryColourReachesTheRingWithoutShadedBands() throws {
        var file = try lumen()
        var palette = try XCTUnwrap(file["palette"] as? [String: Any])
        let ramp = ["chargeDepleted": "#C0392B", "chargeLow": "#D9682A", "chargeModerate": "#C99A00",
                    "chargePrimed": "#6FB23A", "chargePeak": "#0F9D62"]
        for (key, value) in ramp { palette[key] = value }
        file["palette"] = palette
        var colors = try XCTUnwrap(file["colors"] as? [String: Any])
        colors["charge"] = "#6FB23A"
        file["colors"] = colors
        let v = values(file)
        var d = v
        d.charge = "#4FB3EA"
        let out = try XCTUnwrap(try apply(d, v, to: file)["palette"] as? [String: Any])
        XCTAssertEqual(out["chargeDepleted"] as? String, ramp["chargeDepleted"])
        XCTAssertEqual(out["chargeLow"] as? String, ramp["chargeLow"])
        XCTAssertEqual(out["chargePrimed"] as? String, "#4FB3EA")
        XCTAssertNotEqual(out["chargeModerate"] as? String, ramp["chargeModerate"])
        XCTAssertNotEqual(out["chargePeak"] as? String, ramp["chargePeak"])
        XCTAssertEqual(out["chargeLine"] as? String, "#4FB3EA")

        // No bands in the file: the upper three are written, the warning ones stay the chart style's.
        var bare = try lumen()
        var plain = try XCTUnwrap(bare["palette"] as? [String: Any])
        for key in ramp.keys { plain[key] = nil }
        bare["palette"] = plain
        let w = values(bare)
        var e = w
        e.charge = "#E0465A"
        let none = try XCTUnwrap(try apply(e, w, to: bare)["palette"] as? [String: Any])
        XCTAssertEqual(none["chargePrimed"] as? String, "#E0465A")
        XCTAssertNil(none["chargeDepleted"])
        XCTAssertNil(none["chargeLow"])
    }

    /// The ring kind and its thickness land in `ring`; the rest of it stays, and a draft that changes neither writes
    /// nothing there. The Effort and Rest rings take a picked colour also in a theme that left them to the chart style.
    func testRingKindThicknessAndColours() throws {
        var file = try lumen()
        file["palette"] = nil
        let v = values(file)
        var d = v
        d.ringStyle = "gauge"
        d.ringThickness = 1.4
        d.effort = "#11AA88"
        let out = try apply(d, v, to: file)
        let ring = try XCTUnwrap(out["ring"] as? [String: Any])
        XCTAssertEqual(ring["style"] as? String, "gauge")
        XCTAssertEqual(ring["thickness"] as? Double, 1.4)
        XCTAssertEqual(ring["cap"] as? String, "round")
        XCTAssertEqual((out["palette"] as? [String: Any])?["ringEffort"] as? String, "#11AA88")
        XCTAssertNil((out["palette"] as? [String: Any])?["ringRest"])

        let same = try apply(v, v, to: file)
        XCTAssertNil((same["ring"] as? [String: Any])?["style"])

        // Back to none: the key goes.
        var back = d
        back.ringStyle = nil
        let none = try apply(back, d, to: out)
        XCTAssertNil((none["ring"] as? [String: Any])?["style"])
    }

    /// Charts and the stages' mark write their own keys only, the grid comes back at its ordinary width, and the mark
    /// stays when the appearance changes. The result passes the theme check.
    func testChartsAndStageMark() throws {
        let file = try lumen()
        var v = values(file)
        (v.chartLine, v.chartLineWidth, v.chartDot, v.chartGrid, v.stageMark) = ("data", 2.5, true, true, "plain")
        XCTAssertEqual(try canonical(apply(v, v, to: file)), try canonical(file))

        var d = v
        (d.chartLine, d.chartLineWidth, d.chartDot, d.chartGrid, d.stageMark) = ("neutral", 9, false, false, "pattern")
        let out = try apply(d, v, to: file)
        XCTAssertEqual(try changedGroups(file, out), ["charts", "sleepStages"])
        let charts = try XCTUnwrap(out["charts"] as? [String: Any])
        XCTAssertEqual(charts["line"] as? String, "neutral")
        XCTAssertEqual(charts["lineWidth"] as? Double, 5, "held in the limit")
        XCTAssertEqual(charts["endPoint"] as? Bool, false)
        XCTAssertEqual(charts["gridWidth"] as? Double, 0)
        XCTAssertEqual((out["sleepStages"] as? [String: Any])?["mark"] as? String, "pattern")
        let written = try JSONSerialization.data(withJSONObject: out)
        XCTAssertNotNil(ThemeDocument.validate(written, knownFontFamilies: [], reservedIds: []).json)

        var grid = d
        grid.chartGrid = true
        XCTAssertNil((try apply(grid, d, to: out)["charts"] as? [String: Any])?["gridWidth"])
        var turned = d
        turned.dark.toggle()
        XCTAssertEqual((try apply(turned, d, to: out)["sleepStages"] as? [String: Any])?["mark"] as? String, "pattern")
    }

    func testHueSums() {
        let red = ThemeColours.hsl("#FF0000")
        XCTAssertEqual(red.h, 0, accuracy: 0.001)
        XCTAssertEqual(red.s, 1, accuracy: 0.001)
        XCTAssertEqual(red.l, 0.5, accuracy: 0.001)
        for hex in ["#4FB3EA", "#7DD3F7", "#E07A88", "#0F9D62", "#808080"] {
            let c = ThemeColours.hsl(hex)
            XCTAssertEqual(ThemeColours.hex(h: c.h, s: c.s, l: c.l), hex)
        }
        XCTAssertEqual(ThemeColours.hueStep(from: 350, to: 10), 20, accuracy: 0.001)
        XCTAssertEqual(ThemeColours.hueStep(from: 10, to: 350), -20, accuracy: 0.001)
        XCTAssertFalse(ThemeColours.isColour("blue"))
        XCTAssertTrue(ThemeColours.isColour("#4FB3EA80"))
    }

    func testColourSums() {
        XCTAssertEqual(ThemeColours.contrast("#FFFFFF", on: "#000000"), 21, accuracy: 0.01)
        XCTAssertEqual(ThemeColours.readableInk(on: "#FFD60A"), "#0A0A0A")
        XCTAssertEqual(ThemeColours.readableInk(on: "#0A2A6E"), "#FFFFFF")
        XCTAssertEqual(ThemeColours.mix("#000000", toward: "#FFFFFF", amount: 0.5020), "#808080")
        XCTAssertEqual(ThemeColours.mix("#336699", toward: "#336699", amount: 0.4), "#336699")
        // A translucent colour is laid over the fill first.
        XCTAssertEqual(ThemeColours.contrast("#FFFFFF00", on: "#000000"), 1, accuracy: 0.001)
        XCTAssertEqual(ThemeColours.readableMinimum, 4.5)
    }
}
