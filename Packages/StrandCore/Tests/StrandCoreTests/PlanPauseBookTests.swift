import XCTest
@testable import StrandCore
import StrandTraining
import WhoopStore

final class PlanPauseBookTests: XCTestCase {
    /// Monday 2026-12-07.
    private let monday = "2026-12-07"
    private func day(_ n: Int) -> String { StudioDay.add(monday, n) }

    private func store() async throws -> WhoopStore {
        let store = try await WhoopStore.inMemory()
        func run(_ id: String, _ day: TrainingWeekday) -> StudioSession {
            StudioSession(id: id, family: .running, effort: .easy, title: id, weekday: day, minutes: 40, content: .endurance(StudioEndurance(steps: [StudioStep(id: "m", role: .steady, length: .seconds(2400))])))
        }
        let plan = StudioPlan(id: "P", title: "T", goals: StudioGoalStack([]), availability: StudioAvailability(days: [.init(weekday: .monday, minutes: 60)]), setup: StudioSetup(), startDay: monday,
                              phases: [StudioPhase(kind: .base, weeks: 8, template: [run("a", .tuesday), run("b", .friday)])], createdAt: 1)
        try await store.saveStudioPlan(plan)
        _ = try await StudioPlanSync.activate(store: store, planId: "P", today: monday, now: 10)
        return store
    }
    private func rows(_ s: WhoopStore, _ source: PlannedDay.Source = .studio) async throws -> [String] {
        try await s.plannedDays(from: "2026-01-01", to: "2027-12-31", source: source).map { "\(StudioDay.days(from: monday, to: $0.day)!) \($0.status.rawValue)" }
    }

    func testAPauseFromTheFirstDayOffToTheReturn() async throws {
        let s = try await store()
        let before = try await rows(s)
        XCTAssertEqual(before.prefix(4), ["1 planned", "4 planned", "8 planned", "11 planned"])
        // On Wednesday of the second week: ill since Monday, so Tuesday was not missed.
        let p = PlanPause(id: "x", reason: .ill, from: day(7))
        let shown = try await PlanPauseBook.preview(p, store: s, today: day(9), now: 20)
        XCTAssertEqual(shown.plan, .waits); XCTAssertEqual(shown.phase, .paused)
        let untouched = try await rows(s); XCTAssertEqual(untouched, before, "a preview writes nothing")
        try await PlanPauseBook.set(p, store: s, today: day(9), now: 21)
        let paused = try await rows(s); XCTAssertEqual(paused, ["1 planned", "4 planned"])
        do { try await PlanPauseBook.set(PlanPause(id: "y", reason: .other, from: day(12), back: day(13)), store: s, today: day(9), now: 22); XCTFail() } catch { XCTAssertEqual(error as? PlanPauseBook.Refusal, .alreadyPaused) }

        let back = try await PlanPauseBook.end(id: "x", store: s, today: day(14), now: 30)
        XCTAssertEqual(back?.next, day(15)); XCTAssertEqual(back?.daysAway, 7); XCTAssertEqual(back?.phase, .wayBack); XCTAssertEqual(back?.easyUntil, day(27))
        let after = try await rows(s); XCTAssertEqual(after.prefix(4), ["1 planned", "4 planned", "15 planned", "18 planned"])
        let read = await PlanPauseBook.read(s, today: day(27)); XCTAssertEqual(read?.phase, .wayBack)
        let later = await PlanPauseBook.read(s, today: day(28)); XCTAssertNil(later)
        try await PlanPauseBook.undo(id: "x", store: s, today: day(14), now: 31)
        let plan = try await s.activeStudioPlan()?.plan; XCTAssertNil(plan?.pauses); XCTAssertEqual(plan?.weekStart(2), day(14))
    }

    func testWhatIsFollowedAndWhatIsDone() async throws {
        let empty = try await WhoopStore.inMemory()
        let none = await StudioPlanSync.followed(store: empty, today: monday); XCTAssertFalse(none)
        let s = try await store()
        let followed = await StudioPlanSync.followed(store: s, today: monday); XCTAssertTrue(followed)
        let active = try await s.activeStudioPlan()?.plan, plan = try XCTUnwrap(active)
        let before = try await StudioPlanSync.doneSessions(store: s, plan: plan, around: day(1)); XCTAssertEqual(before, [])
        let all = try await s.plannedDays(from: monday, to: day(6), source: .studio)
        var row = try XCTUnwrap(all.first); row.status = .done
        try await s.upsertPlannedDays([row])
        let done = try await StudioPlanSync.doneSessions(store: s, plan: plan, around: day(1)); XCTAssertEqual(done, ["a"])
        let nextWeek = try await StudioPlanSync.doneSessions(store: s, plan: plan, around: day(8)); XCTAssertEqual(nextWeek, [])
    }

    func testFeverOrChestComplaints() async throws {
        let s = try await store()
        let state = try await PlanPauseBook.set(PlanPause(id: "x", reason: .ill, from: day(7), back: day(10), seeDoctor: true), store: s, today: day(7), now: 20)
        XCTAssertNil(state.pause.back, "no day to come back is named"); XCTAssertNil(PlanPauseText.wayBack(state)); XCTAssertTrue(state.ease.isEmpty)
        do { _ = try await PlanPauseBook.end(id: "x", store: s, today: day(9), now: 21); XCTFail() } catch { XCTAssertEqual(error as? PlanPauseBook.Refusal, .seeDoctor) }
        let back = try await PlanPauseBook.end(id: "x", cleared: true, store: s, today: day(9), now: 22)
        XCTAssertEqual(back?.ease, [.init(days: 3, rounds: 1)])
    }

    /// Fever stays a lock, whatever else is changed about the pause.
    func testTheDoctorsLockIsNotLiftedByAnotherChange() async throws {
        let s = try await store()
        try await PlanPauseBook.set(PlanPause(id: "x", reason: .ill, from: day(7), seeDoctor: true), store: s, today: day(7), now: 20)
        do { try await PlanPauseBook.set(PlanPause(id: "x", reason: .travelling, from: day(7), back: day(9)), store: s, today: day(8), now: 21); XCTFail() }
        catch { XCTAssertEqual(error as? PlanPauseBook.Refusal, .seeDoctor) }
        let moved = try await PlanPauseBook.set(PlanPause(id: "x", reason: .ill, from: day(6)), store: s, today: day(8), now: 22)
        XCTAssertTrue(moved.pause.seeDoctor); XCTAssertEqual(moved.pause.from, day(6))
        let back = try await PlanPauseBook.end(id: "x", cleared: true, store: s, today: day(9), now: 23)
        XCTAssertEqual(back?.pause.seeDoctor, false); XCTAssertEqual(back?.pause.back, day(9))
    }

    /// Entered afterwards: what was missed after the return was missed.
    func testAPauseEnteredLaterKeepsTheDaysMissedAfterIt() async throws {
        let s = try await store()
        try await PlanPauseBook.set(PlanPause(id: "x", reason: .travelling, from: day(1), back: day(3)), store: s, today: day(9), now: 20)
        let left = try await rows(s)
        XCTAssertFalse(left.contains { $0.hasPrefix("1 ") }); XCTAssertTrue(left.contains { $0.hasPrefix("4 ") }, "\(left)")
    }

    /// A knee and a plan of runs only: nothing is left, so the days are days off like any others.
    func testAnInjuryThatLeavesNoSessionIsTimeAway() async throws {
        let s = try await store()
        try await PlanPauseBook.set(PlanPause(id: "x", reason: .injured, from: day(7), back: day(14), parts: [.knee]), store: s, today: day(7), now: 20)
        let away = await PlanPauseBook.daysAway(store: s, from: day(0), through: day(20))
        XCTAssertEqual(away, Set((7..<14).map(day)))
    }

    func testTheRunPlanWaitsToo() async throws {
        let s = try await store()
        let ladder = LadderPlan(kind: .run, weekdays: [.monday, .wednesday, .friday], startedOn: monday)
        _ = await LadderPlanSync.sync(store: s, plan: ladder, today: monday, holdProgression: false, lightWeek: false)
        let before = try await rows(s, .runPlan); XCTAssertGreaterThan(before.count, 4)
        try await PlanPauseBook.set(PlanPause(id: "x", reason: .travelling, from: day(2), back: day(9)), store: s, today: day(1), now: 20)
        _ = await LadderPlanSync.sync(store: s, plan: ladder, today: day(1), holdProgression: false, lightWeek: false)
        let days = try await rows(s, .runPlan).compactMap { Int($0.split(separator: " ")[0]) }
        XCTAssertTrue(days.contains { $0 >= 9 }); XCTAssertFalse(days.contains { (2..<9).contains($0) })
        // A shoulder does not stop a runner.
        let shoulder = [PlanPause(id: "z", reason: .injured, from: day(0), parts: [.shoulder])]
        XCTAssertFalse(PlanPauseBook.holds(day(3), .runPlan, shoulder)); XCTAssertTrue(PlanPauseBook.daysAway(shoulder, from: day(0), through: day(9)).isEmpty)
    }

    func testDaysAwayAndTheLightWeek() {
        let p = [PlanPause(id: "a", reason: .other, from: day(0), back: day(3)), PlanPause(id: "b", reason: .ill, from: day(10), back: day(12)), PlanPause(id: "c", reason: .travelling, from: day(20))]
        XCTAssertEqual(PlanPauseBook.daysAway(p, from: day(2), through: day(21)), [day(2), day(10), day(11), day(20), day(21)])
        XCTAssertNil(PlanPauseBook.lightFrom(p, today: day(5)), "three days off need no easier days"); XCTAssertEqual(PlanPauseBook.lightFrom(p, today: day(12)), day(12))
        XCTAssertEqual(PlanPauseBook.current(p, today: day(11))?.id, "b"); XCTAssertEqual(PlanPauseBook.current(p, today: day(5))?.id, "b", "the next one")
    }

    func testARoutineOfThoseDaysIsNeitherOpenNorMissed() {
        let id = UUID(), routine = TrainingRoutine(id: id, title: "A", exercises: [], createdAt: 0, updatedAt: 0)
        let plan = TrainingPlan(routines: [routine], schedule: [.tuesday: [id]])
        let week = PlannedWeek.resolve(containing: monday, weekStart: .monday, plan: plan, entries: [], today: day(3), paused: [day(1)])
        XCTAssertTrue(week.days[1].items.isEmpty)
    }

    func testTheSparedAreas() {
        let stored = [BodyCare.Mark(part: .back, until: nil)]
        let m = PlanPauseBook.marks(PlanPause(id: "a", reason: .injured, from: day(0), parts: [.knee]), in: stored, today: day(0))
        XCTAssertEqual(Set(m.map(\.part)), [.back, .knee]); XCTAssertEqual(m.first { $0.part == .knee }?.ask, true)
        XCTAssertEqual(PlanPauseBook.marks(PlanPause(id: "a", reason: .ill, from: day(0), parts: [.knee]), in: stored, today: day(0)), stored)
    }
}
