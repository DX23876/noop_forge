import StrandCore
import XCTest
@testable import NoopCore

final class CoreSearchTests: XCTestCase {
    private struct Wire: Decodable { let hits: [Int] }

    private func hits(_ query: String, _ rows: [[String]]) async throws -> [Int] {
        let args = try JSONSerialization.data(withJSONObject: ["query": query, "rows": rows])
        let text = await CoreCall.run("search.hits", String(decoding: args, as: UTF8.self))
        return try JSONDecoder().decode(Wire.self, from: Data(text.utf8)).hits
    }

    func testRowsAreFoundByAWordInAnotherLanguage() async throws {
        let rows = [["Lab book", "blood pressure"], ["Energy", "calories"], ["Settings", "options"]]
        let pressure = try await hits("Blutdruck", rows)
        XCTAssertEqual(pressure, [0])
        let calories = try await hits("calorías", rows)
        XCTAssertEqual(calories, [1])
        let none = try await hits("qwertyuiop", rows)
        XCTAssertEqual(none, [])
    }

    /// Everyday German words that led nowhere before 2026-12-26, each on the page it is about.
    func testEverydayGermanWordsFindTheirPage() {
        let pages = AppPages.searchable(AppPages.Switches())
        func found(_ query: String) -> [AppPages.ID] {
            let words = SearchWords(query, language: "de")
            return pages.filter { words.matches(AppPages.keywords($0)) }
        }
        for (query, page) in [("Bereitschaft", AppPages.ID.charge), ("Kalibrierung", .charge), ("Sätze", .strength), ("Fasten", .food),
                              ("Gerät hinzufügen", .devices), ("Geräte", .devices), ("Training starten", .routines),
                              ("Training starten", .live)] {
            XCTAssertTrue(found(query).contains(page), "\(query) should find \(page.rawValue), found \(found(query).map(\.rawValue))")
        }
        // "Einheiten" is the setting for kilograms and pounds; the training pages stood in front of it.
        XCTAssertFalse(found("Einheiten").contains(.workouts))
    }
}
