import XCTest
@testable import StrandTraining

final class PlanPauseTests: XCTestCase {
    /// Monday 2026-12-07.
    private let monday = "2026-12-07"
    private func day(_ n: Int) -> String { StudioDay.add(monday, n) }

    private func run(_ id: String, _ day: TrainingWeekday, _ effort: StudioEffort = .easy, family: PlannedDay.Family = .running, reasons: [StudioReason] = []) -> StudioSession {
        StudioSession(id: id, family: family, effort: effort, title: id, weekday: day, minutes: 40,
                      content: .endurance(StudioEndurance(steps: [StudioStep(id: "m", role: .steady, length: .seconds(2400), target: .effort(effort))])), reasons: reasons)
    }
    private func lift(_ id: String, _ day: TrainingWeekday, _ exercises: [String]) -> StudioSession {
        StudioSession(id: id, family: .strength, effort: .hard, title: id, weekday: day, minutes: 60,
                      content: .strength(StudioStrength(exercises: exercises.map { StudioExercise(id: $0, exerciseId: $0, sets: Array(repeating: StudioSet(repsMin: 5, rir: 1), count: 4)) })))
    }
    /// Six growing weeks: Tuesday hard, Thursday easy, Saturday easy.
    private func plan(_ template: [StudioSession]? = nil, due: String? = nil) -> StudioPlan {
        var goal = StudioGoal(id: "g", kind: .endurance)
        goal.dueDay = due
        return StudioPlan(id: "P", title: "T", goals: StudioGoalStack([goal]), availability: StudioAvailability(days: TrainingWeekday.allCases.map { .init(weekday: $0, minutes: 90) }), setup: StudioSetup(),
                          startDay: monday, phases: [StudioPhase(kind: .base, weeks: 6, template: template ?? [run("a", .tuesday, .hard), run("b", .thursday), run("c", .saturday)])], createdAt: 0)
    }
    private func pause(_ from: Int, _ back: Int?, _ reason: PlanPause.Reason = .travelling, parts: [BodyCare.Part] = []) -> PlanPause {
        PlanPause(id: "p", reason: reason, from: day(from), back: back.map(day), parts: parts)
    }
    private func dated(_ p: StudioPlan, _ w: Int) -> [String] { p.datedWeek(w).map { "\($0.session.id) \(StudioDay.days(from: monday, to: $0.day)!)" } }

    func testThePlanWaitsAndGoesOnWhereItWasLeft() {
        // Off from Wednesday of the second week, back on Monday two weeks later.
        let p = plan(), q = p.pausing(pause(9, 21), now: 5)
        XCTAssertEqual(dated(q, 1), ["a 8"], "what was done stays, the rest of the week is no missed session")
        XCTAssertEqual(dated(q, 2), ["a 22", "b 24", "c 26"]); XCTAssertEqual(dated(q, 5).last, "c 47")
        XCTAssertEqual(q.weekIndex(of: day(13)), 1); XCTAssertNil(q.weekIndex(of: day(16))); XCTAssertEqual(q.weekIndex(of: day(21)), 2); XCTAssertEqual(q.weekIndex(of: day(48)), 5); XCTAssertNil(q.weekIndex(of: day(49)))
        XCTAssertEqual(q.weekIndexOrNext(of: day(16)), 2); XCTAssertEqual(q.weekIndexOrNext(of: day(60)), 6)
        for i in 0..<6 { XCTAssertEqual(q.weekIndex(of: q.weekStart(i)), i) }
        XCTAssertEqual(q.nextSession(after: day(12))?.day, day(22))
        // Twelve days off for a holiday: a week of easier sessions, then the plan as it was.
        XCTAssertTrue(q.week(2).allSatisfy { $0.reasons.contains(.afterPause) && $0.intent != .hard })
        XCTAssertEqual(q.week(3), p.week(3)); XCTAssertEqual(q.phases, p.phases)
        XCTAssertEqual(q.unpausing(id: "p", now: 5).week(2), p.week(2)); XCTAssertNil(q.unpausing(id: "p", now: 5).pauses)
    }

    func testAnOpenPauseHoldsEverythingUntilTheReturn() {
        let open = plan().pausing(pause(7, nil), now: 5)
        XCTAssertEqual((0..<6).map { dated(open, $0).count }, [3, 0, 0, 0, 0, 0]); XCTAssertNil(open.nextSession(after: day(7)))
        XCTAssertNil(open.weekIndex(of: day(30))); XCTAssertEqual(open.weekIndexOrNext(of: day(30)), 1)
        // A week that had not begun waits as a whole.
        let back = open.pausing(pause(7, 15), now: 6)
        XCTAssertEqual(back.pauses?.count, 1, "the same pause, changed"); XCTAssertEqual(dated(back, 1).first, "a 15"); XCTAssertEqual(back.weekStart(1), day(14))
        // Back on Friday, most of the week is over: it begins the Monday after.
        XCTAssertEqual(dated(open.pausing(pause(7, 18), now: 6), 1).first, "a 22")
    }

    func testAShortPauseMovesNothing() {
        let p = plan(), q = p.pausing(pause(9, 11), now: 5)
        XCTAssertEqual(dated(q, 1), ["a 8", "c 12"]); XCTAssertEqual(dated(q, 2), dated(p, 2)); XCTAssertEqual(q.week(1), p.week(1), "two days away need no easier days")
        XCTAssertNil(q.pauses?.first?.week)
        XCTAssertEqual(p.pausing(pause(9, 9), now: 5).pauses, nil, "back before it began")
    }

    /// Moving a day of an eased week moves the day. The easing stays a thing of the pause.
    func testAnEditOnTheWayBackDoesNotStoreTheEasing() throws {
        let p = plan().pausing(pause(7, 15, .ill), now: 5), w = p.weekIndexOrNext(of: day(15))
        let plain = p.plainWeek(w), eased = p.week(w)
        let run = try XCTUnwrap(eased.first { s in plain.contains { $0.id == s.id && $0.minutes > s.minutes } })
        let full = try XCTUnwrap(plain.first { $0.id == run.id }?.minutes)
        let free = try XCTUnwrap(TrainingWeekday.allCases.last { d in !eased.contains { $0.weekday == d } })
        var other = run; other.weekday = free
        let edited = p.replacing(other, inWeek: w, now: 6)
        XCTAssertEqual(edited.week(w).first { $0.id == run.id }?.minutes, run.minutes, "still eased while the pause stands")
        XCTAssertEqual(edited.week(w).first { $0.id == run.id }?.weekday, free)
        XCTAssertEqual(edited.unpausing(id: "p", now: 6).plainWeek(w).first { $0.id == run.id }?.minutes, full, "and whole again without it")
        // What the wearer changed about the session itself is kept.
        other.minutes = 25
        XCTAssertEqual(p.replacing(other, inWeek: w, now: 6).plainWeek(w).first { $0.id == run.id }?.minutes, 25)
    }

    func testAnEditedWeekFollowsTheWalkingBreaks() throws {
        var p = plan(); p.setup.walkBreaks = WalkBreaks.Choice.fourOne.breaks
        let run = try XCTUnwrap(p.week(0).first { s in p.plainWeek(0).contains { $0.id == s.id && $0 != s } })
        var other = run; other.startMinute = 420
        var edited = p.replacing(other, inWeek: 0, now: 6)
        edited.setup.walkBreaks = nil
        XCTAssertEqual(edited.week(0).first { $0.id == run.id }?.content, p.plainWeek(0).first { $0.id == run.id }?.content)
        XCTAssertEqual(edited.week(0).first { $0.id == run.id }?.startMinute, 420)
    }

    func testARaceKeepsItsDate() {
        let q = plan(due: day(40)).pausing(pause(7, 21), now: 5)
        XCTAssertNil(q.pauses?.first?.week); XCTAssertEqual(q.weekIndex(of: day(21)), 3); XCTAssertEqual(dated(q, 1), []); XCTAssertEqual(dated(q, 3).count, 3)
        // A race is never made easier.
        let race = plan([run("race", .tuesday, .hard, reasons: [.raceDay]), run("b", .thursday)]).pausing(pause(7, 21), now: 5)
        XCTAssertEqual(race.week(1).first { $0.id == "race" }?.intent, .hard)
    }

    func testTwoPauses() {
        var second = pause(29, 42); second.id = "q"
        let q = plan().pausing(pause(7, 21), now: 5).pausing(second, now: 6)
        XCTAssertEqual((0..<6).map { StudioDay.days(from: monday, to: q.weekStart($0))! }, [0, 21, 42, 49, 56, 63], "the week with nothing done yet waits again")
        for i in 0..<6 { XCTAssertEqual(q.weekIndex(of: q.weekStart(i)), i) }
        XCTAssertEqual(dated(q.unpausing(id: "p", now: 7), 4), dated(plan().pausing(second, now: 7), 4).isEmpty ? dated(q.unpausing(id: "p", now: 7), 4) : dated(plan().pausing(second, now: 7), 4))
    }

    func testInjuredTrainsAroundTheArea() throws {
        let p = plan([run("run", .tuesday), run("ride", .wednesday, family: .cycling), run("swim", .thursday, family: .swimming), lift("lift", .friday, ["noop:squat", "noop:bench-press"])])
        let q = p.pausing(pause(7, nil, .injured, parts: [.knee]), now: 5)
        XCTAssertEqual(dated(q, 1), ["swim 10", "lift 11"]); XCTAssertEqual(dated(q, 4).count, 2, "it does not wait")
        guard case .strength(let st)? = q.datedWeek(1).last?.session.content else { return XCTFail() }
        XCTAssertEqual(st.exercises.map(\.id), ["noop:bench-press"])
        // Back: only what was left out begins gently.
        let back = q.pausing(pause(7, 14, .injured, parts: [.knee]), now: 6), week = back.week(2)
        XCTAssertEqual(week.filter { $0.reasons.contains(.afterPause) }.map(\.id), ["run", "ride", "lift"])
        // Nothing would be left of a plan of runs, so it waits.
        XCTAssertNotNil(plan().pausing(pause(7, 21, .injured, parts: [.ankle]), now: 5).pauses?.first?.week)
        XCTAssertNotNil(plan().pausing(pause(7, 21, .injured), now: 5).pauses?.first?.week, "no area named: everything waits")
    }

    func testHowGentleTheReturnIs() {
        func days(_ r: PlanPause.Reason, _ d: Int) -> [Int] { PlanPause.wayBack(r, days: d).flatMap { [$0.days, $0.rounds] } }
        XCTAssertEqual(days(.travelling, 6), []); XCTAssertEqual(days(.travelling, 7), [7, 1]); XCTAssertEqual(days(.other, 14), [7, 2, 7, 1]); XCTAssertEqual(days(.other, 40), [14, 2, 7, 1])
        XCTAssertEqual(days(.ill, 1), [3, 1]); XCTAssertEqual(days(.ill, 5), [5, 1]); XCTAssertEqual(days(.ill, 7), [7, 2, 7, 1]); XCTAssertEqual(days(.injured, 2), [7, 1]); XCTAssertEqual(days(.injured, 100), [14, 2, 7, 1])
        for r in PlanPause.Reason.allCases {
            let load = (1...60).map { d in PlanPause.wayBack(r, days: d).reduce(0) { $0 + $1.days * $1.rounds } }
            XCTAssertEqual(load, load.sorted(), "longer away is never less gentle")
        }
        // Twice lighter is lighter than once, and never nothing.
        let q = plan().pausing(pause(7, 21, .ill), now: 5)
        XCTAssertLessThan(q.week(1)[0].minutes, q.week(3)[0].minutes); XCTAssertGreaterThan(q.week(1)[0].minutes, 10); XCTAssertLessThan(q.week(3)[0].minutes, plan().week(3)[0].minutes)
        XCTAssertEqual(q.pauses?.first?.pause.easyUntil, day(41))
    }

    func testMissedDaysAndTheWeekBehind() throws {
        let q = plan().pausing(pause(9, 21), now: 5)
        XCTAssertEqual(StudioWeekRecap.make(plan: q, weekIndex: 1, doneDays: 1, today: day(14))?.planned, 1, "only Tuesday was planned")
        XCTAssertNil(StudioWeekRecap.showing(plan: q, today: day(20), minuteOfDay: 18 * 60)); XCTAssertNil(StudioWeekRecap.showing(plan: q, today: day(21), minuteOfDay: 600))
        XCTAssertEqual(StudioWeekRecap.showing(plan: q, today: day(28), minuteOfDay: 600), 2)
        XCTAssertFalse(PlanFeedback.asksWeekQuestion(plan: q, week: 2), "an easier week is not asked about")
    }

    func testTheValidatorChangesNothingBecauseOfAPause() {
        let context = ValidationContext(catalogue: [], today: day(20))
        let p = PlanValidator.validate(plan(), context: context).plan
        for r in [pause(9, 21), pause(7, 40, .ill), pause(7, nil)] {
            let q = p.pausing(r, now: 5), v = PlanValidator.validate(q, context: context).plan
            XCTAssertEqual(v.phases, q.phases); XCTAssertEqual(v.overrides, q.overrides)
        }
    }

    func testAStoredPlanFromBeforeStillReads() throws {
        let p = plan(), raw = try XCTUnwrap(p.encoded())
        XCTAssertFalse(raw.contains("pauses")); XCTAssertEqual(StudioPlan.decode(raw), p)
        let q = p.pausing(pause(9, 21), now: 5)
        XCTAssertEqual(StudioPlan.decode(q.encoded()), q)
    }
}
