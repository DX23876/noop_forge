import XCTest
@testable import NoopCore

/// The chart operations Android asks (`CoreCharts`), as its screens send them.
final class CoreChartsTests: XCTestCase {
    private func object(_ op: String, _ args: [String: Any]) throws -> [String: Any] {
        let text = try XCTUnwrap(CoreCharts.run(op, args))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    func testGapsCarryTheirWords() throws {
        let day = 86_400
        XCTAssertFalse(try XCTUnwrap(CoreCharts.run("chart.gaps", ["key": "steps", "times": [0, 3 * day]])).contains(#""estimated":true"#))
        let text = try XCTUnwrap(CoreCharts.run("chart.gaps", ["kind": "daily", "times": [0, day, 3 * day, 9 * day]]))
        let gaps = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [[String: Any]])
        XCTAssertEqual(gaps.map { $0["estimated"] as? Bool }, [true, false])
        XCTAssertEqual(gaps.map { $0["note"] as? String }, ["estimated", "No data"])
        XCTAssertEqual(gaps.first?["step"] as? Int, day)
    }

    func testWindowCountsDayKeysAcrossTheYear() throws {
        let window = try object("chart.window", ["span": "fourWeeks", "last": "2027-01-10", "back": 0, "oldest": "2026-11-01"])
        XCTAssertEqual(window["from"] as? String, "2026-12-14")
        XCTAssertEqual(window["to"] as? String, "2027-01-10")
        XCTAssertEqual(window["hasEarlier"] as? Bool, true)
        let all = try object("chart.window", ["span": "all", "last": "2027-01-10"])
        XCTAssertNil(all["from"] as? String)
        XCTAssertEqual(all["hasEarlier"] as? Bool, false)
    }

    func testSpansHaveTheIPhonesNames() throws {
        let spans = try object("chart.spans", [:])
        XCTAssertEqual((spans["main"] as? [[String: Any]])?.compactMap { $0["name"] as? String }, ["Week", "4 weeks", "Year"])
        XCTAssertEqual((spans["more"] as? [[String: Any]])?.count, 6)
    }

    func testUsual() throws {
        let window: [Double] = [50, 52, 48, 51, 49, 50, 50]
        XCTAssertEqual(try object("chart.usual", ["latest": 60, "window": window])["verdict"] as? String, "above")
        XCTAssertEqual(try object("chart.usual", ["latest": 50, "window": window, "low": 55, "high": 60])["verdict"] as? String, "below")
        XCTAssertEqual(try object("chart.usual", ["latest": 50, "window": [50.0, 51]])["text"] as? String,
                       "5 more days with a value and this says what is usual for you.")
        XCTAssertEqual(try object("chart.usualText", ["verdict": "in", "low": "40", "high": "50 ms"])["text"] as? String,
                       "In your usual range of 40 to 50 ms.")
    }

    func testMissingAndMeaning() throws {
        XCTAssertEqual(try object("chart.missing", ["kind": "nights", "have": 1, "need": 4])["text"] as? String, "Still learning. 3 more nights.")
        XCTAssertEqual(CoreCharts.run("chart.missing", ["kind": "nights", "have": 4, "need": 4]), "null")
        XCTAssertNotNil(try object("chart.meaning", ["key": "hrv"])["means"] as? String)
        XCTAssertEqual(CoreCharts.run("chart.meaning", ["key": "nothing"]), "null")
    }
}
