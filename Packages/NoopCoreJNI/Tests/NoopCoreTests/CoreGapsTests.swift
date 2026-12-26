import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore
@testable import StrandCore

/// Part C of round B through the operations Android calls: one card after a workout, one line during it, "No, thanks", past weather,
/// medicines of the journal.
@MainActor
final class CoreGapsTests: XCTestCase {
    private var store: WhoopStore!
    private var reader: StoreReader { StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []) }
    private let now = 1_797_768_000
    override func setUp() async throws { store = try await WhoopStore.inMemory() }
    private func object(_ text: String) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text) }
    private func args(_ a: [String: Any]) -> [String: Any] { ["now": now, "timeZone": "UTC"].merging(a) { $1 } }

    func testNoThanksIsKept() async throws {
        func call(_ op: String, _ a: [String: Any]) async throws -> [String: Any] { try object(await CoreOffers.run(op, args(a), store: store)) }
        _ = try await call("offers.answer", ["offer": "runWalk", "answer": "no"])
        let a = try await call("offers.read", ["offer": "runWalk"]); XCTAssertEqual(a["answer"] as? String, "no")
        _ = try await call("offers.answer", ["offer": "runWalk", "answer": "open"])
        let b = try await call("offers.read", ["offer": "runWalk"]); XCTAssertNil(b["answer"] as? String)
        let bad = try await call("offers.answer", ["offer": "runWalk", "answer": "perhaps"]); XCTAssertEqual(bad["error"] as? String, "args")
    }

    func testAMedicineOfTheJournalMovesIntoTheList() async throws {
        let entries = await JournalBook.entries(reader: reader, today: "2026-12-20", languageTag: "en")
        let id = try XCTUnwrap(entries.first { $0.category == "medication" }?.id)
        try await store.upsertJournalEvents((1...5).map { i in
            let day = WallClock.shift("2026-12-20", by: -i), ts = WallClock.moment(day: day, minute: 480, timeZone: TimeZone(identifier: "UTC")!)!
            return JournalEvent(id: "e\(i)", behaviourId: id, day: day, ts: ts, amount: 400, unit: "mg", createdTs: ts, updatedTs: ts)
        })
        func call(_ op: String, _ a: [String: Any] = [:]) async throws -> [String: Any] { try object(await CoreMedications.run(op, args(a), store: store, reader: reader)) }
        let j = try await call("medications.journal")
        XCTAssertEqual(j["offer"] as? Bool, true, "\(j)")
        let found = try XCTUnwrap(((j["items"] as? [[String: Any]])?.first)?["found"] as? [String: Any])
        XCTAssertEqual(found["minute"] as? Int, 480)
        let saved = try await call("medications.takeOver", ["behaviourId": id, "amount": 400, "unit": "mg", "name": "Mine", "times": [480], "startDay": "2026-12-20"])
        let medication = try XCTUnwrap((saved["medication"] as? [String: Any])?["id"] as? String, "\(saved)")
        let state = try await call("medications.state")
        XCTAssertEqual(state["inJournal"] as? [String], [id])
        // Added at noon, the 08:00 dose of today is not asked for; tomorrow's is.
        let tomorrow = ["now": now + 86_400] as [String: Any], dose: [String: Any] = ["medicationId": medication, "day": "2026-12-21", "minute": 480]
        _ = try await call("medications.answer", tomorrow.merging(["doses": [dose], "answer": "taken"]) { $1 })
        var marks = try await store.journalEvents(from: "2026-12-21", to: "2026-12-21")
        XCTAssertEqual(marks.map(\.behaviourId), [id]); XCTAssertEqual(marks.first?.amount, 400)
        _ = try await call("medications.answer", tomorrow.merging(["doses": [dose], "answer": "open"]) { $1 })
        marks = try await store.journalEvents(from: "2026-12-21", to: "2026-12-21")
        XCTAssertTrue(marks.isEmpty)
    }
}
