import XCTest
@testable import StrandTraining

/// S1.1: the week starts from what the wearer does in the goal's own sport, not from running minutes alone.
final class StudioSportVolumeTests: XCTestCase {

    private func profile(_ minutes: [PlannedDay.Family: Int]?, longest: [PlannedDay.Family: Int] = [:]) -> AthleteProfile {
        AthleteProfile(experience: .intermediate, longestRecentMinutes: longest, computedFor: PlanSolverTests.start,
                       recentMinutesPerWeek: minutes)
    }

    private func ride() -> StudioGoal { StudioGoal(id: "ride", kind: .endurance, family: .cycling) }

    func testARiderStartsFromTheirOwnWeek() {
        let goal = ride()
        XCTAssertEqual(SolverDemands.enduranceMinutes(goal, family: .cycling, profile: profile(nil)), 90)
        XCTAssertEqual(SolverDemands.enduranceMinutes(goal, family: .cycling, profile: profile([.cycling: 200])), 220)
        // Running minutes say nothing about the bike.
        var runner = profile(nil); runner.recentRunMinutesPerWeek = 240
        XCTAssertEqual(SolverDemands.enduranceMinutes(goal, family: .cycling, profile: runner), 90)
    }

    func testSomeoneWhoTrainsMoreThanTheGoalAsksKeepsTheirVolume() {
        XCTAssertEqual(SolverDemands.enduranceMinutes(ride(), family: .cycling, profile: profile([.cycling: 480])), 480)
    }

    func testARiderWithHistoryGetsAFullerWeek() throws {
        let days = StudioAvailability(days: [(TrainingWeekday.tuesday, 90), (.thursday, 90), (.saturday, 240), (.sunday, 120)]
            .map { StudioAvailability.Day(weekday: $0.0, minutes: $0.1) })
        func minutes(_ p: AthleteProfile) throws -> Double {
            let request = PlanSolverTests.request([ride()], availability: days, profile: p)
            let plan = try XCTUnwrap(PlanSolver.solve(request, catalog: PlanSolverTests.library)
                .first { $0.strategy == .balanced }?.plan)
            return plan.week(0).filter { $0.family == .cycling }
                .reduce(0) { $0 + StudioDuration.minutes($1, profile: p) }
        }
        let cold = try minutes(profile(nil))
        let trained = try minutes(profile([.cycling: 360], longest: [.cycling: 180]))
        XCTAssertGreaterThan(trained, cold * 1.5)
        XCTAssertGreaterThanOrEqual(trained, 300)
    }

    func testTheFirstWeeksOfARideAreCappedByTheRidersOwnWeek() {
        let p = profile([.cycling: 300])
        XCTAssertEqual(StudioGrowthCaps.limits(family: .cycling, previous: [], daysAhead: 0, profile: p).week ?? 0,
                       360, accuracy: 0.001)
        XCTAssertNil(StudioGrowthCaps.limits(family: .cycling, previous: [], daysAhead: 0,
                                             profile: p.read(forEngine: 3)).week)
    }

    func testAnOldProfileStillDecodes() throws {
        let json = try JSONEncoder().encode(profile([.cycling: 300]))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [String: Any])
        object.removeValue(forKey: "recentMinutesPerWeek")
        let old = try JSONDecoder().decode(AthleteProfile.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.recentMinutesPerWeek)
        XCTAssertNil(old.weeklyMinutes(.cycling))
    }
}
