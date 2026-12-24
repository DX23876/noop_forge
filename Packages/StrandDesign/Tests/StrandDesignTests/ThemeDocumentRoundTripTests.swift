import XCTest
@testable import StrandDesign

/// The theme file round trip between the core's import check (`ThemeDocument` in StrandCore, which this package
/// cannot import) and `Theme`, through the fixtures `Tools/gen_themes.py` writes into
/// `Packages/StrandCore/Tests/ThemeFixtures`. StrandCore's `ThemeDocumentTests` holds the core to the same files:
///
/// - `canonical/<id>.json` is what `ThemeDocument.validate` returns as `json` for a bundled theme (byte for byte, checked
///   there); here it decodes with `JSONDecoder` into exactly the catalogue's `Theme`.
/// - `export/<id>.json` is checked there to pass `validate` with no issue; here `JSONEncoder().encode(theme)` of each
///   catalogue theme gives exactly that document, so an exported theme passes the import check.
final class ThemeDocumentRoundTripTests: XCTestCase {
    private static var fixtures: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }   // file, StrandDesignTests, Tests, StrandDesign
        return url.appendingPathComponent("StrandCore/Tests/ThemeFixtures")
    }

    private func fixture(_ kind: String, _ id: String) throws -> Data {
        try Data(contentsOf: Self.fixtures.appendingPathComponent("\(kind)/\(id).json"))
    }

    func testEveryBundledThemeHasBothFixtures() throws {
        for kind in ["canonical", "export"] {
            let names = try FileManager.default.contentsOfDirectory(atPath: Self.fixtures.appendingPathComponent(kind).path)
                .filter { $0.hasSuffix(".json") }.sorted()
            XCTAssertEqual(names, ThemeCatalog.all.map { "\($0.id).json" }.sorted(), kind)
        }
    }

    func testTheCanonicalFileDecodesIntoTheCatalogueTheme() throws {
        for theme in ThemeCatalog.all {
            let decoded = try JSONDecoder().decode(Theme.self, from: try fixture("canonical", theme.id))
            XCTAssertEqual(decoded, theme, theme.id)
        }
    }

    func testEncodingATheme() throws {
        for theme in ThemeCatalog.all {
            let encoded = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(theme)) as? NSDictionary
            let expected = try JSONSerialization.jsonObject(with: try fixture("export", theme.id)) as? NSDictionary
            XCTAssertNotNil(encoded, theme.id)
            XCTAssertEqual(encoded, expected, theme.id)
            // And the encoded theme decodes back into itself.
            XCTAssertEqual(try JSONDecoder().decode(Theme.self, from: try JSONEncoder().encode(theme)), theme, theme.id)
        }
    }
}
