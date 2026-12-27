import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// The sober counter through the operations Android calls.
final class CoreSoberTests: XCTestCase {
    private var store: WhoopStore!
    private let day = 86_400
    private let start = 1_780_000_000

    override func setUp() async throws { store = try await WhoopStore.inMemory() }

    private func call(_ op: String, _ args: [String: Any]) async throws -> Any {
        var args = args
        args["timeZone"] = args["timeZone"] ?? "Europe/Berlin"
        let out = await CoreSober.run(op, args, store: store, reader: StoreReader(store: store, activeDeviceId: "my-whoop",
                                                                                 registeredWhoopIds: []))
        return try JSONSerialization.jsonObject(with: Data(out.utf8), options: .fragmentsAllowed)
    }
    private func dict(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
        let value = try await call(op, args)
        return try XCTUnwrap(value as? [String: Any], "\(value)")
    }

    func testTheWholeWayOfOneCounter() async throws {
        let choices = try await dict("sober.choices", [:])
        let kinds = try XCTUnwrap(choices["kinds"] as? [[String: Any]])
        XCTAssertEqual(kinds.map { $0["id"] as? String }, ["alcohol", "nicotine", "cannabis", "caffeine", "sugar", "custom"])
        let notice = try XCTUnwrap(kinds[0]["notice"] as? [String: Any])
        XCTAssertTrue(((notice["sources"] as? [[String: Any]])?.first?["url"] as? String)?.hasPrefix("https://www.nhs.uk/") ?? false)

        XCTAssertNotNil(kinds[5]["notice"] as? [String: Any], "a name of one's own can be a medicine")
        let own = try await dict("sober.start", ["kind": "custom", "customName": "Diazepam", "now": start])
        XCTAssertEqual(own["error"] as? String, "noticeDue")
        let refused = try await dict("sober.start", ["kind": "alcohol", "now": start])
        XCTAssertEqual(refused["error"] as? String, "noticeDue")
        let empty = try await call("sober.state", ["now": start])
        XCTAssertEqual((empty as? [Any])?.count, 0, "a refused start writes nothing")

        let begun = try await dict("sober.start", ["kind": "alcohol", "noticeConfirmed": true, "moneyPerWeek": 21, "currency": "EUR",
                                                   "now": start])
        let counter = try XCTUnwrap(begun["counter"] as? [String: Any])
        let id = try XCTUnwrap((counter["status"] as? [String: Any])?["id"] as? String)
        XCTAssertEqual(counter["title"] as? String, "Without alcohol")

        let urge = try await dict("sober.urge", ["id": id, "now": start + day, "strength": 4, "trigger": "stress"])
        XCTAssertEqual(urge["ok"] as? Bool, true)
        let slip = try await dict("sober.relapse", ["id": id, "now": start + 10 * day, "trigger": "Birthday"])
        XCTAssertEqual(slip["text"] as? String, "Noted. Your 10 days without it stay yours, and the counter goes on from here.")
        XCTAssertNotNil(slip["notice"])

        let detail = try await dict("sober.detail", ["id": id, "now": start + 12 * day])
        let status = try XCTUnwrap((detail["counter"] as? [String: Any])?["status"] as? [String: Any])
        XCTAssertEqual(status["days"] as? Int, 2)
        XCTAssertEqual(status["longestDays"] as? Int, 10)
        XCTAssertEqual(((status["saved"] as? [String: Any])?["money"] as? Double) ?? 0, 36, accuracy: 0.01)
        let entries = try XCTUnwrap(detail["entries"] as? [[String: Any]])
        XCTAssertEqual(entries.map { $0["triggerText"] as? String }, ["Birthday", "Stress"])
        XCTAssertEqual((detail["nights"] as? [[String: Any]])?.count, 3)
        // What the page draws comes finished: the figure, the way, how strong, how long each stretch was.
        let shown = try XCTUnwrap(detail["counter"] as? [String: Any])
        XCTAssertEqual(shown["countedText"] as? String, "2 days")
        XCTAssertEqual(shown["longestText"] as? String, "10 days")
        XCTAssertEqual((shown["path"] as? [[String: Any]])?.isEmpty, false)
        XCTAssertEqual((shown["habit"] as? [String: Any])?["moneyPerWeek"] as? Double, 21)
        XCTAssertEqual(entries.compactMap { $0["strengthText"] as? String }, ["Strong"])
        XCTAssertEqual((detail["stretches"] as? [[String: Any]])?.map { $0["text"] as? String }, ["2 days", "10 days"])
        XCTAssertEqual((choices["strengths"] as? [String])?.count, 5)
        XCTAssertEqual((detail["patterns"] as? [String: Any])?["missingText"] as? String, "3 more entries until something can repeat.")

        let undone = try await dict("sober.undoRelapse", ["id": id, "now": start + 12 * day])
        XCTAssertEqual(((undone["counter"] as? [String: Any])?["status"] as? [String: Any])?["days"] as? Int, 12)

        // Without the flag the words outside the app are the locked ones.
        let locked = try await dict("sober.outside", ["id": id, "now": start + 12 * day])
        XCTAssertEqual(locked["title"] as? String, "Your counter")
        let lockedTile = try await dict("sober.tile", ["now": start + 12 * day])
        XCTAssertEqual(lockedTile["title"] as? String, "Your counter")
        XCTAssertNil((lockedTile["rows"] as? [[String: Any]])?.first?["name"])
        let tile = try await dict("sober.tile", ["now": start + 12 * day, "privacyLock": false])
        XCTAssertNil(tile["title"])
        XCTAssertEqual((tile["rows"] as? [[String: Any]])?.first?["figure"] as? String, "12 days")
        let open = try await dict("sober.outside", ["id": id, "now": start + 12 * day, "privacyLock": false, "milestone": "days.7"])
        XCTAssertEqual(open["title"] as? String, "Without alcohol")
        XCTAssertEqual(open["body"] as? String, "7 days")

        let edited = try await dict("sober.edit", ["id": id, "now": start, "minutesPerWeek": 30])
        let saved = ((edited["counter"] as? [String: Any])?["status"] as? [String: Any])?["saved"] as? [String: Any]
        XCTAssertEqual(saved?["currency"] as? String, "EUR", "what is not named stays")
        _ = try await dict("sober.end", ["id": id, "now": start + 13 * day])
        let newer = try await dict("sober.start", ["kind": "alcohol", "noticeConfirmed": true, "now": start + 14 * day])
        XCTAssertNotNil(newer["counter"])
        let both = try await dict("sober.resume", ["id": id, "stayedWithout": true, "now": start + 15 * day])
        XCTAssertEqual(both["error"] as? String, "alreadyThere")
        let gone = try await dict("sober.delete", ["id": id])
        XCTAssertEqual(gone["ok"] as? Bool, true)
        let missing = try await dict("sober.detail", ["id": id])
        XCTAssertEqual(missing["error"] as? String, "notFound")
    }

    func testCallsThatCannotWorkSayWhy() async throws {
        for (op, args, error) in [("sober.nope", [:], "unknownOp"), ("sober.start", ["kind": "tea"], "args"), ("sober.pause", [:], "args"),
                                  ("sober.start", ["kind": "nicotine", "goal": "less"], "goalNotOffered")] as [(String, [String: Any], String)] {
            let answer = try await dict(op, args)
            XCTAssertEqual(answer["error"] as? String, error, op)
            if error == "goalNotOffered" { XCTAssertEqual(answer["text"] as? String, "This counter does not count that.") }
        }
    }
}
