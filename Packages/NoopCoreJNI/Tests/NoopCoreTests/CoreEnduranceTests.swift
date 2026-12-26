import XCTest
import StrandCore
import StrandTraining
import WhoopStore
@testable import NoopCore

/// The heat form and the reserve through the operations Android calls.
@MainActor
final class CoreEnduranceTests: XCTestCase {
    /// 2026-08-20 12:00 UTC.
    private let noon = 1_787_227_200

    private func object(_ out: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    func testHeatAsksForWeatherAndTakesIt() async throws {
        let store = try await WhoopStore.inMemory()
        func heat(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
            try object(await CoreHeat.run(op, args.merging(["now": noon + 20_000, "timeZone": "UTC"]) { a, _ in a }, store: store))
        }
        try await store.upsertWorkouts([WorkoutRow(startTs: noon, endTs: noon + 4_200, sport: "Running", source: "manual", durationS: 4_200, energyKcal: nil,
                                                   avgHr: nil, maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        let key: [String: Any] = ["deviceId": "strap", "startTs": noon, "sport": "Running"]
        func page(_ args: [String: Any]) async throws -> [String: Any] {
            let read = try await heat("heat.read", args)
            return try XCTUnwrap(read["page"] as? [String: Any])
        }
        var now = try await page([:])
        XCTAssertEqual((now["questions"] as? [Any])?.count, 1)

        let points = (0...420).map { TimedFix(lat: 48.13 + Double($0) * 30 / 111_195, lon: 11.57, ts: Double(noon + $0 * 10)) }
        try await RouteDigests.put(points, for: WorkoutKey(deviceId: "strap", startTs: noon, sport: "Running"), store: store, now: noon)
        let asked = try await heat("heat.read", [:])
        XCTAssertNotNil(asked["missingText"])
        let needs = try XCTUnwrap((asked["page"] as? [String: Any])?["needs"] as? [[String: Any]])
        XCTAssertFalse(needs.isEmpty)
        let weather = needs.map { $0.merging(["conditions": ["temperatureC": 33, "dewPointC": 19, "windMps": 1, "rainMm": 0, "cloud": 0]]) { a, _ in a } }
        now = try await page(["weather": weather])
        XCTAssertEqual((now["state"] as? [String: Any])?["heatDays14"] as? Int, 1)
        XCTAssertEqual(((now["sessions"] as? [[String: Any]])?.first?["heat"] as? [String: Any])?["source"] as? String, "weather")
        let broken = try await heat("heat.read", ["weather": [["lat": 1]]])
        XCTAssertEqual(broken["error"] as? String, "args")

        _ = try await heat("heat.answer", key.merging(["hot": false]) { a, _ in a })
        now = try await page(["weather": weather])
        XCTAssertEqual((now["state"] as? [String: Any])?["heatDays14"] as? Int, 0)

        let extreme = try await heat("heat.advice", ["conditions": ["temperatureC": 39, "dewPointC": 25, "windMps": 1, "rainMm": 0], "lat": 48.1, "lon": 11.6, "now": noon, "usedToHeat": true])
        XCTAssertEqual(extreme["advice"] as? String, "against")
        XCTAssertNotNil(extreme["text"])
    }
}
