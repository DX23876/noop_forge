import XCTest
@testable import NoopCore
import StrandCore
import StrandTraining
import WhoopStore

@MainActor
final class CoreRunWalkTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any] = [:], _ reader: StoreReader) async throws -> [String: Any] {
        let text = await CoreStudio.run(op, args, reader: reader)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    private func reader() async throws -> StoreReader {
        let r = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
        _ = try await call("studio.load", [:], r)
        return r
    }

    private var todayWeekday: Int { StudioDay.weekday(StoreReader.localDayKey(Date()))!.rawValue }
    private var days: [Int] { [todayWeekday, (todayWeekday + 2 - 1) % 7 + 1, (todayWeekday + 4 - 1) % 7 + 1] }

    func testFromTheQuestionToTheFirstRunAndTheNext() async throws {
        let r = try await reader()
        let offer = try await call("studio.runWalk.offer", [:], r)
        XCTAssertEqual((offer["answers"] as? [[String: Any]])?.count, 5)
        XCTAssertEqual(offer["blocked"] as? Bool, false)
        XCTAssertEqual(offer["declined"] as? Bool, false)
        try await OfferAnswers.set(.no, for: .runWalk, store: r.store, now: 1)
        let declined = try await call("studio.runWalk.offer", [:], r)
        XCTAssertEqual(declined["declined"] as? Bool, true); XCTAssertNotNil(declined["answers"], "it can still be found and started")
        let none = try await call("studio.runWalk.state", [:], r)
        XCTAssertEqual(none["standing"] as? String, "none")

        let started = try await call("studio.runWalk.start", ["now": "walkThirty", "days": days], r)
        XCTAssertEqual(started["standing"] as? String, "running", "\(started)")
        XCTAssertEqual(started["step"] as? Int, 0)
        let session = try XCTUnwrap(started["today"] as? [String: Any], "\(started)")
        let week = try XCTUnwrap(started["week"] as? Int), id = try XCTUnwrap(session["id"] as? String)

        let done = try await call("studio.runWalk.finish", ["week": week, "sessionId": id, "seconds": 1_740, "finished": true, "answer": "managed"], r)
        XCTAssertEqual(done["outcome"] as? String, "managed")
        XCTAssertEqual(done["managed"] as? Int, 1)
        let again = try await call("studio.runWalk.finish", ["week": week, "sessionId": id, "seconds": 1_740, "finished": true, "answer": "again"], r)
        XCTAssertEqual(again["managed"] as? Int, 0, "the answer can be changed")
        XCTAssertEqual(again["done"] as? Int, 1)

        let nothing = try await call("studio.runWalk.ask", ["startTs": 5], r)
        XCTAssertNil(nothing["ask"], "a workout nobody knows asks nothing")

        let harder = try await call("studio.runWalk.change", ["change": "harder"], r)
        XCTAssertEqual(harder["step"] as? Int, 1)
        let plan = try await r.store.activeStudioPlan()?.plan
        XCTAssertEqual(plan?.runWalk?.anchors.count, 2)
        let breaks = try await call("studio.runWalk.breaks", [:], r)
        XCTAssertEqual(breaks["error"] as? String, "plan", "the programme walks already")
    }

    func testTheOlderRunningPlanHandsItsStepOver() async throws {
        let r = try await reader()
        let today = StoreReader.localDayKey(Date())
        let older = LadderPlan(kind: .run, weekdays: [.monday, .thursday], startedOn: today, startStep: 5)
        let offer = try await call("studio.runWalk.offer", ["runPlan": older.encoded()], r)
        XCTAssertEqual(offer["olderStep"] as? Int, 5)
        let started = try await call("studio.runWalk.start", ["days": days, "runPlan": older.encoded()], r)
        XCTAssertEqual(started["step"] as? Int, 5)
        XCTAssertEqual(started["endOlderPlan"] as? Bool, true)
    }

    func testBreaksInTheRunsOfAnotherPlan() async throws {
        let r = try await reader()
        let today = StoreReader.localDayKey(Date())
        let run = StudioSession(id: "long", family: .running, effort: .easy, title: "Long run", weekday: .sunday, minutes: 60,
                                content: .endurance(StudioEndurance(steps: [StudioStep(role: .steady, length: .seconds(3_600), target: .effort(.easy))])))
        let plan = StudioPlan(title: "x", goals: StudioGoalStack([StudioGoal(kind: .endurance, family: .running)]),
                              availability: StudioAvailability(days: [.init(weekday: .sunday, minutes: 90)]), setup: StudioSetup(),
                              startDay: today, phases: [StudioPhase(kind: .base, weeks: 3, template: [run])], createdAt: 1)
        _ = try await call("studio.activate", ["plan": try XCTUnwrap(CoreStudio.encode(plan))], r)
        let asked = try await call("studio.runWalk.breaks", [:], r)
        XCTAssertEqual(asked["hasRuns"] as? Bool, true)
        _ = try await call("studio.runWalk.breaks", ["choice": "nineOne"], r)
        let stored = try await r.store.activeStudioPlan()?.plan
        XCTAssertEqual(stored?.setup.walkBreaks, WalkBreaks.Choice.nineOne.breaks)
        let rows = try await r.store.plannedDays(source: .studio)
        XCTAssertTrue(rows.contains { $0.detail?.contains(StudioCue.walkBreak) == true }, "the days carry the breaks")
        _ = try await call("studio.runWalk.breaks", ["choice": NSNull()], r)
        let off = try await r.store.activeStudioPlan()?.plan
        XCTAssertNil(off?.setup.walkBreaks)
    }
}
