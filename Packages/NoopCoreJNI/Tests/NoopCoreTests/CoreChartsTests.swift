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
        let days = (11...17).map { "2026-05-\($0)" }
        let window: [String: Any] = ["days": days, "values": [50.0, 52, 48, 51, 49, 50, 50], "today": "2026-05-18", "key": "strain"]
        func usual(_ latest: Double, _ more: [String: Any] = [:]) throws -> [String: Any] {
            try object("chart.usual", window.merging(["latest": latest]) { $1 }.merging(more) { $1 })
        }
        XCTAssertEqual(try usual(60)["verdict"] as? String, "above")
        XCTAssertEqual(try usual(50, ["low": 55, "high": 60])["verdict"] as? String, "below")
        XCTAssertEqual(try usual(10, ["day": "2026-05-18"])["verdict"] as? String, "running")
        XCTAssertEqual(try usual(50, ["days": Array(days.prefix(2)), "values": [50.0, 51]])["text"] as? String,
                       "5 more days with a value and this says what is usual for you.")
        XCTAssertEqual(try object("chart.usualText", ["verdict": "running", "low": "48", "high": "52"])["text"] as? String,
                       "So far today. A whole day is usually 48 to 52.")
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
