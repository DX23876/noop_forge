import XCTest
@testable import StrandCore

/// The groups that say how building blocks are drawn, the short form of the corners and the readability check, as an
/// imported theme meets them. A file without any of them comes out exactly as before (`ThemeDocumentTests` compares the
/// bundled files with fixtures written before the groups).
final class ThemeRolesDocumentTests: XCTestCase {
    private func lumen() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("StrandDesign/Themes/lumen.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: try Data(contentsOf: url)) as? [String: Any])
    }

    private func validate(_ change: (inout [String: Any]) -> Void) throws -> (ThemeValidation, ThemeJSON?) {
        var theme = try lumen()
        change(&theme)
        let v = ThemeDocument.validate(try JSONSerialization.data(withJSONObject: theme), knownFontFamilies: [], reservedIds: [])
        return (v, try v.json.map { try ThemeJSON.parse($0, maxDepth: 16) })
    }

    private let stages = ["awake": "#F2F2F2", "rem": "#A98BE0", "light": "#4A69BC", "deep": "#2B3E86"]

    // MARK: Groups

    func testAnAbsentGroupStaysAbsentAndAPartialOneIsFilled() throws {
        let (plain, before) = try validate { _ in }
        XCTAssertEqual(plain.issues, [])
        for key in ["charts", "sleepStages", "rating", "header", "night", "background"] { XCTAssertNil(before?[key], key) }

        let (v, json) = try validate {
            $0["charts"] = ["line": "neutral"]
            $0["header"] = [String: Any]()
            $0["night"] = ["top": "sky"]
            $0["sleepStages"] = ["mark": "height"]
            $0["background"] = "scene:test"
        }
        XCTAssertEqual(v.issues, [])
        XCTAssertEqual(json?["charts"], .object([("barRadius", .null), ("endPoint", .bool(true)), ("estimated", .string("dashed")),
                                                 ("gridWidth", .number(0.5)), ("line", .string("neutral")),
                                                 ("lineWidth", .number(2.5)), ("pastOpacity", .number(0.4)),
                                                 ("rangeOpacity", .number(0.16))]))
        XCTAssertEqual(json?["header"]?["surface"], .string("plain"))
        XCTAssertEqual(json?["header"]?["figureWeight"], .null)
        XCTAssertEqual(json?["night"]?["top"], .string("sky"))
        XCTAssertEqual(json?["sleepStages"]?["colors"], .null)
        XCTAssertEqual(json?["background"], .string("scene:test"))
    }

    func testNumbersAreHeldAndWrongShapesRefused() throws {
        let (held, json) = try validate { $0["charts"] = ["lineWidth": 9, "gridWidth": -1, "barRadius": 40] }
        XCTAssertEqual(held.issues.map(\.code), ["outOfRange", "outOfRange", "outOfRange"])
        XCTAssertEqual(json?["charts"]?["lineWidth"], .number(5))
        XCTAssertEqual(json?["charts"]?["gridWidth"], .number(0))
        XCTAssertEqual(json?["charts"]?["barRadius"], .number(12))

        func refused(_ code: String, _ path: String, _ change: (inout [String: Any]) -> Void, line: UInt = #line) throws {
            let (v, _) = try validate(change)
            XCTAssertNil(v.json, path, line: line)
            XCTAssertTrue(v.issues.contains { $0.severity == .error && $0.code == code && $0.path == path }, "\(v.issues)", line: line)
        }
        try refused("unknownValue", "charts.line") { $0["charts"] = ["line": "red"] }
        try refused("wrongType", "charts.endPoint") { $0["charts"] = ["endPoint": "yes"] }
        try refused("unknownValue", "header.figureWeight") { $0["header"] = ["figureWeight": "fat"] }
        try refused("missingKey", "sleepStages.colors.deep") {
            $0["sleepStages"] = ["colors": self.stages.filter { $0.key != "deep" }]
        }
        try refused("missingKey", "rating.high") { $0["rating"] = ["veryLow": "#FFFFFF"] }
        try refused("wrongType", "background") { $0["background"] = ["scene": "test"] }
    }

    /// A theme can name a scene the app ships and nothing else: any other text, an address too, draws no background.
    func testABackgroundTheAppDoesNotShipIsLeftOutAndCarriedOn() throws {
        for name in ["scene:beach", "https://example.com/a.png", "../a.png", ""] {
            var theme = try lumen()
            theme["background"] = name
            let data = try JSONSerialization.data(withJSONObject: theme)
            let v = ThemeDocument.validate(data, knownFontFamilies: [], reservedIds: [])
            XCTAssertEqual(v.issues.map(\.code), ["unknownBackground"])
            XCTAssertTrue(v.issues[0].advice?.contains("Set background to one of none, gradient, scene:alpine, scene:oldtown, scene:tarn, scene:test.") == true)
            let json = try XCTUnwrap(v.json)
            XCTAssertNil(try ThemeJSON.parse(json, maxDepth: 16)["background"])
            let carried = try XCTUnwrap(ThemeDocument.carryingUnknownKeys(from: data, into: json))
            XCTAssertEqual(try ThemeJSON.parse(carried, maxDepth: 16)["background"], .string(name))
        }
    }

    // MARK: Corners

    func testTheShortFormStandsForAllCorners() throws {
        let short: [String: Any] = ["small": 5, "control": 9, "card": 15, "sheet": 21, "xxl": 30]
        let (v, json) = try validate { $0["radii"] = short }
        XCTAssertEqual(v.issues, [])
        let want: [String: Double] = ["xs": 5, "s": 5, "m": 5, "control": 9, "inner": 9, "button": 9, "card": 15,
                                      "panel": 15, "l": 15, "tile": 15, "sheet": 21, "xl": 21, "feature": 21, "xxl": 30]
        guard case let .object(members)? = json?["radii"] else { return XCTFail("no radii") }
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: members.map { ($0.0, $0.1.numberValue) }), want.mapValues { $0 })

        // The stored file holds the older keys only, so an older app and the editor read it too.
        var theme = try lumen()
        theme["radii"] = short
        let carried = try XCTUnwrap(ThemeDocument.carryingUnknownKeys(
            from: try JSONSerialization.data(withJSONObject: theme), into: try XCTUnwrap(v.json)))
        XCTAssertNil(try ThemeJSON.parse(carried, maxDepth: 16)["radii"]?["small"])
    }

    func testTheShortFormNeedsItsFourAndAnOlderFileKeepsItsReading() throws {
        let (missing, _) = try validate { $0["radii"] = ["small": 5, "card": 15] }
        XCTAssertEqual(missing.issues.map(\.path), ["radii.control", "radii.sheet"])
        // The five older roles are complete: read as before, `small` an unknown key.
        let (old, json) = try validate {
            $0["radii"] = ["card": 22, "inner": 12, "control": 12, "button": 16, "panel": 22, "small": 3]
        }
        XCTAssertEqual(old.issues.map(\.code), ["unknownKey"])
        XCTAssertEqual(json?["radii"]?["s"], .number(6))
    }

    // MARK: The check

    /// The generator's `suggest` and `measured` on the same colours (`Tools/gen_themes.py`).
    func testTheSuggestedColourIsTheGenerators() {
        for (fg, bg, floor, want) in Self.oracle {
            XCTAssertEqual(Contrast.suggest(fg, on: bg, floor: floor), want, fg)
            XCTAssertGreaterThanOrEqual(Contrast.ratio(want, on: bg), floor)
        }
        XCTAssertEqual(Contrast.suggest("#777777", on: "#808080", floor: 21), "")
        XCTAssertEqual(Contrast.measured(4.4999), "4.49")
    }

    func testALineNeedsThreeAndTheWarningSaysWhatToChange() throws {
        let (v, _) = try validate {
            var palette = $0["palette"] as! [String: Any]
            palette["chargeLine"] = "#2A302E"
            $0["palette"] = palette
        }
        XCTAssertNotNil(v.json, "a warning never refuses a theme")
        XCTAssertEqual(v.issues.map(\.path), ["palette.chargeLine", "palette.chargeLine"])
        XCTAssertTrue(v.issues.allSatisfy { $0.severity == .warning && $0.code == "lowContrast" && $0.args[3] == "3" })
        let issue = try XCTUnwrap(v.issues.last)
        XCTAssertEqual(issue.advice, "palette.chargeLine on surface has a contrast of \(issue.args[2]) in the dark appearance "
                       + "and needs at least 3. Change palette.chargeLine.dark, for example to \(issue.args[4]).")
        XCTAssertGreaterThanOrEqual(Contrast.ratio(issue.args[4], on: "#141817"), 3)
    }

    func testNeighbouringStagesNeedAStepOrAMark() throws {
        var close = stages
        close["rem"] = "#E6E6E6"
        let (v, _) = try validate { $0["sleepStages"] = ["colors": close] }
        XCTAssertNotNil(v.json)
        XCTAssertEqual(v.issues.map { [$0.code, $0.path, $0.args[0], $0.args[1], $0.args[3]] },
                       [["stagesTooClose", "sleepStages.colors.awake", "light", "rem", "1.5"],
                        ["stagesTooClose", "sleepStages.colors.awake", "dark", "rem", "1.5"]])
        XCTAssertTrue(v.issues[0].advice?.hasSuffix("or set sleepStages.mark to height or pattern.") == true)
        XCTAssertEqual(try validate { $0["sleepStages"] = ["colors": close, "mark": "pattern"] }.0.issues, [])
        XCTAssertEqual(try validate { $0["sleepStages"] = ["colors": self.stages] }.0.issues, [])
    }

    /// The theme that writes every key there is (`complete_theme` in the generator) comes back byte for byte, so the core
    /// reads and writes every key both phones draw.
    func testAThemeWithEveryKeyComesBackByteForByte() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<2 { url.deleteLastPathComponent() }
        let file = try Data(contentsOf: url.appendingPathComponent("ThemeFixtures/complete/complete.json"))
        let v = ThemeDocument.validate(file, knownFontFamilies: [], reservedIds: [])
        XCTAssertEqual(v.issues.filter { $0.severity == .error }, [])
        XCTAssertEqual(Set(v.issues.map(\.code)).subtracting(["lowContrast", "stagesTooClose"]), [])
        XCTAssertEqual(v.json.map { String(decoding: $0, as: UTF8.self) }, String(decoding: file, as: UTF8.self))
    }

    func testTheAdviceTravelsWithTheIssue() throws {
        let issue = ThemeIssue(severity: .warning, code: "lowContrast", path: "colors.accent", args: ["dark", "surface", "2.10", "3", ""])
        let data = try JSONEncoder().encode(issue)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["advice"] as? String, "colors.accent on surface has a contrast of 2.10 in the dark appearance "
                       + "and needs at least 3. Change colors.accent.dark.")
        XCTAssertEqual(try JSONDecoder().decode(ThemeIssue.self, from: data), issue)
        let other = try JSONEncoder().encode(ThemeIssue(severity: .error, code: "notJSON", path: ""))
        XCTAssertFalse(String(decoding: other, as: UTF8.self).contains("advice"))
    }
}

private extension ThemeRolesDocumentTests {
    static let oracle: [(String, String, Double, String)] = [
        ("#3A3F3D", "#141817", 4.5, "#7F8281"),
        ("#BBBBBB", "#FFFFFF", 3, "#949494"),
        ("#777777", "#808080", 4.5, "#171717"),
        ("#FF000080", "#101010", 3, "#A34141"),
        ("#EDF1EF40", "#1D2321", 4.5, "#858988"),
        ("#0090FF", "#FFFFFF", 4.5, "#0078D4"),
        ("#F2B84B", "#FFFFFF", 3, "#B88C39")
    ]
}
