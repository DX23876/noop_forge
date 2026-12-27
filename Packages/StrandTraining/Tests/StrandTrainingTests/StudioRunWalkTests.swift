import XCTest
@testable import StrandTraining

final class StudioRunWalkTests: XCTestCase {
    private let monday = "2026-11-30"

    private func plan(_ now: StudioRunWalk.Now = .walkThirty) -> StudioPlan {
        StudioRunWalk.plan(startStep: now.step, days: [.monday, .wednesday, .saturday], startDay: monday, today: monday,
                           title: "Up to 5 km", now: 1)
    }

    /// Lives through the plan: every open day up to `until` is answered by `answer` in order.
    private func live(_ start: StudioPlan, until: String, answer: (Int) -> LadderProgress.Outcome?) -> (StudioPlan, [PlannedDay]) {
        var plan = start, rows: [PlannedDay] = [], day = plan.startDay, n = 0
        while day <= until {
            plan = StudioRunWalk.advanced(plan, rows: rows, today: day, now: 2)
            if let week = plan.weekIndex(of: day) {
                for (d, s) in plan.datedWeek(week) where d == day {
                    guard var row = StudioMaterialize.row(for: s, day: d, planId: plan.id, week: week, now: 2) else { continue }
                    if let outcome = answer(n) { row.status = .done; row.completionEvidence = outcome.evidence; rows.append(row) }
                    n += 1
                }
            }
            day = StudioDay.add(day, 1)
        }
        return (StudioRunWalk.advanced(plan, rows: rows, today: until, now: 2), rows)
    }

    private func runShare(_ s: StudioSession) -> Int {
        guard case .endurance(let e) = s.content else { return 0 }
        return e.flattened.filter { $0.cue == StudioCue.easyRun }.reduce(0) {
            if case .seconds(let n) = $1.length { return $0 + n }
            return $0
        }
    }

    func testTheStepsBecomeSessionsThePlayerUnderstands() throws {
        for step in StudioRunWalk.ladder {
            let s = StudioRunWalk.session(step, id: "x", weekday: .monday)
            let script = GuidedScript.make(session: s, profile: nil)
            XCTAssertEqual(script.first?.role, .warmup, step.id)
            XCTAssertEqual(script.last?.startCue, .done)
            if step.id != "run-5k" { XCTAssertEqual(Double(GuidedScript.duration(of: script).seconds), Double(step.minutes * 60), accuracy: 30, step.id) }
            XCTAssertEqual(StudioSessionTitle.match(s), .easy)
        }
        let first = GuidedScript.make(session: StudioRunWalk.session(StudioRunWalk.ladder[0], id: "x", weekday: .monday), profile: nil)
        XCTAssertEqual(first.filter { $0.role == .work }.count, 8)
        XCTAssertEqual(first[1].haptic, .long)
        XCTAssertEqual(first[2].haptic, .double, "a walking break feels different on the wrist")
        XCTAssertEqual(first.filter { $0.startCue == .lastOne }.count, 1)
    }

    func testTheLadderGrowsWithoutAJump() {
        let ladder = StudioRunWalk.ladder
        XCTAssertEqual(Array(ladder.prefix(LadderCatalog.runWalk.count)), LadderCatalog.runWalk, "the one ladder, carried on")
        var longest = Double(ladder[0].minutes)
        for step in ladder.dropFirst() {
            XCTAssertLessThanOrEqual(Double(step.minutes), longest * LadderProgress.singleSessionCap + 1.5, step.id)
            longest = max(longest, Double(step.minutes))
        }
        XCTAssertEqual(StudioRunWalk.Now.allCases.map(\.step), [0, 1, 5, 8, 11])
    }

    func testWhoManagesEverythingRunsFiveKilometresInUnderFourMonths() {
        let fresh = plan()
        XCTAssertTrue((9...15).contains(fresh.totalWeeks), "\(fresh.totalWeeks)")
        let (end, rows) = live(fresh, until: StudioDay.add(monday, 15 * 7)) { _ in .managed }
        XCTAssertEqual(end.totalWeeks, fresh.totalWeeks, "nothing went differently, so the plan stood")
        let at = StudioRunWalk.standing(end, rows: rows, today: StudioDay.add(monday, 105))
        XCTAssertNotNil(at?.reachedOn)
    }

    /// What is really run, day by day, not the ladder it was made from.
    func testThePlanNeverSkipsAStepAndEveryStepIsRunTwice() {
        for days in [[TrainingWeekday.monday, .thursday], [.monday, .wednesday, .saturday], [.monday, .tuesday, .thursday, .saturday]] {
            let fresh = StudioRunWalk.plan(startStep: 0, days: days, startDay: monday, today: monday, title: "x", now: 1)
            let (_, rows) = live(fresh, until: StudioDay.add(monday, 30 * 7)) { _ in .managed }
            let planned = (0..<fresh.totalWeeks).flatMap { fresh.datedWeek($0) }.compactMap { StudioRunWalk.step(of: $0.session) }
            let run = rows.compactMap { StudioMaterialize.session(of: $0).flatMap(StudioRunWalk.step(of:)) }
            for (name, steps) in [("planned", planned), ("run", run)] {
                var highest = 0
                for s in steps { XCTAssertLessThanOrEqual(s, highest + 1, "\(days.count) days, \(name): \(steps)"); highest = max(highest, s) }
                let last = StudioRunWalk.ladder.count - 1
                XCTAssertEqual(highest, last)
                for s in 0..<last { XCTAssertGreaterThanOrEqual(steps.filter { $0 == s }.count, 2, "\(days.count) days, \(name), step \(s): \(steps)") }
            }
            XCTAssertEqual(planned, Array(run.prefix(planned.count)))
        }
    }

    func testTheWayBackDoesNotSkipAStepEither() {
        let (before, rows) = live(plan(), until: "2026-12-07") { _ in .managed }
        let p = StudioRunWalk.advanced(before.pausing(PlanPause(id: "p", reason: .ill, from: "2026-12-09", back: "2026-12-14"), now: 3), rows: rows, today: "2026-12-09", now: 3)
        let steps = rows.compactMap { StudioMaterialize.session(of: $0).flatMap(StudioRunWalk.step(of:)) }
            + (0..<p.totalWeeks).flatMap { p.datedWeek($0) }.filter { $0.day > "2026-12-07" }.compactMap { StudioRunWalk.step(of: $0.session) }
        var highest = 0
        for s in steps { XCTAssertLessThanOrEqual(s, highest + 1, "\(steps)"); highest = max(highest, s) }
    }

    func testAWeekAgainKeepsTheStepAndTakesNothingAway() {
        let (p, rows) = live(plan(), until: "2026-12-13") { $0 < 4 ? .managed : .again }
        let at = StudioRunWalk.standing(p, rows: rows, today: "2026-12-13")
        XCTAssertEqual(at?.step, 2)
        XCTAssertEqual(at?.managed, 0)
        XCTAssertEqual(at?.done, 6, "a repeated session is a session done")
        XCTAssertGreaterThan(p.totalWeeks, plan().totalWeeks - 1)

        let easier = StudioRunWalk.changed(p, .easier, rows: rows, today: "2026-12-13", now: 3)
        XCTAssertEqual(StudioRunWalk.standing(easier, rows: rows, today: "2026-12-13")?.step, 1)
        let harder = StudioRunWalk.changed(p, .harder, rows: rows, today: "2026-12-13", now: 3)
        XCTAssertEqual(StudioRunWalk.standing(harder, rows: rows, today: "2026-12-13")?.step, 3)
        XCTAssertEqual(StudioRunWalk.standing(harder, rows: rows, today: "2026-12-13")?.done, 6)
    }

    func testPainAndASparedKneeHoldTheStep() {
        let (p, rows) = live(plan(), until: "2026-12-13") { _ in .painful }
        XCTAssertEqual(StudioRunWalk.standing(p, rows: rows, today: "2026-12-13")?.step, 0)
        var spared = plan()
        spared.setup.spare = [.knee]
        let (q, more) = live(spared, until: "2026-12-13") { _ in .managed }
        let at = StudioRunWalk.standing(q, rows: more, today: "2026-12-13")
        XCTAssertEqual(at?.step, 0)
        XCTAssertEqual(at?.held, true)
    }

    func testABreakGoesBackAndTheDaysStayWhereTheyWerePut() throws {
        let (p, rows) = live(plan(), until: "2026-12-20") { _ in .managed }
        let before = try XCTUnwrap(StudioRunWalk.standing(p, rows: rows, today: "2026-12-20")).step
        let later = StudioRunWalk.advanced(p, rows: rows, today: "2027-01-06", now: 3)
        XCTAssertEqual(StudioRunWalk.standing(later, rows: rows, today: "2027-01-06")?.step, before - 2)
        XCTAssertNotNil(later.weekIndex(of: "2027-01-06"))

        // Thursday instead of Wednesday, put there by the wearer.
        var moved = plan()
        let at = try XCTUnwrap(moved.overrides[1]?.firstIndex { $0.weekday == .wednesday })
        moved.overrides[1]?[at].weekday = .thursday
        let again = StudioRunWalk.advanced(moved, rows: [], today: monday, now: 4)
        XCTAssertEqual(again.week(1).map(\.weekday).sorted { $0.rawValue < $1.rawValue }, [.monday, .thursday, .saturday])
    }

    func testAStartInTheMiddleOfAWeekLeavesItsPastDaysOut() {
        let p = StudioRunWalk.plan(startStep: 0, days: [.monday, .wednesday, .saturday], startDay: monday, today: "2026-12-03",
                                   title: "x", now: 1)
        XCTAssertEqual(p.week(0).map(\.weekday), [.saturday])
        XCTAssertEqual(p.week(1).count, 3)
    }

    func testAnEarlyEndRepeatsAndALeftOutLastWalkDoesNot() {
        let s = StudioRunWalk.session(StudioRunWalk.ladder[6], id: "x", weekday: .monday)   // 5 + 3 x (6 + 2)
        func outcome(_ seconds: Int, _ finished: Bool = false, hard: Bool = false, pain: Bool = false) -> LadderProgress.Outcome {
            StudioRunWalk.outcome(session: s, activeSeconds: seconds, finished: finished, tooHard: hard, painful: pain)
        }
        XCTAssertEqual(outcome(27 * 60), .managed)
        XCTAssertEqual(outcome(15 * 60), .again)
        XCTAssertEqual(outcome(29 * 60, true, hard: true), .again)
        XCTAssertEqual(outcome(29 * 60, true, pain: true), .painful)
        let five = StudioRunWalk.session(StudioRunWalk.ladder.last!, id: "x", weekday: .monday)
        XCTAssertEqual(StudioRunWalk.outcome(session: five, activeSeconds: 3_000, finished: false), .again)
        XCTAssertEqual(StudioRunWalk.outcome(session: five, activeSeconds: 3_000, finished: true), .managed)
    }

    // MARK: Longer runs

    private func long(_ length: StudioStepLength, effort: StudioEffort = .easy, key: Bool = true) -> StudioSession {
        StudioSession(family: .running, effort: effort, title: "Long run", weekday: .sunday, minutes: 90, isKey: key,
                      content: .endurance(StudioEndurance(steps: [
                          StudioStep(role: .warmup, length: .seconds(600), target: .effort(.recovery)),
                          StudioStep(role: .steady, length: length, target: .effort(.easy)),
                      ])))
    }

    /// A run told afterwards: what nobody measured is believed, what was measured counts, and pain always comes first.
    func testWhatWasNotMeasuredIsBelieved() {
        let s = plan().week(1)[0]
        XCTAssertEqual(StudioRunWalk.outcome(session: s, seconds: nil, distanceM: nil, answer: .managed), .managed)
        XCTAssertEqual(StudioRunWalk.outcome(session: s, seconds: nil, distanceM: nil, answer: .again), .again)
        XCTAssertEqual(StudioRunWalk.outcome(session: s, seconds: nil, distanceM: nil, answer: .painful), .painful)
        XCTAssertEqual(StudioRunWalk.outcome(session: s, seconds: 600, distanceM: 1_200, answer: .managed), .again, "ten minutes are not the run")
    }

    func testALongRunTakesWalkingBreaksAndKeepsItsLength() {
        let s = long(.seconds(80 * 60))
        for choice in WalkBreaks.Choice.allCases {
            let b = choice.breaks.applied(s)
            let script = GuidedScript.make(session: b, profile: nil)
            if choice != .everyMile {
                XCTAssertEqual(GuidedScript.duration(of: script).seconds, 90 * 60, "\(choice)")
            }
            XCTAssertTrue(script.contains { $0.role == .recover })
            XCTAssertEqual(choice.breaks.applied(b), b, "taken once")
        }
        let metres = WalkBreaks.Choice.everyMile.breaks.applied(long(.meters(21_097.5)))
        guard case .endurance(let e) = metres.content else { return XCTFail() }
        let total = e.flattened.reduce(0.0) { if case .meters(let m) = $1.length { return $0 + m }; return $0 }
        XCTAssertEqual(total, 21_097.5, accuracy: 0.1)
        XCTAssertEqual(e.steps.last?.role, .steady, "no walking break at the finish")
    }

    func testHardRunsAndRidesStayAsTheyAre() {
        let hard = long(.seconds(1_800), effort: .threshold)
        XCTAssertEqual(WalkBreaks.Choice.fourOne.breaks.applied(hard), hard)
        var ride = long(.seconds(3_600)); ride.family = .cycling
        XCTAssertEqual(WalkBreaks.Choice.fourOne.breaks.applied(ride), ride)
        XCTAssertEqual(WalkBreaks.Choice.nineOne.breaks.averagePace(running: 360), 376, accuracy: 3)
    }

    func testAPlanWithBreaksAppliesThemInItsOneReader() {
        var p = StudioPlan(title: "x", goals: StudioGoalStack([]), availability: StudioAvailability(days: []), setup: StudioSetup(),
                           startDay: monday, phases: [StudioPhase(kind: .base, weeks: 2, template: [long(.seconds(4_800))])], createdAt: 1)
        let plain = p.week(0)
        p.setup.walkBreaks = WalkBreaks.Choice.nineOne.breaks
        XCTAssertNotEqual(p.week(0), plain)
        XCTAssertEqual(p.week(0).first?.minutes, plain.first?.minutes)
        p.setup.walkBreaks = nil
        XCTAssertEqual(p.week(0), plain)
    }

    // MARK: A pause (`PlanPause`) over the programme

    private func dates(_ p: StudioPlan) -> [String] { (0..<p.totalWeeks).flatMap { p.datedWeek($0).map(\.day) } }

    func testAPauseCarriesTheProgrammeOnAndCanBeTakenBack() throws {
        let (before, rows) = live(plan(), until: "2026-12-07") { _ in .managed }
        let pause = PlanPause(id: "p", reason: .ill, from: "2026-12-09", back: "2026-12-14")
        let paused = StudioRunWalk.advanced(before.pausing(pause, now: 3), rows: rows, today: "2026-12-09", now: 3)
        XCTAssertFalse(dates(paused).contains { pause.covers($0) })
        // Five days ill: five easy days, a step lower and with every walking break.
        let steps = (0..<paused.totalWeeks).flatMap { paused.datedWeek($0) }
        let first = try XCTUnwrap(steps.first { $0.day >= "2026-12-14" })
        XCTAssertTrue(first.session.reasons.contains(.afterPause))
        guard case .endurance(let e) = first.session.content else { return XCTFail() }
        XCTAssertGreaterThan(e.flattened.filter { $0.cue == StudioCue.walkBreak }.count, 3, "the walking breaks stay")
        let usual = try XCTUnwrap(steps.first { $0.day > "2026-12-19" })
        XCTAssertGreaterThan(runShare(usual.session), runShare(first.session))
        // Taken back, nothing is missing.
        let again = StudioRunWalk.advanced(paused.unpausing(id: "p", now: 4), rows: rows, today: "2026-12-09", now: 4)
        XCTAssertEqual(dates(again), dates(StudioRunWalk.advanced(before, rows: rows, today: "2026-12-09", now: 4)))
        XCTAssertFalse((0..<again.totalWeeks).flatMap { again.week($0) }.contains { $0.reasons.contains(.afterPause) })
    }

    func testAnOpenPauseLeavesThePlanAsLongAsItWas() {
        let (before, rows) = live(plan(), until: "2026-12-07") { _ in .managed }
        let open = PlanPause(id: "p", reason: .injured, from: "2026-12-08")
        for today in ["2026-12-08", "2026-12-20", "2027-01-30"] {
            let out = StudioRunWalk.advanced(before.pausing(open, now: 3), rows: rows, today: today, now: 3)
            XCTAssertEqual(out.totalWeeks, before.totalWeeks, today)
            XCTAssertFalse(dates(out).contains { open.covers($0) }, today)
        }
    }

    func testAPauseAroundAnAreaRunningDoesNotLoadChangesNothing() {
        let (before, rows) = live(plan(), until: "2026-12-07") { _ in .managed }
        let arm = PlanPause(id: "p", reason: .injured, from: "2026-12-08", back: "2026-12-20", parts: [.wrist])
        let out = StudioRunWalk.advanced(before.pausing(arm, now: 3), rows: rows, today: "2026-12-08", now: 3)
        XCTAssertEqual(dates(out), dates(before))
        XCTAssertFalse((0..<out.totalWeeks).flatMap { out.week($0) }.contains { $0.reasons.contains(.afterPause) })
    }

    func testWalkingBreaksSurviveTheEasyDaysOfAnyPlan() throws {
        let run = StudioSession(id: "long", family: .running, effort: .easy, title: "Long run", weekday: .saturday, minutes: 60,
                                content: .endurance(StudioEndurance(steps: [StudioStep(id: "main", role: .steady, length: .seconds(3_600), target: .effort(.easy))])))
        var p = StudioPlan(id: "p", title: "x", goals: StudioGoalStack([StudioGoal(id: "g", kind: .endurance, family: .running)]),
                           availability: StudioAvailability(days: [.init(weekday: .saturday, minutes: 60)]), setup: StudioSetup(), startDay: monday,
                           phases: [StudioPhase(id: "a", kind: .base, weeks: 6, template: [run])], createdAt: 1)
        p.setup.walkBreaks = WalkBreaks.Choice.fourOne.breaks
        let back = p.pausing(PlanPause(id: "x", reason: .ill, from: "2026-12-07", back: "2026-12-17"), now: 2)
        let first = try XCTUnwrap((0..<6).flatMap { back.datedWeek($0) }.first { $0.day >= "2026-12-17" }).session
        XCTAssertTrue(first.reasons.contains(.afterPause))
        guard case .endurance(let e) = first.content else { return XCTFail() }
        XCTAssertTrue(e.flattened.contains { $0.cue == StudioCue.walkBreak })
        XCTAssertLessThan(first.minutes, 60)
    }

    func testARouteForASessionWithWalkingBreaksCountsTheWalking() throws {
        let s = StudioRunWalk.session(StudioRunWalk.ladder[0], id: "x", weekday: .monday)
        let way = try XCTUnwrap(SessionWay(s, easyMetersPerSecond: 2.5))
        let walked = Double(s.minutes * 60) - Double(runShare(s))
        XCTAssertEqual(try XCTUnwrap(way.meters), Double(runShare(s)) * 2.5 + walked * 1_000 / 600, accuracy: 60)
    }

    func testADayTheWearerChoseStaysTheirs() throws {
        let start = plan()
        var moved = start
        var week = start.week(1)
        week[0].weekday = .tuesday; week[0].reasons.append(.dayChosen)
        moved.overrides[1] = week
        let out = StudioRunWalk.advanced(moved, rows: [], today: monday, now: 2)
        XCTAssertTrue(out.week(1).contains { $0.weekday == .tuesday && $0.reasons.contains(.dayChosen) })
    }
}
