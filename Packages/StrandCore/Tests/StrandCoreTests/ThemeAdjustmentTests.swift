import XCTest
@testable import StrandCore

/// A bundled theme changed in place, its two appearances changed apart, and rings with colours of their own.
final class ThemeAdjustmentTests: XCTestCase {
    private static let fonts: Set<String> = ["system", "system-rounded", "system-serif", "Onest", "Unbounded", "Manrope"]

    private func theme(_ id: String) throws -> Data {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return try Data(contentsOf: url.appendingPathComponent("StrandDesign/Themes/\(id).json"))
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func edited(_ data: Data, _ change: (inout [String: Any]) -> Void) throws -> Data {
        var o = try object(data)
        change(&o)
        return try JSONSerialization.data(withJSONObject: o)
    }

    private func canonical(_ data: Data) throws -> String { try ThemeJSON.parse(data, maxDepth: 16).canonicalText }

    private func pair(_ file: Data, _ group: String, _ key: String) throws -> [String] {
        let value = (try object(file)[group] as? [String: Any])?[key]
        if let s = value as? String { return [s, s] }
        let p = value as? [String: String]
        return [p?["light"] ?? "-", p?["dark"] ?? "-"]
    }

    private func draft(_ data: Data, dark: Bool) throws -> ThemeDraftValues {
        func c(_ key: String) throws -> String { try pair(data, "colors", key)[dark ? 1 : 0] }
        return ThemeDraftValues(
            name: "Forge", dark: dark, accent: try c("accent"), canvas: try c("canvas"), surface: try c("surface"),
            primaryText: try c("primaryText"), secondaryText: try c("secondaryText"), tertiaryText: try c("tertiaryText"),
            charge: try c("charge"), effort: try c("effort"), rest: try c("rest"), titleFamily: "a", figureFamily: "b",
            textFamily: "c", cornerRadius: 20, pageMargin: 16, uppercaseLabels: false, glowOn: false, glowColor: "#000000",
            sourceScheme: "system")
    }

    // MARK: Changed in place

    func testOnlyTheWearersChangesAreKeptAndTheThemeStaysItself() throws {
        let base = try theme("forge-heat")
        let new = try edited(base) { o in
            var c = o["colors"] as! [String: Any]
            c["canvas"] = "#101418"
            o["colors"] = c
            o["name"] = "Something else"
        }
        let file = try XCTUnwrap(ThemeAdjustment.file(base: base, edited: new, knownFontFamilies: Self.fonts))
        let o = try object(file)
        XCTAssertEqual(o["id"] as? String, "forge-heat")
        XCTAssertEqual(o["name"] as? String, "Forge", "the name says which theme it is; the app adds that it was adjusted")
        XCTAssertTrue(ThemeAdjustment.isAdjusted(file))
        XCTAssertEqual((o["adjusted"] as? [String: Any])?.keys.sorted(), ["colors"])
        XCTAssertFalse(ThemeAdjustment.isAdjusted(base))
        XCTAssertNil(try object(XCTUnwrap(ThemeAdjustment.plain(file)))["adjusted"])
    }

    func testAThemeChangedBackIsTheStandardOneAgain() throws {
        for id in ["colorful", "lumen", "forge-heat", "anvil"] {
            let base = try theme(id)
            XCTAssertNil(ThemeAdjustment.file(base: base, edited: base, knownFontFamilies: Self.fonts), id)
        }
    }

    func testAnUpdateReachesTheAdjustedThemeWithoutTakingTheWearersColours() throws {
        let base = try theme("forge-heat")
        let mine = try edited(base) { o in
            var c = o["colors"] as! [String: Any]
            c["canvas"] = "#101418"
            o["colors"] = c
            o["pageGlow"] = nil
        }
        let file = try XCTUnwrap(ThemeAdjustment.file(base: base, edited: mine, knownFontFamilies: Self.fonts))
        let updated = try edited(base) { o in
            var c = o["colors"] as! [String: Any]
            c["canvas"] = "#000000"
            c["surface"] = "#222222"
            o["colors"] = c
        }
        let now = try XCTUnwrap(ThemeAdjustment.rebased(file: file, onto: updated, knownFontFamilies: Self.fonts))
        XCTAssertEqual(try pair(now, "colors", "canvas"), ["#101418", "#101418"])
        XCTAssertEqual(try pair(now, "colors", "surface"), ["#222222", "#222222"])
        XCTAssertTrue(ThemeAdjustment.isAdjusted(now))
        XCTAssertEqual(try canonical(XCTUnwrap(ThemeAdjustment.rebased(file: file, onto: base, knownFontFamilies: Self.fonts))),
                       try canonical(file), "without an update the file is the same")
        XCTAssertNil(ThemeAdjustment.rebased(file: base, onto: base, knownFontFamilies: Self.fonts))
    }

    /// A value taken out of a group (a tab's own glow, the area colours) is out of the file again after an update, not
    /// left in it as null, which a reader may take for a value.
    func testAValueTakenOutOfAGroupStaysOutAfterAnUpdate() throws {
        var checked = 0
        for id in ["colorful", "lumen", "forge-heat", "anvil"] {
            let base = try theme(id)
            for (group, value) in try object(base) {
                guard let members = value as? [String: Any], Set(members.keys) != ["light", "dark"] else { continue }
                for key in members.keys {
                    let mine = try edited(base) { o in
                        var g = o[group] as! [String: Any]
                        g[key] = nil
                        o[group] = g
                    }
                    // A value the check demands cannot be taken out.
                    guard let file = ThemeAdjustment.file(base: base, edited: mine, knownFontFamilies: Self.fonts) else { continue }
                    let now = try XCTUnwrap(ThemeAdjustment.rebased(file: file, onto: base, knownFontFamilies: Self.fonts))
                    XCTAssertEqual(try canonical(now), try canonical(file), "\(id) \(group).\(key)")
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 10)
    }

    // MARK: Two appearances

    func testAColourChangedInOneAppearanceLeavesTheOtherAndTheThemeFollowsThePhone() throws {
        let base = try theme("forge-heat")
        let old = try draft(base, dark: true)
        var new = old
        new.canvas = "#123456"
        new.effort = "#00FF88"
        let out = try XCTUnwrap(ThemeDraftRules.applySides([(new, old)], to: base))
        XCTAssertEqual(try object(out)["scheme"] as? String, "system")
        XCTAssertEqual(try pair(out, "colors", "canvas"), [try pair(base, "colors", "canvas")[0], "#123456"])
        XCTAssertEqual(try pair(out, "colors", "effort"), [try pair(base, "colors", "effort")[0], "#00FF88"])
        XCTAssertEqual(try pair(out, "colors", "rest"), try pair(base, "colors", "rest"))
        XCTAssertEqual(ThemeDocument.validate(out, knownFontFamilies: Self.fonts, reservedIds: []).issues.filter { $0.severity == .error }, [])
    }

    func testBothAppearancesTakeTheirOwnColour() throws {
        let base = try theme("colorful")
        let light = try draftWithoutAccent(base, dark: false), dark = try draftWithoutAccent(base, dark: true)
        var l = light, d = dark
        l.charge = "#112233"
        d.charge = "#AABBCC"
        let out = try XCTUnwrap(ThemeDraftRules.applySides([(l, light), (d, dark)], to: base))
        XCTAssertEqual(try pair(out, "colors", "charge"), ["#112233", "#AABBCC"])
        XCTAssertEqual(try pair(out, "palette", "chargePrimed"), ["#112233", "#AABBCC"])
        XCTAssertNil(ThemeDraftRules.applySides([(l, dark)], to: base), "one draft holds one appearance")
    }

    func testAnUntouchedDraftLeavesTheFile() throws {
        for id in ["forge-heat", "anvil"] {
            let base = try theme(id), d = try draft(base, dark: true), l = try draft(base, dark: false)
            XCTAssertEqual(try canonical(XCTUnwrap(ThemeDraftRules.applySides([(l, l), (d, d)], to: base))), try canonical(base), id)
        }
    }

    func testAThemeCanBeHeldInOneAppearance() throws {
        let base = try theme("forge-heat"), old = try draft(base, dark: true)
        var new = old
        new.fixesAppearance = true
        XCTAssertEqual(try object(XCTUnwrap(ThemeDraftRules.apply(new, from: old, to: base)))["scheme"] as? String, "dark")
    }

    func testASharedValueIsWrittenOnceWhenBothAppearancesChange() throws {
        let base = try theme("forge-heat")
        let light = try draft(base, dark: false), dark = try draft(base, dark: true)
        var l = light, d = dark
        l.pageMargin = 20
        d.pageMargin = 20
        l.canvas = "#FFFFFF"
        d.canvas = "#000000"
        let both = try XCTUnwrap(ThemeDraftRules.applySides([(d, dark), (l, light)], to: base))
        let one = try XCTUnwrap(ThemeDraftRules.applySides([(d, dark)], to: base))
        XCTAssertEqual(NSDictionary(dictionary: try XCTUnwrap(object(both)["spacing"] as? [String: Any])),
                       NSDictionary(dictionary: try XCTUnwrap(object(one)["spacing"] as? [String: Any])))
        XCTAssertEqual(try pair(both, "colors", "canvas"), ["#FFFFFF", "#000000"])
    }

    // MARK: Rings of their own

    func testNoThemeThatShipsCountsAsHavingItsOwnRingColours() throws {
        for id in ["colorful", "lumen", "forge-heat", "anvil"] {
            let file = try theme(id)
            for side in 0...1 {
                let pairs = try [("chargePrimed", "chargeLine", "charge"), ("ringEffort", "effortLine", "effort"),
                                 ("ringRest", "restLine", "rest")].compactMap { ring, line, score -> (ring: String, score: String)? in
                    let r = try pair(file, "palette", ring)[side], l = try pair(file, "palette", line)[side]
                    return r == "-" ? nil : (r, l == "-" ? try pair(file, "colors", score)[side] : l)
                }
                XCTAssertFalse(ThemeDraftRules.ringsAreOwn(pairs), "\(id) \(side)")
            }
        }
        XCTAssertTrue(ThemeDraftRules.ringsAreOwn([("#3366FF", "#FF4D00")]))
    }

    func testRingsHaveColoursApartFromTheirScores() throws {
        let base = try theme("forge-heat"), old = try draft(base, dark: true)
        var new = old
        new.ringCharge = "#00AA55"
        new.ringEffort = "#3366FF"
        new.ringRest = "#AA33CC"
        let own = try XCTUnwrap(ThemeDraftRules.applySides([(new, old)], to: base))
        XCTAssertEqual(try pair(own, "colors", "effort"), try pair(base, "colors", "effort"), "charts and words keep theirs")
        XCTAssertEqual(try pair(own, "palette", "ringEffort")[1], "#3366FF")
        XCTAssertEqual(try pair(own, "palette", "ringRest")[1], "#AA33CC")
        XCTAssertEqual(try pair(own, "palette", "chargePrimed")[1], "#00AA55")

        // The scores' colours change without the rings, and rings given back take the scores' again.
        var score = new
        score.effort = "#FFFFFF"
        score.charge = "#EEEEEE"
        let apart = try XCTUnwrap(ThemeDraftRules.applySides([(score, new)], to: own))
        XCTAssertEqual(try pair(apart, "palette", "ringEffort")[1], "#3366FF")
        XCTAssertEqual(try pair(apart, "palette", "chargePrimed")[1], "#00AA55")
        var back = score
        back.ringCharge = nil
        back.ringEffort = nil
        back.ringRest = nil
        let joined = try XCTUnwrap(ThemeDraftRules.applySides([(back, score)], to: apart))
        XCTAssertEqual(try pair(joined, "palette", "ringEffort")[1], "#FFFFFF")
        XCTAssertEqual(try pair(joined, "palette", "chargePrimed")[1], "#EEEEEE")
    }

    private func draftWithoutAccent(_ data: Data, dark: Bool) throws -> ThemeDraftValues {
        var d = try draft(data, dark: dark)
        d.accent = nil
        return d
    }
}
