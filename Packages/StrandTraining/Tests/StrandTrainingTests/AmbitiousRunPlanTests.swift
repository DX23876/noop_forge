import XCTest
@testable import StrandTraining

/// The running plan's ambitious tier: weeks towards a race from `RunWeekPlanner`, written as plan days.
final class AmbitiousRunPlanTests: XCTestCase {
    private let plan = LadderPlan(kind: .run, tier: .ambitious, weekdays: [.tuesday, .thursday, .sunday],
                                  startedOn: "2026-11-30", raceDay: "2027-02-28", raceDistance: "half",
                                  startMinutes: 150)

    func testAnOldPlanWithoutARaceStillDecodes() {
        let old = #"{"kind":"run","tier":"leisure","weekdays":[1,3],"startedOn":"2026-10-01","startStep":2}"#
        let decoded = LadderPlan.decode(old)
        XCTAssertEqual(decoded?.tier, .leisure)
        XCTAssertNil(decoded?.raceDay)
        XCTAssertEqual(LadderPlan.decode(plan.encoded()), plan)
    }

    func testWeeksCountDownToTheRace() {
        XCTAssertEqual(plan.weeksToRace(from: "2027-02-21"), 1)
        XCTAssertEqual(plan.weeksToRace(from: "2027-02-28"), 0)
        XCTAssertNil(plan.weeksToRace(from: "2027-03-01"))
    }

    func testTheFirstWeekLaysOutEasyHardAndLong() {
        let days = LadderProgress.entries(plan: plan, from: "2026-11-30", to: "2026-12-06", step: 0,
                                          longestRecentMinutes: 70, now: 0)
        XCTAssertEqual(days.map(\.day), ["2026-12-01", "2026-12-03", "2026-12-06"])
        XCTAssertEqual(days.compactMap(LadderProgress.step(of:)).map(\.id),
                       ["race-threshold", "race-easy", "race-long"])
        XCTAssertEqual(days.compactMap(\.durationMin).reduce(0, +), 150, accuracy: 3)
        XCTAssertTrue(days.allSatisfy { ($0.durationMin ?? 0) <= 77 }, "110 % of the longest recent run")
    }

    func testThePlanStopsBeforeTheRaceAndTapers() {
        let lastWeeks = LadderProgress.entries(plan: plan, from: "2027-02-15", to: "2027-03-07", step: 0,
                                               longestRecentMinutes: 200, now: 0)
        XCTAssertTrue(lastWeeks.allSatisfy { $0.day < "2027-02-28" })
        let taper = LadderProgress.plannedWeekMinutes(plan: plan, index: 12)
        let before = LadderProgress.plannedWeekMinutes(plan: plan, index: 11)
        XCTAssertLessThan(taper, before)
    }
}

/// The run plans after an illness: first about half, then about three quarters, and nothing grown meanwhile.
final class RunPlanAfterAPauseTests: XCTestCase {
    private let monday = "2026-11-30"
    private func day(_ n: Int) -> String { StudioDay.add(monday, n) }
    private func plan(_ tier: LadderPlan.Tier) -> LadderPlan {
        LadderPlan(kind: .run, tier: tier, weekdays: [.monday, .wednesday, .friday, .sunday], startedOn: monday, raceDay: "2027-06-20", raceDistance: "half", startMinutes: 120)
    }
    private func minutes(_ p: LadderPlan, week: Int, pauses: [PlanPause] = [], longest: Int? = 60) -> Int {
        LadderProgress.entries(plan: p, from: day(week * 7), to: day(week * 7 + 6), step: 4, longestRecentMinutes: longest, pauses: pauses, now: 1).compactMap(\.durationMin).reduce(0, +)
    }

    func testThreeWeeksIllAndBack() {
        for tier in [LadderPlan.Tier.ambitious, .leisure] {
            let p = plan(tier), ill = PlanPause(id: "x", reason: .ill, from: day(14), back: day(35))
            let before = minutes(p, week: 1), full = minutes(p, week: 2)
            let back = (5...9).map { minutes(p, week: $0, pauses: [ill]) }
            // Three weeks ill: two weeks at about half, one at about three quarters (`PlanPause.wayBack`).
            XCTAssertEqual(Double(back[0]) / Double(full), 0.56, accuracy: 0.08, "\(tier) \(back)")
            XCTAssertEqual(Double(back[1]) / Double(full), 0.56, accuracy: 0.15, "\(tier) \(back)")
            XCTAssertLessThan(back[0], before); XCTAssertLessThan(back[1], before)
            XCTAssertLessThanOrEqual(Double(back[3]), Double(full) * 1.3, "\(tier): no growth from the weeks off")
            for e in LadderProgress.entries(plan: p, from: day(35), to: day(48), step: 4, longestRecentMinutes: 60, pauses: [ill], now: 1) { XCTAssertEqual(e.intent, .easy) }
        }
    }

    func testAShoulderAndAWeekendChangeNothing() {
        let p = plan(.ambitious)
        XCTAssertEqual(minutes(p, week: 3, pauses: [PlanPause(id: "x", reason: .injured, from: day(7), back: day(14), parts: [.shoulder])]), minutes(p, week: 3))
        XCTAssertEqual(minutes(p, week: 3, pauses: [PlanPause(id: "x", reason: .travelling, from: day(12), back: day(14))]), minutes(p, week: 3))
    }

    func testTheRunWalkLadderDoesFewerRounds() {
        let step = LadderCatalog.runWalk[0], once = LadderProgress.eased(step, rounds: 1), twice = LadderProgress.eased(step, rounds: 2)
        XCTAssertEqual(LadderProgress.eased(step, rounds: 0), step)
        XCTAssertLessThan(once.minutes, step.minutes); XCTAssertLessThan(twice.minutes, once.minutes)
        XCTAssertEqual(twice.blocks.map(\.kind), step.blocks.map(\.kind)); XCTAssertEqual(twice.blocks.map(\.minutes), step.blocks.map(\.minutes))
        XCTAssertGreaterThan(LadderProgress.eased(LadderCatalog.walking[0], rounds: 2).minutes, 5)
    }
}
