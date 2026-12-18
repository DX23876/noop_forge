import XCTest
import NoopCore
import StrandAnalytics

/// The long view's pure ops as Android asks them (`trends.window.buckets`, `trends.window.jump`) and the year letter's
/// words from its figures (`messages.post` with kind "year-letter"), each through `CoreCall.run`.
final class CoreLongViewTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
        let json = await CoreCall.run(op, String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
        XCTAssertFalse(json.contains("\"error\""), "\(op) answered \(json)")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func testThreeYearsOfAllHistoryDrawMonthsAndAQuarterDrawsWeeks() async throws {
        let points = (0..<1100).map { [TrendLongView.dayKey(epoch: TrendLongView.epochDay("2024-01-01")! + $0), 50.0] as [Any] }
        let all = try await call("trends.window.buckets", ["points": points, "today": "2027-01-04", "firstWeekday": 2])
        XCTAssertEqual(all["granularity"] as? String, "month")
        XCTAssertEqual((all["points"] as? [Any])?.count, 37)
        let quarter = try await call("trends.window.buckets", ["points": Array(points.suffix(90)), "today": "2027-01-04",
                                                                "spanDays": 90, "firstWeekday": 2])
        XCTAssertEqual(quarter["granularity"] as? String, "week")
    }

    func testJumpFindsTheWeekAndOffersTwoYearsOnlyPastOne() async throws {
        let jump = try await call("trends.window.jump", ["day": "2026-12-07", "today": "2026-12-18", "firstWeekday": 2,
                                                         "earliest": "2025-06-01"])
        XCTAssertEqual(jump["offset"] as? Int, -1)
        XCTAssertEqual(jump["twoYears"] as? Bool, true)
        let young = try await call("trends.window.jump", ["today": "2026-12-18", "firstWeekday": 2, "earliest": "2026-03-01"])
        XCTAssertEqual(young["twoYears"] as? Bool, false)
    }

    func testTheYearLetterIsWrittenFromItsFigures() async throws {
        let numbers: [String: Double] = ["year": 2025, "full": 1, "dataDays": 320, "nights": 300, "sleepMedian": 430,
                                         "sessions": 120, "trainingMin": 6000]
        let posted = try await call("messages.post", ["inbox": "", "kind": "year-letter", "id": "year-letter:2025",
                                                      "numbers": numbers, "now": 1_767_600_000])
        let title = try XCTUnwrap(posted["title"] as? String)
        let body = try XCTUnwrap(posted["body"] as? String)
        XCTAssertTrue(title.contains("2025"))
        XCTAssertTrue(body.contains("320"))
        XCTAssertTrue(body.contains("120"))
        XCTAssertEqual(posted["topic"] as? String, "data")
    }
}
