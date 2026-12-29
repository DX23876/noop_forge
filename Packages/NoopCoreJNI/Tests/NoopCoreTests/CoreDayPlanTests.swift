import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// What the wearer plans for a day, through the operations Android calls.
final class CoreDayPlanTests: XCTestCase {
    private var store: WhoopStore!
    private let berlin = TimeZone(identifier: "Europe/Berlin")!

    override func setUp() async throws { store = try await WhoopStore.inMemory() }

    private func call(_ op: String, _ args: [String: Any], at now: Int) async throws -> Any {
        var args = args
        args["timeZone"] = "Europe/Berlin"
        args["now"] = now
        let out = await CoreDayPlan.run(op, args, store: store)
        return try JSONSerialization.jsonObject(with: Data(out.utf8), options: .fragmentsAllowed)
    }
    private func dict(_ op: String, _ args: [String: Any], at now: Int) async throws -> [String: Any] {
        let value = try await call(op, args, at: now)
        return try XCTUnwrap(value as? [String: Any], "\(value)")
    }
    private func list(_ op: String, _ args: [String: Any], at now: Int) async throws -> [[String: Any]] {
        let value = try await call(op, args, at: now)
        return try XCTUnwrap(value as? [[String: Any]], "\(value)")
    }

    func testAPlanIsSavedReadRemindedTickedOffAndRemoved() async throws {
        let day = "2026-12-29", now = try XCTUnwrap(WallClock.moment(day: day, minute: 480, timeZone: berlin))
        let saved = try await dict("dayplan.save", ["title": " Swim ", "day": day, "minute": 600, "durationMin": 45, "weekdays": [], "remindBefore": 30], at: now)
        let id = try XCTUnwrap(saved["id"] as? String)
        let plan = try await dict("dayplan.get", ["id": id], at: now)
        XCTAssertEqual(plan["title"] as? String, "Swim")
        XCTAssertEqual(plan["minute"] as? Int, 600)
        XCTAssertEqual(plan["weekdays"] as? [Int], [])
        XCTAssertNil(plan["endDay"])

        // The keys Android reads.
        let reminders = try await list("dayplan.reminders", ["after": now], at: now)
        XCTAssertEqual(reminders.count, 1)
        XCTAssertEqual(reminders[0]["planId"] as? String, id)
        XCTAssertEqual(reminders[0]["day"] as? String, day)
        XCTAssertEqual(reminders[0]["repeats"] as? Bool, false)
        XCTAssertEqual(reminders[0]["at"] as? Int, now + 120 * 60)
        XCTAssertEqual(reminders[0]["remindAt"] as? Int, now + 90 * 60)

        _ = try await dict("dayplan.done", ["id": id, "day": day, "done": true], at: now)
        let afterwards = try await list("dayplan.reminders", ["after": now], at: now)
        XCTAssertTrue(afterwards.isEmpty, "what is done no longer reminds")

        _ = try await dict("dayplan.remove", ["id": id, "day": day, "onlyThisDay": false], at: now)
        let gone = try await dict("dayplan.get", ["id": id], at: now)
        XCTAssertEqual(gone["error"] as? String, "notFound")
    }

    func testARepeatingPlanComesUpOnceAndLosesOnlyTheDayTakenOut() async throws {
        let day = "2026-12-29", now = try XCTUnwrap(WallClock.moment(day: day, minute: 480, timeZone: berlin))
        let saved = try await dict("dayplan.save", ["title": "Walk", "day": day, "minute": 600, "weekdays": Array(1...7)], at: now)
        let id = try XCTUnwrap(saved["id"] as? String)
        var next = try await list("dayplan.upcoming", ["today": day], at: now)
        XCTAssertEqual(next.map { $0["day"] as? String }, ["2026-12-30"])
        _ = try await dict("dayplan.remove", ["id": id, "day": "2026-12-30", "onlyThisDay": true], at: now)
        next = try await list("dayplan.upcoming", ["today": day], at: now)
        XCTAssertEqual(next.map { $0["day"] as? String }, ["2026-12-31"])
    }

    func testWhatCannotBeSavedIsRefusedByName() async throws {
        let now = try XCTUnwrap(WallClock.moment(day: "2026-12-29", minute: 480, timeZone: berlin))
        let untitled = try await dict("dayplan.save", ["title": "  ", "day": "2026-12-29", "minute": 600], at: now)
        XCTAssertEqual(untitled["error"] as? String, "titleMissing")
        let missing = try await dict("dayplan.save", ["title": "Swim"], at: now)
        XCTAssertEqual(missing["error"] as? String, "args")
    }
}
