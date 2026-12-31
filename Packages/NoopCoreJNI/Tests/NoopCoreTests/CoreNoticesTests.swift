import XCTest
@testable import NoopCore

/// The one op Android asks for the time of a suggestion: distance, quiet hours and the times to keep go over the bridge.
final class CoreNoticesTests: XCTestCase {
    /// 2026-12-30 12:00 UTC.
    private let noon = 1_798_632_000

    private func place(_ args: [String: Any]) throws -> [String: Any] {
        let json = CoreNotices.place(args)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func testASecondSuggestionKeepsItsDistanceAndBothTimesComeBack() throws {
        let out = try place(["id": "week-recap", "at": noon + 60, "now": noon, "timeZone": "UTC",
                             "placed": ["sleep-debt": noon]])
        XCTAssertEqual(out["at"] as? Int, noon + 20 * 60)
        XCTAssertEqual(out["placed"] as? [String: Int], ["sleep-debt": noon, "week-recap": noon + 20 * 60])
    }

    func testTheQuietHoursAreOnlyKeptWhenTheyAreGiven() throws {
        let night = noon + 11 * 3_600   // 23:00
        let base: [String: Any] = ["id": "noop.syncReminder", "at": night, "now": noon, "timeZone": "UTC"]
        XCTAssertEqual(try place(base)["at"] as? Int, night)
        let quiet = base.merging(["quietStart": 22 * 60, "quietEnd": 7 * 60]) { $1 }
        XCTAssertEqual(try place(quiet)["at"] as? Int, noon + 19 * 3_600)
    }

    func testAnUrgentMessageIsNeverMoved() throws {
        let out = try place(["id": "battery-bedtime", "at": noon + 60, "now": noon, "placed": ["sleep-debt": noon],
                             "quietStart": 0, "quietEnd": 1_439, "timeZone": "UTC"])
        XCTAssertEqual(out["at"] as? Int, noon + 60)
    }
}
