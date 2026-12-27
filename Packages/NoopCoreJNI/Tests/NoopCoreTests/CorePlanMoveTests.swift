import XCTest
@testable import NoopCore
import StrandCore
import StrandTraining
import WhoopStore

/// Moving a day of the plan through the bridge: what follows is shown, and what was shown is stored.
final class CorePlanMoveTests: XCTestCase {
    private func object(_ text: String) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text) }

    func testAStudioDay() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        func run(_ id: String, _ day: TrainingWeekday, _ effort: StudioEffort) -> StudioSession {
            StudioSession(id: id, family: .running, effort: effort, title: id, weekday: day, minutes: 40,
                          content: .endurance(StudioEndurance(steps: [StudioStep(id: "m", role: .steady, length: .seconds(2400), target: .effort(effort))])))
        }
        // Weeks that lie ahead, whatever day the test runs on.
        let today = WallClock.reading(Int(Date().timeIntervalSince1970), timeZone: .current).day
        let start = StudioDay.add(PlannedWeek.weekStart(containing: today, weekStart: .monday), 7)
        let plan = StudioPlan(id: "P", title: "T", goals: StudioGoalStack([StudioGoal(id: "g", kind: .endurance)]),
                              availability: StudioAvailability(days: TrainingWeekday.allCases.map { .init(weekday: $0, minutes: 60) }), setup: StudioSetup(), startDay: start,
                              phases: [StudioPhase(id: "b", kind: .base, weeks: 3, template: [run("a", .tuesday, .hard), run("b", .friday, .hard), run("c", .sunday, .easy)])], createdAt: 1)
        try await store.saveStudioPlan(plan)
        _ = try await StudioPlanSync.activate(store: store, planId: "P", today: today, now: 10)
        var args: [String: Any] = ["plan": try JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)), "from": StudioDay.add(start, 1), "to": StudioDay.add(start, 4)]
        let preview = try object(await CoreStudio.run("studio.plan.moveDayPreview", args, reader: reader))
        let options = try XCTUnwrap(preview["options"] as? [[String: Any]])
        XCTAssertEqual(options.map { $0["way"] as? String }, ["swap", "push", "join"])
        XCTAssertEqual(options[0]["nothingText"] as? String, "Fits well into the week.")
        XCTAssertEqual((options[1]["warnings"] as? [[String: Any]])?.first?["text"] as? String, "Two hard days follow each other.")
        _ = await CoreStudio.run("studio.load", [:], reader: reader)
        let head = try object(await CoreStudio.run("studio.plan.moveDays", ["from": StudioDay.add(start, 1)], reader: reader))
        XCTAssertNotNil(head["plan"], "without a plan it is the followed one"); XCTAssertEqual(head["canMove"] as? Bool, true); XCTAssertEqual(head["names"] as? String, "a")
        let days = try XCTUnwrap(head["days"] as? [[String: Any]])
        XCTAssertEqual(days.map { $0["day"] as? String }, (0..<7).map { StudioDay.add(start, $0) })
        XCTAssertEqual(days.map { $0["busy"] as? Bool }, [false, true, false, false, true, false, true])
        XCTAssertEqual(days.map { $0["open"] as? Bool }, [true, false, true, true, true, true, true], "the day itself is no place to go")
        args["way"] = "push"
        let saved = try object(await CoreStudio.run("studio.plan.moveDay", args, reader: reader))
        let stored = try JSONDecoder().decode(StudioPlan.self, from: JSONSerialization.data(withJSONObject: try XCTUnwrap(saved["plan"])))
        XCTAssertEqual(stored.datedWeek(0).map { "\($0.session.id) \($0.day)" }, ["a \(StudioDay.add(start, 4))", "b \(StudioDay.add(start, 5))", "c \(StudioDay.add(start, 6))"])
        XCTAssertEqual(stored.week(1).map(\.weekday), plan.week(1).map(\.weekday))
        args["to"] = StudioDay.add(start, 9)
        let far = try object(await CoreStudio.run("studio.plan.moveDay", args, reader: reader))
        XCTAssertEqual(far["refusal"] as? String, "otherWeek")
    }

    func testARunPlanDay() async throws {
        let store = try await WhoopStore.inMemory()
        func entry(_ id: String, _ day: String) -> PlannedDay {
            PlannedDay(id: id, day: day, source: .runPlan, intent: .easy, family: .running, title: "run-1", durationMin: 30, createdAt: 1, updatedAt: 1)
        }
        try await store.upsertPlannedDays([entry("a", "2026-12-15"), entry("b", "2026-12-17")])
        var args: [String: Any] = ["from": "2026-12-15", "to": "2026-12-17", "today": "2026-12-14", "now": 1_797_000_000, "timeZone": "UTC"]
        let preview = try object(await CorePlanMove.dated(args, save: false, store: store))
        XCTAssertEqual((preview["options"] as? [Any])?.count, 3)
        args["way"] = "swap"
        let saved = await CorePlanMove.dated(args, save: true, store: store)
        XCTAssertEqual(saved, #"{"ok":true}"#)
        let all = try await store.plannedDays(from: "2026-12-14", to: "2026-12-20", source: nil)
        XCTAssertEqual(all.map { "\($0.id) \($0.day) \($0.status.rawValue)" }, ["b 2026-12-15 moved", "a 2026-12-17 moved"])
        let refused = await CorePlanMove.dated(["from": "x"], save: false, store: store)
        XCTAssertEqual(refused, #"{"error":"args"}"#)
    }
}
