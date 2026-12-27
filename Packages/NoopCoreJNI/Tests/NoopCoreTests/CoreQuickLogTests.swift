import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// The Log widget's and the plus sheet's one tap on Android: the same `QuickLog` as on the iPhone, over the wire.
final class CoreQuickLogTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any], _ reader: StoreReader) async throws -> [String: Any] {
        let json = String(data: try JSONSerialization.data(withJSONObject: args), encoding: .utf8)!
        let out = await CoreJournal.run(op, args: args, json: json, reader: reader)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }
    private func item(_ id: String, at: Int, _ reader: StoreReader) async throws -> [String: Any]? {
        let board = try await call("journal.quickBoard", ["lang": "en", "waterUnits": "metric", "at": at], reader)
        return (board["items"] as? [[String: Any]])?.first { $0["id"] as? String == id }
    }

    func testATapIsStoredOnceShownAndTakenBack() async throws {
        let reader = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Int(Date().timeIntervalSince1970)
        let before = try await item("caffeine", at: now, reader)
        XCTAssertEqual(before?["logged"] as? Bool, false)
        let water = try await item("water", at: now, reader)
        XCTAssertEqual(water?["amount"] as? Double, 250)

        let tap: [String: Any] = ["id": "caffeine", "token": "A", "current": "A", "amount": 80, "unit": "mg", "at": now]
        let first = try await call("journal.quickLog", tap, reader)
        XCTAssertEqual(first["logged"] as? Bool, true)
        // The same tap delivered again.
        let again = try await call("journal.quickLog", tap, reader)
        XCTAssertEqual(again["logged"] as? Bool, false)
        // A tap on the drawing from before: the tile's token is another one by now.
        var old = tap
        old["current"] = "B"
        let late = try await call("journal.quickLog", old, reader)
        XCTAssertEqual(late["logged"] as? Bool, false)

        let after = try await item("caffeine", at: now, reader)
        XCTAssertEqual(after?["logged"] as? Bool, true)
        XCTAssertEqual(after?["loggedAt"] as? Int, now)

        let undone = try await call("journal.undo", ["change": try XCTUnwrap(first["change"])], reader)
        XCTAssertEqual(undone["ok"] as? Bool, true)
        let gone = try await item("caffeine", at: now, reader)
        XCTAssertEqual(gone?["logged"] as? Bool, false)
    }

    /// The water tile is written in the unit the phone sends: a cup and the day's total.
    func testTheWaterTileFollowsTheUnit() async throws {
        let reader = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Int(Date().timeIntervalSince1970)
        for (units, cup, detail, total) in [("metric", 250.0, "250 ml", "0.3 L"), ("imperial", 237.0, "8 fl oz", "16 fl oz")] {
            _ = try await call("journal.quickLog", ["id": "water", "token": units, "amount": units == "metric" ? 250 : 237, "at": now], reader)
            let board = try await call("journal.quickBoard", ["lang": "en", "waterUnits": units, "at": now], reader)
            let water = (board["items"] as? [[String: Any]])?.first { $0["id"] as? String == "water" }
            XCTAssertEqual(water?["amount"] as? Double, cup)
            XCTAssertEqual(water?["detail"] as? String, detail)
            // The decimal mark is the reader's, so this Mac's language decides it.
            XCTAssertEqual((water?["tally"] as? String)?.replacingOccurrences(of: ",", with: "."), total)
        }
    }

    func testAMoodReplacesTheDaysMood() async throws {
        let reader = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Int(Date().timeIntervalSince1970)
        for (token, scale) in [("A", 2), ("B", 4)] {
            let out = try await call("journal.quickLog", ["id": "mood", "token": token, "scale": scale, "at": now], reader)
            XCTAssertEqual(out["logged"] as? Bool, true)
        }
        let mood = try await item("mood", at: now, reader)
        XCTAssertEqual(mood?["scale"] as? Int, 4)
        XCTAssertEqual((mood?["steps"] as? [[String: Any]])?.count, 5)
    }

    /// The plus sheet over the wire: the core's order, its names and the last weight.
    func testThePlusSheetPutsWhatIsDueFirst() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Int(Date().timeIntervalSince1970)
        let plain = try await call("journal.plusSheet", ["lang": "en", "at": now], reader)
        XCTAssertEqual((plain["due"] as? [Any])?.count, 0)
        XCTAssertEqual(plain["blocks"] as? [String], ["frequent", "weight", "quickLog"])
        XCTAssertEqual((plain["frequent"] as? [[String: Any]])?.compactMap { $0["id"] as? String }, ["startWorkout", "food", "drink", "journal"])
        XCTAssertNil(plain["lastKg"])

        let rows = [7, 14, 21].map { back -> BodyWeightRow in
            let at = Date(timeIntervalSince1970: TimeInterval(now)).addingTimeInterval(-Double(back) * 86_400)
            return BodyWeightRow(id: "\(back)", deviceId: WhoopStore.noopWeightSourceId, day: StoreReader.localDayKey(at),
                                 takenAt: Int(at.timeIntervalSince1970), weightKg: 80 + Double(back), source: "manual", note: nil, waterMark: nil)
        }
        _ = try await store.upsertBodyWeights(rows)
        let menu = try await call("journal.plusSheet", ["lang": "en", "at": now, "workoutRunning": true], reader)
        let due = menu["due"] as? [[String: Any]] ?? []
        XCTAssertEqual(due.compactMap { $0["block"] as? String }, ["workout", "weight"])
        XCTAssertEqual(due.last?["line"] as? String, "Last weigh-in 7 days ago")
        XCTAssertEqual(menu["blocks"] as? [String], ["frequent", "quickLog"])
        XCTAssertEqual(menu["lastKg"] as? Double, 87)
    }
}
