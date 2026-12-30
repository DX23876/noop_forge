import Foundation
import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// The goal editors around the weekly goals: an own daily goal, a goal for one week alone, the notes before a goal is
/// created and the start packs. Both phones store what these write.
@MainActor
final class CoreGoalActionsTests: XCTestCase {
    private func reader() async throws -> StoreReader {
        StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "my-whoop", registeredWhoopIds: [])
    }

    private func object(_ json: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    private func encoded(_ form: GoalActionForm) throws -> String {
        String(decoding: try JSONEncoder().encode(form), as: UTF8.self)
    }

    func testAnOwnDailyGoalIsStoredReadBackAndDeleted() async throws {
        let reader = try await reader()
        var form = GoalActionForm()
        form.kind = "workout"
        form.title = "Stretch"
        form.workout = "Yoga"
        form.minimumMinutes = 15
        form.daily = false
        form.weekdays = [6, 2]
        let saved = try object(await CoreGoalActionEditor.run("goals.action.save", args: ["form": try encoded(form)], reader: reader))
        XCTAssertEqual(saved["ok"] as? Bool, true)

        let stored = try await CoreGoalState.read(store: reader.store) { $0.actions.actions }
        let goal = try XCTUnwrap(stored.first)
        XCTAssertEqual(goal.title, "Stretch")
        let read = try object(await CoreGoalActionEditor.run("goals.action.edit", args: ["id": goal.id.uuidString], reader: reader))
        let back = try XCTUnwrap(read["form"] as? [String: Any])
        XCTAssertEqual(back["kind"] as? String, "workout")
        XCTAssertEqual(back["workout"] as? String, "Yoga")
        XCTAssertEqual(back["minimumMinutes"] as? Int, 15)
        XCTAssertEqual(back["weekdays"] as? [Int], [2, 6])

        let gone = try object(await CoreGoalActionEditor.run("goals.action.delete", args: ["id": goal.id.uuidString], reader: reader))
        XCTAssertEqual(gone["ok"] as? Bool, true)
        let left = try await CoreGoalState.read(store: reader.store) { $0.actions.actions.count }
        XCTAssertEqual(left, 0)
    }

    func testAGoalWithoutANameIsRefused() async throws {
        let reader = try await reader()
        let answer = try object(await CoreGoalActionEditor.run("goals.action.save", args: ["form": try encoded(GoalActionForm())], reader: reader))
        XCTAssertEqual(answer["ok"] as? Bool, false)
    }

    func testAGoalForOneWeekKeepsItsWeek() async throws {
        let reader = try await reader()
        let once = await CoreGoals.addPeriodGoal(store: reader.store, metric: "workouts", period: "week", target: 3, threshold: nil, once: true)
        XCTAssertTrue(once.ok)
        let start = try await CoreGoalState.read(store: reader.store) { $0.periods.goals.first?.oneOffPeriodStart }
        XCTAssertNotNil(start)
    }

    func testTheNotesNameAVolumeWellAboveTheUsual() async throws {
        let reader = try await reader()
        let high = try await CoreGoals.periodNotes(store: reader.store, metric: "trainingMinutes", period: "week", target: 200,
                                                   threshold: nil, sports: [], usual: 100)
        XCTAssertEqual(high.count, 1)
        let usual = try await CoreGoals.periodNotes(store: reader.store, metric: "trainingMinutes", period: "week", target: 105,
                                                    threshold: nil, sports: [], usual: 100)
        XCTAssertEqual(usual, [])
    }

    func testAStartPackAddsItsGoalAndTheChosenWeeklyGoals() async throws {
        let reader = try await reader()
        let settings = CoreGoals.Settings(profileSex: "male", lastSync: nil, agelessEnabled: false, dismissedWorkoutSpans: [])
        let packs = try await CoreLongTermGoals.packs(reader: reader, settings: settings, profileWeightKg: 80)
        XCTAssertEqual(packs.map(\.id), ["run", "strength", "lose"])
        let added = await CoreLongTermGoals.addPack(reader: reader, settings: settings, profileWeightKg: 80, id: "lose", extras: [0])
        XCTAssertTrue(added.ok)
        let state = try await CoreGoalState.read(store: reader.store) { ($0.goals.activeGoals.count, $0.periods.goals.count) }
        XCTAssertEqual(state.0, 1)
        XCTAssertEqual(state.1, 1)
        let again = await CoreLongTermGoals.addPack(reader: reader, settings: settings, profileWeightKg: 80, id: "lose", extras: [])
        XCTAssertEqual(again.error, "sameMeasure")
    }
}
