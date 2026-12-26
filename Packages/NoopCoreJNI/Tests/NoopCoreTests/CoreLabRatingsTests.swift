import XCTest
@testable import NoopCore

final class CoreLabRatingsTests: XCTestCase {
    private func ratings(_ readings: [[String: Any]]) async throws -> [String: [String: Any]] {
        let data = try JSONSerialization.data(withJSONObject: ["readings": readings])
        let answer = await CoreCall.run("lab.ratings", String(decoding: data, as: UTF8.self))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
        XCTAssertTrue((object["note"] as? String)?.contains("general") == true)
        return try XCTUnwrap(object["ratings"] as? [String: [String: Any]])
    }

    func testTheReportsRangeComesFirstAndTheGeneralOneIsNamed() async throws {
        let all = try await ratings([
            ["key": "ldl", "takenAt": 200, "value": 3.4, "unit": "mmol/L"],
            ["key": "ldl", "takenAt": 100, "value": 3.0, "unit": "mmol/L", "referenceText": "< 4.0"],
            ["key": "ferritin", "takenAt": 100, "value": 8, "unit": "µg/L"],
            ["key": "custom_marker", "takenAt": 100, "value": 8, "unit": "x"],
        ])
        XCTAssertEqual(all["ldl"]?["status"] as? String, "inRange")
        XCTAssertEqual(all["ferritin"]?["status"] as? String, "low")
        XCTAssertTrue((all["ldl"]?["caption"] as? String)?.contains("your report") == true)
        XCTAssertTrue((all["ferritin"]?["caption"] as? String)?.contains("general") == true)
        XCTAssertNil(all["custom_marker"])
    }
}
