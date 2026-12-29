import XCTest
@testable import StrandCore

/// The import check of a theme file (`ThemeDocument`): the bundled themes pass clean and come out exactly as the
/// generator's canonical form, an exported theme passes, every refusal and warning has its stable code, and no input,
/// however broken, traps.
final class ThemeDocumentTests: XCTestCase {
    private static var testsDir: URL {
        var url = URL(fileURLWithPath: #filePath)
        url.deleteLastPathComponent()   // ThemeDocumentTests.swift
        url.deleteLastPathComponent()   // StrandCoreTests
        return url
    }

    private static var themesDir: URL {
        testsDir.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("StrandDesign/Themes")
    }

    private static func fixture(_ kind: String, _ id: String) throws -> Data {
        try Data(contentsOf: testsDir.appendingPathComponent("ThemeFixtures/\(kind)/\(id).json"))
    }

    private static func bundledFiles() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: themesDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func validate(_ data: Data, fonts: Set<String> = [], reserved: Set<String> = []) -> ThemeValidation {
        ThemeDocument.validate(data, knownFontFamilies: fonts, reservedIds: reserved)
    }

    private func validate(_ object: Any, fonts: Set<String> = [], reserved: Set<String> = []) throws -> ThemeValidation {
        validate(try JSONSerialization.data(withJSONObject: object), fonts: fonts, reserved: reserved)
    }

    private func lumen() throws -> [String: Any] {
        let data = try Data(contentsOf: Self.themesDir.appendingPathComponent("lumen.json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func codes(_ v: ThemeValidation, _ severity: ThemeIssue.Severity) -> [String] {
        v.issues.filter { $0.severity == severity }.map(\.code)
    }

    private func issue(_ v: ThemeValidation, _ code: String) -> ThemeIssue? { v.issues.first { $0.code == code } }

    // MARK: Bundled themes and the canonical form

    func testEveryBundledThemeValidatesCleanAndMatchesTheGeneratorsCanonicalForm() throws {
        let files = try Self.bundledFiles()
        XCTAssertEqual(files.count, 5)
        for file in files {
            let id = file.deletingPathExtension().lastPathComponent
            let v = validate(try Data(contentsOf: file))
            XCTAssertEqual(v.issues, [], id)
            XCTAssertEqual(v.id, id)
            let json = try XCTUnwrap(v.json, id)
            // Byte for byte what `Tools/gen_themes.py` writes (`canonical_text`).
            XCTAssertEqual(String(decoding: json, as: UTF8.self), String(decoding: try Self.fixture("canonical", id), as: UTF8.self), id)
            // The canonical form is a fixed point.
            let again = validate(json)
            XCTAssertEqual(again.issues, [], id)
            XCTAssertEqual(again.json, json, id)
        }
    }

    func testAnExportedThemePassesAndKeepsEverythingButItsOrder() throws {
        // `export/<id>.json` is the shape `JSONEncoder().encode(theme)` writes (no schema, no order, nils left out);
        // StrandDesign's `ThemeDocumentRoundTripTests` holds the real encoder to it.
        for file in try Self.bundledFiles() {
            let id = file.deletingPathExtension().lastPathComponent
            let v = validate(try Self.fixture("export", id))
            XCTAssertEqual(v.issues, [], id)
            let got = try ThemeJSON.parse(try XCTUnwrap(v.json, id), maxDepth: 16)
            let want = try ThemeJSON.parse(try Self.fixture("canonical", id), maxDepth: 16)
            XCTAssertEqual(got["order"], .number(100, integer: true), id)
            XCTAssertEqual(Self.without("order", got), Self.without("order", want), id)
        }
    }

    private static func without(_ key: String, _ value: ThemeJSON) -> ThemeJSON {
        guard case let .object(members) = value else { return value }
        return .object(members.filter { $0.0 != key })
    }

    func testTheWriterSpellsStringsAndNumbersAsPythonDoes() {
        let value = ThemeJSON.object([("b", .array([.number(0.025), .number(14), .number(-0.0), .null])),
                                      ("a", .string("Ünï \"q\" \\ \n\t\u{01}/")), ("e", .object([])), ("f", .array([]))])
        XCTAssertEqual(value.canonicalText, """
        {
          "a": "Ünï \\"q\\" \\\\ \\n\\t\\u0001/",
          "b": [
            0.025,
            14,
            0,
            null
          ],
          "e": {},
          "f": []
        }

        """)
    }

    // MARK: Errors

    func testRefusedFiles() throws {
        XCTAssertEqual(codes(validate(Data("not json".utf8)), .error), ["notJSON"])
        XCTAssertEqual(codes(validate(Data("{\"a\": 1} x".utf8)), .error), ["notJSON"])
        XCTAssertEqual(codes(validate(Data()), .error), ["notJSON"])
        XCTAssertEqual(codes(validate(Data("[1, 2]".utf8)), .error), ["wrongType"])
        let big = validate(Data(repeating: 0x20, count: ThemeDocument.maxBytes + 1))
        XCTAssertEqual(codes(big, .error), ["tooLarge"])
        XCTAssertEqual(issue(big, "tooLarge")?.args, [String(ThemeDocument.maxBytes + 1), String(ThemeDocument.maxBytes)])
        let deep = String(repeating: "[", count: 10_000) + String(repeating: "]", count: 10_000)
        XCTAssertEqual(codes(validate(Data(deep.utf8)), .error), ["tooDeep"])
        XCTAssertNil(validate(Data(deep.utf8)).json)
    }

    func testEachErrorHasItsCodeAndPath() throws {
        func check(_ change: (inout [String: Any]) -> Void, _ code: String, _ path: String,
                   reserved: Set<String> = [], file: StaticString = #filePath, line: UInt = #line) throws {
            var theme = try lumen()
            change(&theme)
            let v = try validate(theme, reserved: reserved)
            XCTAssertNil(v.json, code, file: file, line: line)
            XCTAssertTrue(v.issues.contains { $0.severity == .error && $0.code == code && $0.path == path },
                          "\(code) at \(path): \(v.issues)", file: file, line: line)
        }
        try check({ $0["schema"] = 2 }, "wrongSchema", "schema")
        try check({ $0["schema"] = "1" }, "wrongSchema", "schema")
        try check({ $0["colors"] = nil }, "missingKey", "colors")
        try check({ t in var c = t["colors"] as! [String: Any]; c["canvas"] = nil; t["colors"] = c }, "missingKey", "colors.canvas")
        try check({ t in var c = t["colors"] as! [String: Any]; c["canvas"] = NSNull(); t["colors"] = c }, "wrongType", "colors.canvas")
        try check({ t in var c = t["card"] as! [String: Any]; c["shadow"] = 1; t["card"] = c }, "wrongType", "card.shadow")
        try check({ $0["order"] = 6.5 }, "wrongType", "order")
        try check({ $0["scheme"] = "neon" }, "unknownValue", "scheme")
        try check({ $0["widgetSet"] = "aurora" }, "unknownValue", "widgetSet")
        try check({ $0["widgetSet"] = 3 }, "wrongType", "widgetSet")
        try check({ t in var r = t["ring"] as! [String: Any]; r["cap"] = "square"; t["ring"] = r }, "unknownValue", "ring.cap")
        try check({ t in var c = t["colors"] as! [String: Any]; c["surface"] = "#12345"; t["colors"] = c }, "badHex", "colors.surface")
        try check({ t in var c = t["colors"] as! [String: Any]; c["rest"] = ["light": "#FFFFFF", "dark": "red"]; t["colors"] = c },
                  "badHex", "colors.rest.dark")
        try check({ $0["id"] = "Lumen" }, "badId", "id")
        try check({ $0["id"] = "x" }, "badId", "id")
        try check({ $0["id"] = "lumen" }, "reservedId", "id", reserved: ["lumen", "colorful"])
        try check({ $0["name"] = "   " }, "nameEmpty", "name")
        try check({ $0["name"] = String(repeating: "n", count: 41) }, "nameTooLong", "name")
        try check({ t in var c = t["colors"] as! [String: Any]; c["onAccent"] = NSNull(); t["colors"] = c }, "accentPair", "colors.onAccent")
        try check({ t in var f = t["fonts"] as! [String: Any]; f["body"] = ["family": "", "weight": "regular"]; t["fonts"] = f },
                  "familyName", "fonts.body.family")
        try check({ t in var f = t["fonts"] as! [String: Any]; f["body"] = ["family": "Inter", "weight": "fat"]; t["fonts"] = f },
                  "unknownValue", "fonts.body.weight")
        let frame: [String: Any] = ["hour": 0, "top": "#000000", "middle": "#000000", "horizon": "#000000"]
        try check({ $0["scene"] = ["sky": [frame]] }, "skyFrames", "scene.sky")
        var late = frame
        late["hour"] = 12
        try check({ $0["scene"] = ["sky": [frame, late]] }, "skyHours", "scene.sky")
        try check({ $0["scene"] = ["sky": [frame, frame]] }, "skyHours", "scene.sky[1].hour")
    }

    func testAMinimalThemeTakesEveryDefault() throws {
        var theme = try lumen()
        for key in ["schema", "order", "washes", "scene", "chrome", "palette", "controls", "sectionLabel", "pageGlow",
                    "tabBar", "scriptFallbacks", "typography"] { theme[key] = nil }
        theme["id"] = "mine"
        theme["radii"] = ["card": 10, "inner": 8, "control": 6, "button": 6, "panel": 12]
        theme["spacing"] = ["gutter": 16, "cardPadding": 16, "cardGap": 12]
        let v = try validate(theme)
        XCTAssertEqual(codes(v, .error), [])
        let json = try ThemeJSON.parse(try XCTUnwrap(v.json), maxDepth: 16)
        XCTAssertEqual(json["schema"], .number(1, integer: true))
        XCTAssertEqual(json["order"], .number(100, integer: true))
        XCTAssertEqual(json["radii"]?["xxl"], .number(28))
        XCTAssertEqual(json["spacing"]?["gutterToday"], .number(22))
        XCTAssertNil(json["palette"])
        // Lumen's Outfit lacks Cyrillic, and without its fallback the Russian app draws it in the system face.
        XCTAssertEqual(v.issues.filter { $0.code == "scriptUncovered" }.map(\.args),
                       [["Outfit", "cyrillic"], ["Outfit", "cyrillic"], ["Outfit", "cyrillic"],
                        ["Instrument Sans", "cyrillic"], ["Instrument Sans", "cyrillic"], ["Instrument Sans", "cyrillic"],
                        ["Instrument Sans", "cyrillic"], ["Instrument Serif", "cyrillic"]])
    }

    // MARK: Warnings

    func testWarningsKeepTheThemeAndDescribeWhatChanged() throws {
        var theme = try lumen()
        theme["id"] = "imported"
        var radii = theme["radii"] as! [String: Any]
        radii["card"] = 99
        theme["radii"] = radii
        var ring = theme["ring"] as! [String: Any]
        ring["thickness"] = 0.1
        theme["ring"] = ring
        theme["sparkle"] = true
        var fonts = theme["fonts"] as! [String: Any]
        fonts["body"] = ["family": "Comic Neue", "weight": "regular"]
        theme["fonts"] = fonts
        theme["scriptFallbacks"] = ["cyrillic": "Outfit", "klingon": "Onest"]
        var colors = theme["colors"] as! [String: Any]
        colors["tertiaryText"] = "#EDF1EF40"
        theme["colors"] = colors

        let v = try validate(theme)
        XCTAssertEqual(codes(v, .error), [])
        let json = try ThemeJSON.parse(try XCTUnwrap(v.json), maxDepth: 16)
        XCTAssertEqual(issue(v, "outOfRange").map { [$0.path] + $0.args }, ["radii.card", "99", "0", "32"])
        XCTAssertEqual(json["radii"]?["card"], .number(32))
        XCTAssertTrue(v.issues.contains { $0.code == "outOfRange" && $0.path == "ring.thickness" })
        XCTAssertEqual(json["ring"]?["thickness"], .number(0.5))
        XCTAssertTrue(v.issues.contains { $0.code == "unknownKey" && $0.path == "sparkle" })
        XCTAssertTrue(v.issues.contains { $0.code == "unknownKey" && $0.path == "scriptFallbacks.klingon" })
        XCTAssertNil(json["sparkle"])
        XCTAssertEqual(issue(v, "unknownFont").map { [$0.path] + $0.args }, ["fonts.body.family", "Comic Neue"])
        XCTAssertEqual(json["fonts"]?["body"]?["family"], .string("Comic Neue"))
        XCTAssertEqual(issue(v, "scriptFallbackUncovered").map { [$0.path] + $0.args },
                       ["scriptFallbacks.cyrillic", "Outfit", "cyrillic"])
        let contrast = v.issues.filter { $0.code == "lowContrast" }
        XCTAssertFalse(contrast.isEmpty)
        XCTAssertTrue(contrast.allSatisfy { $0.path == "colors.tertiaryText" && $0.args.count == 5 && $0.args[3] == "4.5" }, "\(contrast)")
        XCTAssertTrue(v.issues.allSatisfy { $0.severity == .warning })

        // A family the device has (imported or installed) is known, by name with case and spaces ignored.
        let known = try validate(theme, fonts: ["comicneue"])
        XCTAssertNil(issue(known, "unknownFont"))
    }

    func testARepeatedKeyKeepsItsLastValueAndWarns() throws {
        var text = String(decoding: try Data(contentsOf: Self.themesDir.appendingPathComponent("colorful.json")), as: UTF8.self)
        text = text.replacingOccurrences(of: "\"name\": \"Colorful\"", with: "\"name\": \"First\", \"name\": \"Colorful\"")
        let v = validate(Data(text.utf8))
        XCTAssertEqual(v.issues.map(\.code), ["duplicateKey"])
        XCTAssertEqual(v.name, "Colorful")
    }

    // MARK: New ids

    func testNewIDsFollowThePatternAndAvoidTakenOnes() {
        XCTAssertEqual(ThemeDocument.newID(from: "Mitternacht Blau", taken: []), "mitternacht-blau")
        XCTAssertEqual(ThemeDocument.newID(from: "Été à Málaga!", taken: []), "ete-a-malaga")
        XCTAssertEqual(ThemeDocument.newID(from: "Lumen", taken: ["lumen", "lumen-2"]), "lumen-3")
        XCTAssertEqual(ThemeDocument.newID(from: "", taken: []), "theme")
        XCTAssertEqual(ThemeDocument.newID(from: "Ночь", taken: ["theme"]), "theme-2")
        XCTAssertEqual(ThemeDocument.newID(from: "9 Lives", taken: []), "theme-9-lives")
        XCTAssertEqual(ThemeDocument.newID(from: "x", taken: []), "theme-x")
        let long = ThemeDocument.newID(from: String(repeating: "abc ", count: 30), taken: [])
        XCTAssertTrue(long.count >= 31 && long.count <= 32 && !long.hasSuffix("-"), long)
        let next = ThemeDocument.newID(from: String(repeating: "abc ", count: 30), taken: [long])
        XCTAssertTrue(next.hasSuffix("-2") && next.count <= 32, next)
        for name in ["Lumen", "", "---", "🙂🙂", String(repeating: "z", count: 200), "a-"] {
            let id = ThemeDocument.newID(from: name, taken: ["theme", "lumen"])
            XCTAssertTrue(Self.isValidId(id), "\(name) -> \(id)")
            XCTAssertFalse(["theme", "lumen"].contains(id))
        }
    }

    private static func isValidId(_ id: String) -> Bool {
        let s = Array(id.unicodeScalars)
        return (2...32).contains(s.count) && ("a"..."z").contains(s[0])
            && s.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    // MARK: Hostile input

    func testHostileInputsNeverTrap() {
        let inputs: [String] = [
            "", " ", "{", "}", "[", "\"", "\"\\u", "\"\\uD800\"", "\"\\uDC00\"", "\"\\uD800\\u0041\"", "-", "1e", "1e999",
            "-1e999", "01", "1.", ".5", "+1", "NaN", "Infinity", "nul", "tru", "{\"a\"}", "{\"a\":}", "{,}", "[1,]",
            "{\"schema\":1}", "{\"schema\":1,\"id\":5,\"name\":[],\"colors\":7,\"fonts\":\"x\",\"radii\":null}",
            "\u{FEFF}{}", "{\"name\":\"\u{0000}\"}", String(repeating: "{\"a\":", count: 20) + "1" + String(repeating: "}", count: 20),
        ]
        for text in inputs {
            let v = validate(Data(text.utf8))
            XCTAssertNil(v.json, text)
            XCTAssertFalse(v.issues.isEmpty, text)
        }
        // Invalid UTF-8 inside a string, and raw bytes.
        XCTAssertEqual(codes(validate(Data([0x22, 0xC3, 0x28, 0x22])), .error), ["notJSON"])
        XCTAssertEqual(codes(validate(Data([0xFF, 0xFE, 0x00, 0x7B])), .error), ["notJSON"])
    }

    func testRandomMutationsOfEveryBundledThemeNeverTrap() throws {
        var rng = SplitMix(seed: 0x7E4E)
        let alphabet = Array("{}[]\":,0123456789.-eE#ABCDEFabcdef ntrufls\\".utf8)
        for file in try Self.bundledFiles() {
            let original = [UInt8](try Data(contentsOf: file))
            for _ in 0..<300 {
                var bytes = original
                for _ in 0..<(1 + Int(rng.next() % 4)) {
                    guard !bytes.isEmpty else { break }
                    let at = Int(rng.next() % UInt64(bytes.count))
                    switch rng.next() % 4 {
                    case 0: bytes[at] = alphabet[Int(rng.next() % UInt64(alphabet.count))]
                    case 1: bytes.remove(at: at)
                    case 2: bytes.insert(alphabet[Int(rng.next() % UInt64(alphabet.count))], at: at)
                    default: bytes = Array(bytes[..<at])
                    }
                }
                let v = validate(Data(bytes))
                if let json = v.json {
                    // Whatever passes is canonical: checking it again finds no error and changes nothing.
                    let again = validate(json)
                    XCTAssertEqual(codes(again, .error), [])
                    XCTAssertEqual(again.json, json)
                } else {
                    XCTAssertTrue(v.issues.contains { $0.severity == .error })
                }
            }
        }
    }

    func testValuesOfTheWrongTypeAnywhereAreErrorsNotTraps() throws {
        // Every key of Lumen, one at a time, replaced by each kind of wrong value.
        let base = try lumen()
        let replacements: [Any] = [NSNull(), true, 12345.5, "#GGGGGG", [1, 2], ["x": ["y": ["z": 1]]]]
        func paths(_ value: Any, _ prefix: [String]) -> [[String]] {
            guard let dict = value as? [String: Any] else { return [prefix] }
            return [prefix] + dict.keys.sorted().flatMap { paths(dict[$0]!, prefix + [$0]) }
        }
        func replaced(_ value: Any, _ path: ArraySlice<String>, with new: Any) -> Any {
            guard let key = path.first, var dict = value as? [String: Any] else { return new }
            dict[key] = replaced(dict[key] as Any, path.dropFirst(), with: new)
            return dict
        }
        for path in paths(base, []) where !path.isEmpty {
            for new in replacements {
                let theme = replaced(base, path[...], with: new)
                let v = try validate(theme)
                if let json = v.json { XCTAssertEqual(validate(json).json, json, path.joined(separator: ".")) }
            }
        }
    }

    // MARK: Fresh ids and unknown keys

    func testSettingAnIdMakesAnImportWithABadOrTakenIdPass() throws {
        var theme = try lumen()
        theme["id"] = "Not An Id"
        let bad = try JSONSerialization.data(withJSONObject: theme)
        XCTAssertEqual(codes(validate(bad), .error), ["badId"])
        let fixed = try XCTUnwrap(ThemeDocument.settingID("my-lumen", in: bad))
        let v = validate(fixed, reserved: ["lumen"])
        XCTAssertEqual(codes(v, .error), [])
        XCTAssertEqual(v.id, "my-lumen")

        theme.removeValue(forKey: "id")
        let missing = try JSONSerialization.data(withJSONObject: theme)
        XCTAssertEqual(validate(try XCTUnwrap(ThemeDocument.settingID("fresh", in: missing))).id, "fresh")
        XCTAssertNil(ThemeDocument.settingID("x", in: Data("[1]".utf8)))
        XCTAssertNil(ThemeDocument.settingID("x", in: Data(repeating: 0x20, count: ThemeDocument.maxBytes + 1)))
    }

    func testATakenNameGetsTheNextFreeNumber() throws {
        XCTAssertEqual(ThemeDocument.uniqueName("Lumen", taken: ["Salbei"]), "Lumen")
        XCTAssertEqual(ThemeDocument.uniqueName("Lumen", taken: ["lumen"]), "Lumen 2")
        XCTAssertEqual(ThemeDocument.uniqueName("Lumen", taken: ["Lumen", "Lumen 2"]), "Lumen 3")
        XCTAssertEqual(ThemeDocument.uniqueName("Café", taken: ["cafe"]), "Café 2")
        let long = String(repeating: "a", count: 40)
        let numbered = ThemeDocument.uniqueName(long, taken: [long])
        XCTAssertEqual(numbered.count, 40)
        XCTAssertTrue(numbered.hasSuffix(" 2"))

        var theme = try lumen()
        let renamed = try XCTUnwrap(ThemeDocument.settingName("Lumen 2", in: try JSONSerialization.data(withJSONObject: theme)))
        XCTAssertEqual(validate(renamed).name, "Lumen 2")
        theme.removeValue(forKey: "name")
        let added = try XCTUnwrap(ThemeDocument.settingName("Fresh", in: try JSONSerialization.data(withJSONObject: theme)))
        XCTAssertEqual(validate(added).name, "Fresh")
        XCTAssertNil(ThemeDocument.settingName("x", in: Data("[1]".utf8)))
    }

    func testUnknownKeysAreCarriedIntoTheCheckedFileAndStillPass() throws {
        var theme = try lumen()
        theme["future"] = ["level": 2]
        var colors = try XCTUnwrap(theme["colors"] as? [String: Any])
        colors["glowInk"] = "#123456"
        theme["colors"] = colors
        let source = try JSONSerialization.data(withJSONObject: theme)
        let v = validate(source)
        XCTAssertEqual(codes(v, .warning).filter { $0 == "unknownKey" }.count, 2)
        let canonical = try XCTUnwrap(v.json)
        let carried = try XCTUnwrap(ThemeDocument.carryingUnknownKeys(from: source, into: canonical))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: carried) as? [String: Any])
        XCTAssertEqual((object["future"] as? [String: Any])?["level"] as? Int, 2)
        let carriedColours = try XCTUnwrap(object["colors"] as? [String: Any])
        XCTAssertEqual(carriedColours["glowInk"] as? String, "#123456")
        XCTAssertNotNil(carriedColours["canvas"] as? [String: Any], "a known key keeps its checked form")
        // The carried file checks to the same canonical form, and a file with nothing unknown comes out unchanged.
        XCTAssertEqual(validate(carried).json, canonical)
        XCTAssertEqual(ThemeDocument.carryingUnknownKeys(from: canonical, into: canonical), canonical)
        XCTAssertNil(ThemeDocument.carryingUnknownKeys(from: Data("nope".utf8), into: canonical))
    }
}

/// A small seeded generator, so the mutation test is the same on every run.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
