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
        let out = await CoreMedications.run(op, args, store: store)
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
        let gone = try await dict("medications.delete", ["id": id], at: now)
        XCTAssertEqual(gone["ok"] as? Bool, true)
        let none = try await dict("medications.save", ["id": id, "name": "x", "times": [1]], at: now)
        XCTAssertEqual(none["error"] as? String, "notFound")
    }
}
