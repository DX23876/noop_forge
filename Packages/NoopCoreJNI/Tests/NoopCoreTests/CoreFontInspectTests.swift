import XCTest
import StrandCore
@testable import NoopCore

/// The theme font import's core op for Android: a bundled font reads through the wire, a refused file answers
/// with the reader's error code.
final class CoreFontInspectTests: XCTestCase {
    private func answer(_ args: [String: Any]) async throws -> [String: Any] {
        let json = await CoreCall.run("theme.font.inspect", String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func testABundledFontReadsThroughTheOperation() async throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }   // test file, NoopCoreTests, Tests, NoopCoreJNI
        url.appendPathComponent("StrandDesign/Sources/StrandDesign/Resources/Fonts/Bundled/Inter/Inter[opsz,wght].ttf")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("bundled fonts absent") }
        let object = try await answer(["path": url.path])
        XCTAssertEqual(object["familyName"] as? String, "Inter")
        XCTAssertEqual(object["variable"] as? Bool, true)
        XCTAssertEqual(object["weightMin"] as? Int, 100)
        XCTAssertEqual(object["weightMax"] as? Int, 900)
        XCTAssertEqual(object["scripts"] as? [String], ["latin", "latin-ext", "cyrillic", "greek", "vietnamese"])
        XCTAssertEqual(object["outlines"] as? String, "trueType")
    }

    func testRefusalsAnswerWithTheErrorCode() async throws {
        let missing = try await answer(["path": "/nonexistent/font.ttf"])
        XCTAssertEqual(missing["error"] as? String, "unreadable")
        let noPath = try await answer([:])
        XCTAssertEqual(noPath["error"] as? String, "badArgs")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("font-inspect-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let woff = dir.appendingPathComponent("web.woff2")
        try Data(Array("wOF2".utf8) + [UInt8](repeating: 0, count: 64)).write(to: woff)
        let web = try await answer(["path": woff.path])
        XCTAssertEqual(web["error"] as? String, "woff2")
    }
}
