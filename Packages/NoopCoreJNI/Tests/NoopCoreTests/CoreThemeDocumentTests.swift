import XCTest
import StrandCore
@testable import NoopCore

/// The theme import check's core op for Android: a bundled theme passes through the wire by path and by text, a
/// refused file answers with its issue codes, a call without a file with `badArgs`.
final class CoreThemeDocumentTests: XCTestCase {
    private func answer(_ args: [String: Any]) async throws -> [String: Any] {
        let json = await CoreCall.run("theme.validate", String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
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
}
