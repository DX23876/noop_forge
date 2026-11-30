import XCTest
import StrandAnalytics
import StrandCore
import WhoopStore
@testable import NoopCore

/// The rhythm ops Android calls (phase 3, Q64, Q65, Q71): one sleep window, quiet hours and the training budget,
/// decided by the core with the ledger round-tripping through Kotlin as a string.
final class CoreRhythmTests: XCTestCase {
    private func run(_ op: String, _ args: [String: Any], reader: StoreReader) async throws -> [String: Any] {
        let json = await CoreRhythm.run(op, args: args, reader: reader) ?? "null"
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func testTheBudgetIsKeptAcrossCallsThroughTheLedgerString() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        // Noon today, local time: outside the standard window and its wind-down.
        let noon = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970) + 12 * 3_600
        var ledger = ""
        for i in 0..<3 {
            let out = try await run("notify.decide", ["kind": "strainTarget", "id": "n\(i)", "at": noon + i * 60,
                                                      "record": true, "ledger": ledger], reader: reader)
            XCTAssertEqual(out["decision"] as? String, "send")
            ledger = out["ledger"] as? String ?? ""
        }
        let fourth = try await run("notify.decide", ["kind": "trainingLoad", "id": "n4", "at": noon + 600,
                                                     "record": true, "ledger": ledger, "urgent": true], reader: reader)
        XCTAssertEqual(fourth["decision"] as? String, "drop")
        XCTAssertEqual(fourth["reason"] as? String, "budget")
    }

    func testWithoutNightsTheWindowFallsBackToTheAlarm() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let w = try await run("sleep.window", ["alarmWakeMinute": 390, "sleepNeedMinutes": 480], reader: reader)
        XCTAssertEqual(w["source"] as? String, "alarm")
        XCTAssertEqual(w["bedtime"] as? Int, 22 * 60 + 30)
        let food = try await run("food.reminderTimes", ["alarmWakeMinute": 390, "sleepNeedMinutes": 480], reader: reader)
        XCTAssertEqual(food["morning"] as? Int, 7 * 60)
        XCTAssertEqual(food["eveningAllowed"] as? Bool, true)
    }
}
