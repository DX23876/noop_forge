import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// The medication list through the operations Android calls.
final class CoreMedicationsTests: XCTestCase {
    private var store: WhoopStore!
    private let berlin = TimeZone(identifier: "Europe/Berlin")!

    override func setUp() async throws { store = try await WhoopStore.inMemory() }

    private func call(_ op: String, _ args: [String: Any], at now: Int) async throws -> Any {
        var args = args
        args["timeZone"] = "Europe/Berlin"
        args["now"] = now
        let out = await CoreMedications.run(op, args, store: store, reader: StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []))
        return try JSONSerialization.jsonObject(with: Data(out.utf8), options: .fragmentsAllowed)
    }
    private func dict(_ op: String, _ args: [String: Any], at now: Int) async throws -> [String: Any] {
        let value = try await call(op, args, at: now)
        return try XCTUnwrap(value as? [String: Any], "\(value)")
    }

    func testSaveAnswerAndTheOneReminderList() async throws {
        let day = "2026-12-28", now = try XCTUnwrap(WallClock.moment(day: day, minute: 420, timeZone: berlin))
        let saved = try await dict("medications.save", ["name": "Secretol", "times": [480, 1200], "note": "with water"], at: now)
        let id = try XCTUnwrap((saved["medication"] as? [String: Any])?["id"] as? String)
        let state = try await dict("medications.state", [:], at: now)
        XCTAssertEqual((state["doses"] as? [[String: Any]])?.map { $0["state"] as? String }, ["open", "open"])
        XCTAssertEqual((state["next"] as? [String: Any])?["at"] as? Int, now + 3600)

        let reminders = try await call("medications.reminders", ["days": 1], at: now)
        let list = try XCTUnwrap(reminders as? [[String: Any]])
        XCTAssertEqual(list.count, 4)
        for r in list {
            let words = "\(r["title"] ?? "") \(r["body"] ?? "")"
            XCTAssertFalse(words.contains("Secretol"), words)
            XCTAssertFalse(words.trimmingCharacters(in: .whitespaces).isEmpty)
        }

        let dose: [String: Any] = ["medicationId": id, "day": day, "minute": 480]
        let taken = try await dict("medications.answer", ["doses": [dose], "answer": "taken"], at: now + 60)
        XCTAssertEqual((taken["next"] as? [String: Any])?["minute"] as? Int, 1200)
        let answer = try await call("medications.days", ["count": 2], at: now + 60)
        let days = try XCTUnwrap(answer as? [[String: Any]])
        XCTAssertEqual(days.map { $0["day"] as? String }, [day, "2026-12-27"])
        XCTAssertEqual((days[0]["doses"] as? [[String: Any]])?.first?["state"] as? String, "taken")
        let reopened = try await dict("medications.answer", ["doses": [dose], "answer": "open"], at: now + 90)
        XCTAssertEqual((reopened["next"] as? [String: Any])?["minute"] as? Int, 480)

        let wrong = try await dict("medications.answer", ["doses": [["medicationId": id, "day": day, "minute": 5]], "answer": "taken"], at: now)
        XCTAssertEqual(wrong["error"] as? String, "notPlanned")
        // Changing one thing keeps the rest, null clears, and the morning taken does not take the evening along.
        func kept(_ out: [String: Any]) throws -> [String: Any] { try XCTUnwrap(out["medication"] as? [String: Any]) }
        _ = try await dict("medications.save", ["id": id, "endDay": "2027-01-31", "weekdays": [1, 2, 3], "remind": false], at: now)
        _ = try await dict("medications.answer", ["doses": [dose], "answer": "taken"], at: now + 120)
        let evening = try kept(try await dict("medications.save", ["id": id, "times": [1200], "remind": true], at: now + 5 * 3_600))
        XCTAssertEqual(evening["name"] as? String, "Secretol"); XCTAssertEqual(evening["note"] as? String, "with water")
        XCTAssertEqual(evening["endDay"] as? String, "2027-01-31"); XCTAssertEqual(evening["weekdays"] as? [Int], [1, 2, 3])
        let after = try await dict("medications.state", [:], at: now + 5 * 3_600)
        XCTAssertEqual((after["doses"] as? [[String: Any]])?.map { "\($0["minute"] ?? "") \($0["state"] ?? "")" }, ["480 taken", "1200 open"])
        XCTAssertEqual((after["next"] as? [String: Any])?["minute"] as? Int, 1200)
        let cleared = try kept(try await dict("medications.save", ["id": id, "note": NSNull(), "endDay": NSNull()], at: now + 5 * 3_600))
        XCTAssertNil(cleared["note"] as? String); XCTAssertNil(cleared["endDay"] as? String)

        let gone = try await dict("medications.delete", ["id": id], at: now)
        XCTAssertEqual(gone["ok"] as? Bool, true)
        let none = try await dict("medications.save", ["id": id, "name": "x", "times": [1]], at: now)
        XCTAssertEqual(none["error"] as? String, "notFound")
        XCTAssertEqual(none["text"] as? String, "This is not there anymore.")
    }
}
