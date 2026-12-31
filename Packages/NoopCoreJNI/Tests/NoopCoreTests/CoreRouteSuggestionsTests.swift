import StrandCore
import WhoopStore
import XCTest
@testable import NoopCore

@MainActor
final class CoreRouteSuggestionsTests: XCTestCase {
    func testTheAnswerAndItsRefusals() async throws {
        let store = try await WhoopStore.inMemory(), t0 = 1_787_248_800, start = 1_786_000_000
        func call(_ args: [String: Any]) async throws -> [String: Any] {
            let out = await CoreRouteSuggestions.run(["now": t0, "timeZone": "UTC"].merging(args) { $1 }, store: store)
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
        }
        let none = try await call(["kind": "easy", "family": "running", "minutes": 50])
        XCTAssertEqual(none["missing"] as? String, "noRoutes"); XCTAssertNotNil(none["missingText"] as? String)
        try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 3_000, sport: "Running", source: "manual", durationS: 3_000, energyKcal: nil, avgHr: nil, maxHr: nil,
                                                   strain: nil, distanceM: 9_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "strap")
        _ = try await RouteDigests.put((0...600).map { .init(lat: 48 + Double($0) * 15 / 111_195, lon: 11, ts: Double(start + $0 * 5)) },
                                       for: WorkoutKey(deviceId: "strap", startTs: start, sport: "Running"), store: store, now: 1)
        let page = try await call(["kind": "easy", "family": "running", "minutes": 50, "near": ["lat": 48.001, "lon": 11]])
        let first = try XCTUnwrap((page["suggestions"] as? [[String: Any]])?.first)
        XCTAssertNotNil(first["polyline"] as? String); XCTAssertNotNil(first["whyText"] as? String); XCTAssertNotNil(first["climbUnknownText"] as? String)
        XCTAssertEqual(((first["suggestion"] as? [String: Any])?["awayM"] as? Double) ?? 0, 111, accuracy: 20)
        let list = await CoreOwnRoutes.run("routes.own", ["now": t0, "timeZone": "UTC"], store: store)
        let own = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(list.utf8)) as? [String: Any], list)
        let route = try XCTUnwrap((own["routes"] as? [[String: Any]])?.first)
        XCTAssertEqual((route["route"] as? [String: Any])?["sessionId"] as? String, "strap|\(start)|Running"); XCTAssertNotNil(route["polyline"] as? String); XCTAssertNotNil(route["usesText"] as? String)
        XCTAssertEqual((own["families"] as? [[String: Any]])?.first?["id"] as? String, "running"); XCTAssertEqual((own["courses"] as? [Any])?.count, 0)
        let map = await CoreWays.run("ways.map", ["now": t0, "timeZone": "UTC"], store: store)
        let drawn = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(map.utf8)) as? [String: Any], map)
        XCTAssertEqual((drawn["usualBounds"] as? [Double])?.count, 4); XCTAssertEqual((drawn["families"] as? [[String: Any]])?.count, 1)
        for bad in [["kind": "easy", "family": "running"], ["kind": "walk", "family": "running", "minutes": 5], ["session": ["x": 1]], ["kind": "easy", "family": "running", "minutes": 5, "near": ["lat": 99, "lon": 1]]] as [[String: Any]] {
            let e = try await call(bad)
            XCTAssertEqual(e["error"] as? String, "args")
        }
    }
}
