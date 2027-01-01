import XCTest
import StrandCore
@testable import NoopCore

/// The theme import check's core op for Android: a bundled theme passes through the wire by path and by text, a
/// refused file answers with its issue codes, a call without a file with `badArgs`; asked to, the check carries a
/// file's unknown parts into the kept file, and the editor's draft is written into a file through `theme.draft.apply`.
final class CoreThemeDocumentTests: XCTestCase {
    private func answer(_ args: [String: Any], op: String = "theme.validate") async throws -> [String: Any] {
        let json = await CoreCall.run(op, String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    private var lumen: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }   // test file, NoopCoreTests, Tests, NoopCoreJNI
        return url.appendingPathComponent("StrandDesign/Themes/lumen.json")
    }

    func testABundledThemePassesByPathAndByText() async throws {
        let byPath = try await answer(["path": lumen.path, "knownFonts": [], "reservedIds": []])
        XCTAssertEqual(byPath["id"] as? String, "lumen")
        XCTAssertEqual((byPath["issues"] as? [Any])?.count, 0)
        let canonical = try XCTUnwrap(byPath["json"] as? String)
        let byText = try await answer(["json": canonical])
        XCTAssertEqual(byText["json"] as? String, canonical)
        let reserved = try await answer(["path": lumen.path, "reservedIds": ["lumen"]])
        XCTAssertNil(reserved["json"])
        let issues = try XCTUnwrap(reserved["issues"] as? [[String: Any]])
        XCTAssertEqual(issues.first?["code"] as? String, "reservedId")
        XCTAssertEqual(issues.first?["severity"] as? String, "error")
    }

    func testRefusals() async throws {
        let none = try await answer([:])
        XCTAssertEqual(none["error"] as? String, "badArgs")
        let missing = try await answer(["path": "/nonexistent/theme.json"])
        XCTAssertEqual(missing["error"] as? String, "unreadable")
        let broken = try await answer(["json": "{"])
        XCTAssertEqual((broken["issues"] as? [[String: Any]])?.first?["code"] as? String, "notJSON")
    }

    func testTheCheckCarriesUnknownKeysWhenAsked() async throws {
        var file = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: lumen)) as? [String: Any])
        file["futureGroup"] = ["x": 1]
        let text = String(decoding: try JSONSerialization.data(withJSONObject: file), as: UTF8.self)
        let plain = try await answer(["json": text])
        XCTAssertNil(plain["kept"])
        XCTAssertFalse(try XCTUnwrap(plain["json"] as? String).contains("futureGroup"))
        let carried = try await answer(["json": text, "carryUnknownKeys": true])
        XCTAssertTrue(try XCTUnwrap(carried["kept"] as? String).contains("futureGroup"))
    }

    func testADraftIsWrittenIntoTheFile() async throws {
        let text = String(decoding: try Data(contentsOf: lumen), as: UTF8.self)
        var values: [String: Any] = [
            "name": "Lumen", "dark": true, "accent": NSNull(), "canvas": "#000000", "surface": "#111111",
            "primaryText": "#FFFFFF", "secondaryText": "#CCCCCC", "tertiaryText": "#999999", "charge": "#00FF00",
            "effort": "#FF0000", "rest": "#0000FF", "titleFamily": "system", "figureFamily": "system",
            "textFamily": "system", "cornerRadius": 22.0, "pageMargin": 20.0, "uppercaseLabels": false,
            "glowOn": true, "glowColor": "#0F6E96", "sourceScheme": "dark",
        ]
        let original = values
        values["name"] = "Harbour"
        let out = try await answer(["json": text, "draft": values, "original": original], op: "theme.draft.apply")
        let json = try XCTUnwrap(out["json"] as? String)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(object["name"] as? String, "Harbour")
        let bad = try await answer(["json": text, "draft": ["name": "x"], "original": original], op: "theme.draft.apply")
        XCTAssertEqual(bad["error"] as? String, "badArgs")
        values["cardStyle"] = "outlined"
        let card = try await answer(["json": text, "draft": values, "original": original], op: "theme.draft.apply")
        let carded = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(try XCTUnwrap(card["json"] as? String).utf8))
            as? [String: Any])
        XCTAssertEqual(((carded["card"] as? [String: Any])?["borderWidth"] as? NSNumber)?.doubleValue, 1)
    }

    func testABundledThemeIsAdjustedRebasedAndPutBackToAnOrdinaryFile() async throws {
        let base = String(decoding: try Data(contentsOf: lumen), as: UTF8.self)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(base.utf8)) as? [String: Any])
        var colors = try XCTUnwrap(object["colors"] as? [String: Any])
        colors["canvas"] = "#101418"
        object["colors"] = colors
        let edited = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
        let fonts = ["Onest", "Unbounded"]
        let made = try await answer(["base": base, "edited": edited, "knownFonts": fonts], op: "theme.adjust.file")
        let file = try XCTUnwrap(made["json"] as? String)
        let same = try await answer(["base": base, "edited": base, "knownFonts": fonts], op: "theme.adjust.file")
        XCTAssertTrue(same["json"] is NSNull, "nothing changed, no file")
        let now = try await answer(["file": file, "base": base, "knownFonts": fonts], op: "theme.adjust.rebase")
        XCTAssertEqual(now["json"] as? String, file)
        let plain = try await answer(["file": file], op: "theme.adjust.plain")
        XCTAssertFalse(try XCTUnwrap(plain["json"] as? String).contains("\"adjusted\""))
        let bad = try await answer(["base": base], op: "theme.adjust.file")
        XCTAssertEqual(bad["error"] as? String, "badArgs")
    }

    func testRingsAreToldApartFromTheirScores() async throws {
        func side(_ ringRest: String) -> [String: Any] {
            ["charge": "#FFC878", "effort": "#FF4D00", "rest": "#5F7084", "chargeModerate": NSNull(), "chargePrimed": NSNull(),
             "chargePeak": NSNull(), "ringEffort": NSNull(), "ringRest": ringRest]
        }
        let near = try await answer(["sides": [side("#66788D")]], op: "theme.rings.own")
        XCTAssertEqual(near["own"] as? Bool, false)
        let own = try await answer(["sides": [side("#66788D"), side("#3366FF")]], op: "theme.rings.own")
        XCTAssertEqual(own["own"] as? Bool, true)
        let said = try await answer(["sides": [side("#66788D")], "written": true], op: "theme.rings.own")
        XCTAssertEqual(said["own"] as? Bool, true, "the file's own word decides")
        let bad = try await answer(["pairs": [["#3366FF", "#FF4D00"]]], op: "theme.rings.own")
        XCTAssertEqual(bad["error"] as? String, "badArgs")
    }

    func testACardAnswersItsPreset() async throws {
        let flat = try await answer(["borderWidth": 0, "borderOpacity": 0, "shadow": false, "topHighlight": false,
                                     "glass": NSNull()], op: "theme.card.preset")
        XCTAssertEqual(flat["preset"] as? String, "flat")
        let own = try await answer(["borderWidth": 0.75, "borderOpacity": 0.08, "shadow": false, "topHighlight": false,
                                    "glass": ["top": 0.025, "bottom": 0]], op: "theme.card.preset")
        XCTAssertTrue(own["preset"] is NSNull)
        let bad = try await answer(["shadow": false], op: "theme.card.preset")
        XCTAssertEqual(bad["error"] as? String, "badArgs")
    }
}
