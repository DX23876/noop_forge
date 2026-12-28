import XCTest
import WhoopStore
@testable import NoopCore

final class CoreUserInputsTests: XCTestCase {
    func testWireRowsPreserveNullsZeroAndNativeImportedSeparation() async throws {
        let store = try await WhoopStore.inMemory()
        let adopted = await CoreUserInputs.run("input.adopt", json: #"{"journal":[{"deviceId":"noop-journal","day":"2026-10-27","question":"Water?\n","answeredYes":false,"notes":"Keep","numericValue":0}],"hydration":[{"day":"2026-10-27","key":"hydration","value":200},{"day":"2026-10-27","key":"hydrationImported","value":500}]}"#, store: store)
        XCTAssertEqual(adopted, #"{"ok":true}"#)
        let cleared = await CoreUserInputs.run("input.journalDelete", json: #"{"source":"noop-journal","day":"2026-10-27","question":"Water?\n"}"#, store: store)
        XCTAssertEqual(cleared, #"{"ok":true}"#)
        _ = await CoreUserInputs.run("input.waterWrite", json: #"{"rows":[{"day":"2026-10-27","key":"hydrationImported","value":0}]}"#, store: store)
        let manual = try await store.metricSeries(deviceId: "hydration", key: "hydration", from: "2026-10-27", to: "2026-10-27")
        let imported = try await store.metricSeries(deviceId: "hydration", key: "hydrationImported", from: "2026-10-27", to: "2026-10-27")
        XCTAssertEqual(manual.first?.value, 200)
        XCTAssertEqual(imported.first?.value, 0)
        let json = await CoreUserInputs.run("input.journalRead", json: #"{"source":"noop-journal","from":"2026-10-27","to":"2026-10-27"}"#, store: store)
        XCTAssertEqual(json, "[]")
    }

    func testInvalidReplacementDoesNotClearTheExistingRange() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.upsertJournal([.init(day: "2026-10-27", question: "Kept", answeredYes: true,
                                                notes: nil)], deviceId: "my-whoop")
        let result = await CoreUserInputs.run("input.journalReplace", json: #"{"source":"my-whoop","from":"2026-10-27","to":"2026-10-27","rows":[{"day":"2026-10-28","question":"Outside","answeredYes":true}]}"#, store: store)
        XCTAssertTrue(result.contains("error"))
        let rows = try await store.journalEntries(deviceId: "my-whoop", from: "2026-10-27", to: "2026-10-28")
        XCTAssertEqual(rows.map(\.question), ["Kept"])
    }

    /// One drink added, corrected and taken back: the list and the day's water move together, and water that has no
    /// single drinks (logged before the list existed) stays in the day.
    func testSingleDrinksMoveTheDayByTheirDifference() async throws {
        let store = try await WhoopStore.inMemory()
        let day = "2026-10-27"
        _ = try await store.upsertMetricSeries([.init(day: day, key: "hydration", value: 400)], deviceId: "hydration")
        func run(_ change: [String: Any], _ entries: String) async throws -> (entries: String, drinks: [[String: Any]]) {
            var args = change
            args["day"] = day; args["entries"] = entries
            let json = String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self)
            let out = await CoreUserInputs.run("input.drinks", json: json, store: store)
            let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
            return (try XCTUnwrap(object["entries"] as? String, out), try XCTUnwrap(object["drinks"] as? [[String: Any]], out))
        }
        func total() async throws -> Double? {
            try await store.metricSeries(deviceId: "hydration", key: "hydration", from: day, to: day).first?.value
        }
        let added = try await run(["action": "add", "ml": 250, "at": 1_793_000_000], "")
        var sum = try await total()
        XCTAssertEqual(sum, 650)
        XCTAssertEqual(added.drinks.first?["at"] as? Int, 1_793_000_000)
        let id = try XCTUnwrap(added.drinks.first?["id"] as? String)
        let changed = try await run(["action": "update", "id": id, "ml": 500], added.entries)
        sum = try await total()
        XCTAssertEqual(sum, 900)
        XCTAssertEqual(changed.drinks.first?["ml"] as? Int, 500)
        let read = try await run([:], changed.entries)
        XCTAssertEqual(read.drinks.count, 1)
        let removed = try await run(["action": "remove", "id": id], changed.entries)
        sum = try await total()
        XCTAssertEqual(sum, 400)
        XCTAssertEqual(removed.entries, "")
        _ = try await run(["action": "clear"], "")
        sum = try await total()
        XCTAssertEqual(sum, 0)
        // A widget's drink is counted already: it joins the list once and the day does not move.
        let tapped = UUID().uuidString
        let listed = try await run(["action": "list", "id": tapped, "ml": 250, "at": 1_793_000_000], "")
        XCTAssertEqual(listed.drinks.first?["id"] as? String, tapped)
        let twice = try await run(["action": "list", "id": tapped, "ml": 250, "at": 1_793_000_000], listed.entries)
        XCTAssertEqual(twice.drinks.count, 1)
        sum = try await total()
        XCTAssertEqual(sum, 0)
        // The demo account's drinks: a list for the water it wrote itself, so the day does not move, and only once.
        let demo = try await run(["action": "demo"], "")
        XCTAssertGreaterThan(demo.drinks.count, 1)
        let again = try await run(["action": "demo"], demo.entries)
        XCTAssertEqual(again.drinks.count, demo.drinks.count)
        sum = try await total()
        XCTAssertEqual(sum, 0)
    }
}
