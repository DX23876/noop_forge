import XCTest
@testable import NoopCore
import StrandCore
import WhoopStore

final class CoreValuesTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
        let store = try await WhoopStore.inMemory(), reader = StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"])
        let text = await CoreValues.run(op, args, reader: reader)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    func testTheStatesOfANewStrap() async throws {
        let r = try await call("values.states", ["loadLearningDay": 5, "now": 1_797_768_000])
        XCTAssertEqual(r.count, MetricStates.Metric.allCases.count)
        func text(_ m: String) -> String? { (r[m] as? [String: Any])?["text"] as? String }
        XCTAssertEqual(text("charge"), "Still learning. 4 more nights."); XCTAssertEqual(text("trainingLoad"), "Still learning. 24 more days."); XCTAssertEqual(text("hrv"), "Nothing recorded yet.")
        XCTAssertEqual(text("effort"), "Not worn long enough yet. About 10 more minutes.")
        let some = try await call("values.states", ["metrics": ["hrv"]]); XCTAssertEqual(Array(some.keys), ["hrv"])
    }

    func testACurve() async throws {
        let ts = Array(0..<600) + Array(720..<1200)
        let r = try await call("values.curve", ["signal": "heartRate", "from": 0, "to": 3600, "ts": ts, "values": ts.map { _ in 60.0 }])
        let s = try XCTUnwrap(r["stretches"] as? [[String: Any]])
        XCTAssertEqual(s.map { $0["kind"] as? String }, ["measured", "estimated", "measured", "empty"])
        XCTAssertEqual((r["texts"] as? [String: String])?["estimated"], "Estimated from the readings before and after.")
        let bad = try await call("values.curve", ["signal": "heartRate", "from": 0, "to": 10, "ts": [1], "values": []]); XCTAssertEqual(bad["error"] as? String, "args")
    }
}
