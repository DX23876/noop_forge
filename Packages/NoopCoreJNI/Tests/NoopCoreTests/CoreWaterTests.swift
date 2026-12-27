import XCTest
@testable import NoopCore

/// The water text Android shows, over the wire.
final class CoreWaterTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any]) throws -> [String: Any] {
        let out = try XCTUnwrap(CoreWater.run(op, args))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    func testAmountsFollowTheUnit() throws {
        let drink = try call("water.drink", ["ml": 237, "units": "imperial"])
        XCTAssertEqual(drink["text"] as? String, "8 fl oz")
        XCTAssertEqual(drink["value"] as? String, "8")
        XCTAssertEqual(drink["unit"] as? String, "fl oz")
        XCTAssertEqual(drink["spoken"] as? String, "8 fluid ounces")
        let day = try call("water.total", ["ml": 1_250, "units": "metric"])
        XCTAssertEqual(day["unit"] as? String, "L")
        XCTAssertEqual(day["number"] as? Double, 1.3)
        XCTAssertEqual(try call("water.card", ["ml": 1_200, "goalMl": 3_200, "units": "imperial"])["text"] as? String, "41 / 108 fl oz")
        // A phone that names no unit is metric.
        XCTAssertEqual(try call("water.drink", ["ml": 250])["text"] as? String, "250 ml")
    }

    func testTheButtonsAndTheAmountField() throws {
        let metric = try call("water.quick", ["units": "metric"])
        XCTAssertEqual((metric["amounts"] as? [[String: Any]])?.compactMap { $0["ml"] as? Int }, [30, 250, 500])
        XCTAssertEqual(metric["line"] as? String, "Sip 30 ml · Cup 250 ml · Bottle 500 ml")
        let imperial = try call("water.quick", ["units": "imperial"])
        XCTAssertEqual(imperial["line"] as? String, "Sip 1 fl oz · Cup 8 fl oz · Glass 12 fl oz · Bottle 16 fl oz")
        XCTAssertEqual(imperial["largest"] as? String, "100 fl oz")
        XCTAssertEqual(try call("water.typed", ["amount": 20, "units": "imperial"])["ml"] as? Int, 591)
        XCTAssertNil(try call("water.typed", ["amount": 0, "units": "metric"])["ml"])
        XCTAssertNil(CoreWater.run("water.unknown", [:]))
    }
}
