import XCTest
@testable import StrandDesign

/// The app's way from a theme file to a `Theme` (`ThemeFile`): what the core's check returns, what an export writes
/// and the one-hex form all decode into the same theme.
final class ThemeFileTests: XCTestCase {
    private func fixture(_ kind: String, _ id: String) throws -> Data {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return try Data(contentsOf: url.appendingPathComponent("StrandCore/Tests/ThemeFixtures/\(kind)/\(id).json"))
    }

    func testTheCheckedAndTheExportedFileDecodeThroughTheAppsPath() throws {
        for theme in ThemeCatalog.all {
            XCTAssertEqual(ThemeFile.decode(try fixture("canonical", theme.id)), theme, theme.id)
            XCTAssertEqual(ThemeFile.decode(try fixture("export", theme.id)), theme, theme.id)
        }
    }

    func testFoldedFilesDecodeAsTheSameTheme() throws {
        for theme in ThemeCatalog.all {
            let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(theme))
            let folded = try XCTUnwrap(ThemeFile.foldColours(object) as? [String: Any], theme.id)
            XCTAssertEqual(ThemeFile.decode(folded), theme, theme.id)
        }
    }

    func testSpreadingTwiceChangesNothing() throws {
        let once = ThemeFile.spreadColours(["canvas": "#101010", "pair": ["light": "#FFFFFF", "dark": "#000000"]])
        let twice = ThemeFile.spreadColours(once)
        XCTAssertEqual(once as? NSDictionary, twice as? NSDictionary)
    }
}
