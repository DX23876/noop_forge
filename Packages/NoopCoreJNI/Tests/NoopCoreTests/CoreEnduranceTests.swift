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
        try await PastWeather.setConsent(true, store: store)
        let asked = try await heat("heat.read", [:])
        XCTAssertNotNil(asked["missingText"])
        let needs = try XCTUnwrap((asked["page"] as? [String: Any])?["needs"] as? [[String: Any]])
        XCTAssertFalse(needs.isEmpty)
        let weather = needs.map { $0.merging(["conditions": ["temperatureC": 33, "dewPointC": 19, "windMps": 1, "rainMm": 0, "cloud": 0]]) { a, _ in a } }
        now = try await page(["weather": weather])
        XCTAssertEqual((now["state"] as? [String: Any])?["heatDays14"] as? Int, 1)
        XCTAssertEqual(((now["sessions"] as? [[String: Any]])?.first?["heat"] as? [String: Any])?["source"] as? String, "weather")
        XCTAssertNotNil(asked["safetyText"])
        // The core names the addresses, the phone reads them, the core keeps the hours.
        let due = try object(await CorePastWeather.run("weather.past.due", ["needs": needs, "now": noon + 20_000], store: store))
        let requests = try XCTUnwrap(due["requests"] as? [[String: Any]])
        XCTAssertEqual(requests.count, 1)
        XCTAssertTrue((requests.first?["url"] as? String)?.hasPrefix("https://api.open-meteo.com/v1/forecast?") == true)
        let kept = try object(await CorePastWeather.run("weather.past.keep", ["requests": requests, "bodies": [NSNull()], "now": noon + 20_000], store: store))
        XCTAssertEqual(kept["new"] as? Bool, false)
        let broken = try await heat("heat.read", ["weather": [["lat": 1]]])
        XCTAssertEqual(broken["error"] as? String, "args")

        _ = try await heat("heat.answer", key.merging(["hot": false]) { a, _ in a })
        now = try await page(["weather": weather])
        XCTAssertEqual((now["state"] as? [String: Any])?["heatDays14"] as? Int, 0)

        let extreme = try await heat("heat.advice", ["conditions": ["temperatureC": 39, "dewPointC": 25, "windMps": 1, "rainMm": 0], "lat": 48.1, "lon": 11.6, "now": noon, "usedToHeat": true])
        XCTAssertEqual(extreme["advice"] as? String, "against")
        XCTAssertNotNil(extreme["text"])
    }

    func testTheReserveLiveAndItsRefusal() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let none = try object(await CoreReserve.run("reserve.read", ["now": noon, "timeZone": "UTC", "maxHR": 190], reader: reader))
        XCTAssertEqual(none["title"] as? String, "Not enough hard rides yet")
        XCTAssertEqual(none["refusal"] as? String, "noSessions")
        let ride = try object(await CoreReserve.run("reserve.ride", ["deviceId": "x", "startTs": 1, "sport": "Cycling"], reader: reader))
        XCTAssertEqual(ride["refusal"] as? String, "noPower")

        let recording = SensorRecording()
        let args: [String: Any] = ["reserve": ["lastingW": 250, "capacityJ": 20_000, "efforts": 3], "at": noon + 99]
        XCTAssertEqual(CoreReserve.live(args, recording: recording), "null")
        recording.begin(startTs: noon, file: nil)
        for s in 0..<100 { recording.packet(sensor: "A", uuid16: "2A63", [0, 0, 0x5E, 0x01], at: Double(noon + s)) }
        let live = try object(CoreReserve.live(args, recording: recording))
        XCTAssertEqual(live["percent"] as? Int, 50)
        XCTAssertEqual(live["text"] as? String, "About 50 percent left")
        XCTAssertEqual(live["lastsText"] as? String, "At this power about 2 minutes more")
        XCTAssertEqual((live["recent"] as? [Any])?.count, 100)
        XCTAssertEqual(CoreReserve.live(["reserve": ["lastingW": -1, "capacityJ": 1, "efforts": 0]], recording: recording), #"{"error":"args"}"#)
    }
}
