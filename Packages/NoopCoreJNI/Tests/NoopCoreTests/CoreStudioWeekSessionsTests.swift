import XCTest
@testable import NoopCore
import StrandCore
import StrandTraining
import WhoopStore

/// The followed Studio plan's sessions in the week lists ("This week's plan" on both platforms).
final class CoreStudioWeekSessionsTests: XCTestCase {
    func testTheOpenSessionsOfTheFollowedPlanStandInTheirDays() async throws {
        let store = try await WhoopStore.inMemory()
        let run = StudioSession(id: "r1", family: .running, effort: .easy, title: "Easy run", weekday: .wednesday,
                                minutes: 40, content: .endurance(StudioEndurance(
                                    steps: [StudioStep(id: "m", role: .steady, length: .seconds(2400))])))
        let lift = StudioSession(id: "s1", family: .strength, effort: .steady, title: "Full body A", weekday: .friday,
                                 minutes: 50, content: .strength(StudioStrength(exercises: [
                                     StudioExercise(id: "sq", exerciseId: "noop:squat",
                                                    sets: [StudioSet(repsMin: 5, rir: 2, weightKg: 100, tempo: "3-1-1-0")])])))
        let plan = StudioPlan(id: "P", title: "Spring", goals: StudioGoalStack([]),
                              availability: StudioAvailability(days: [.init(weekday: .monday, minutes: 60)]),
                              setup: StudioSetup(), startDay: "2026-12-07",
                              phases: [StudioPhase(id: "base", kind: .base, weeks: 6, template: [run, lift])], createdAt: 1)
        try await store.saveStudioPlan(plan)
        _ = try await StudioPlanSync.activate(store: store, planId: "P", today: "2026-12-09", now: 10)

        let week = await StudioWeekSessions.titles(store: store, from: "2026-12-07", to: "2026-12-13")
        XCTAssertEqual(week["2026-12-09"], ["Easy run"], "Wednesday's run")
        XCTAssertEqual(week["2026-12-11"], ["Full body A"], "Friday's lift")
        XCTAssertNil(week["2026-12-08"], "a day without a session has no entry")
        let none = await StudioWeekSessions.titles(store: store, from: "2026-12-14", to: "2026-12-13")
        XCTAssertTrue(none.isEmpty)
    }
}
