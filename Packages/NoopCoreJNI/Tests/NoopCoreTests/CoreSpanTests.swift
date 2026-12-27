import StrandCore
import WhoopProtocol
import WhoopStore
import XCTest
@testable import NoopCore

/// A shortened workout through the operations Android calls.
@MainActor
final class CoreSpanTests: XCTestCase {
    func testReadPreviewSetAndRestore() async throws {
        let store = try await WhoopStore.inMemory(), t0 = 1_787_248_800
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        try await store.upsertWorkouts([WorkoutRow(startTs: t0, endTs: t0 + 3_600, sport: "Rowing", source: "manual", durationS: 3_600, energyKcal: 400, avgHr: 120, maxHr: 150,
                                                   strain: 8, distanceM: 6_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
        _ = try await store.insert(Streams(hr: (0..<3_600).map { HRSample(ts: t0 + $0, bpm: 140) }), deviceId: "my-whoop")
        let profile: [String: Any] = ["weightKg": 75, "heightCm": 180, "age": 35, "maxHR": 185]
        func call(_ op: String, _ more: [String: Any] = [:]) async throws -> [String: Any] {
            let out = await CoreSpan.run(op, ["startTs": t0, "sport": "Rowing", "source": "manual", "now": t0 + 4_000, "timeZone": "UTC", "sex": "male", "energyProfile": profile]
                .merging(more) { $1 }, store: store, reader: reader)
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
        }
        let first = try await call("span.read")
        XCTAssertEqual((first["state"] as? [String: Any])?["isShortened"] as? Bool, false)
        let seen = try await call("span.preview", ["from": t0, "to": t0 + 1_800])
        XCTAssertEqual((seen["values"] as? [String: Any])?["avgHr"] as? Int, 140)
        XCTAssertEqual((seen["typedTexts"] as? [String])?.count, 1)
        let set = try await call("span.set", ["from": t0, "to": t0 + 1_800])
        XCTAssertEqual((set["state"] as? [String: Any])?["isShortened"] as? Bool, true)
        XCTAssertEqual((set["analyse"] as? [String])?.count, 2)
        let refused = try await call("span.set", ["from": t0, "to": t0 + 9_000])
        XCTAssertEqual(refused["refusal"] as? String, "outside"); XCTAssertNotNil(refused["refusalText"] as? String)
        let back = try await call("span.restore")
        XCTAssertEqual((back["state"] as? [String: Any])?["isShortened"] as? Bool, false)
        func form(_ end: Int) -> [String: Any] {
            ["startTs": t0, "endTs": end, "sport": "Rowing", "source": "manual", "durationS": end - t0, "energyKcal": 400, "avgHr": 120, "maxHr": 150, "strain": 8, "distanceM": 6_000]
        }
        let same = try await call("span.edit", ["edited": form(t0 + 3_600), "old": form(t0 + 3_600)])
        XCTAssertEqual(same["edited"] as? Bool, false, "the times stand, the phone saves the form as ever")
        let shorter = try await call("span.edit", ["edited": form(t0 + 1_800), "old": form(t0 + 3_600)])
        XCTAssertEqual(shorter["edited"] as? Bool, true)
        let change = try XCTUnwrap((shorter["edit"] as? [String: Any])?["change"] as? [String: Any])
        XCTAssertEqual((change["state"] as? [String: Any])?["originalEndTs"] as? Int, t0 + 3_600)
        XCTAssertEqual((change["state"] as? [String: Any])?["isFromHealth"] as? Bool, false)
        _ = try await call("span.restore")
        let stop = try await call("span.stop")
        XCTAssertNil(stop["suggestion"]); XCTAssertNil(stop["line"]); XCTAssertNotNil(stop["title"])
        let kept = try await call("span.keepEnd")
        XCTAssertEqual(kept["ok"] as? Bool, true)
        let args = try await call("span.set")
        XCTAssertEqual(args["error"] as? String, "args")
        let unknown = try await call("span.erase")
        XCTAssertEqual(unknown["error"] as? String, "unknownOp")
    }
}
