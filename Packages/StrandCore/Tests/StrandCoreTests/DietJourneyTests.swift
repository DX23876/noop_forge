import XCTest
@testable import StrandCore

/// The stops of a plan follow its goal and never name a week the forecast does not reach.
final class DietJourneyTests: XCTestCase {
    private let person = DietPerson(weightKg: 90, heightCm: 182, age: 38, male: true)

    private func stops(_ plan: DietPlan) -> [DietJourney.Stop] {
        let r = DietTargets.resolve(plan, person: person, burnKcal: 2_600)
        let f = DietForecast.project(startKg: person.weightKg, goalKg: r.goalWeightKg, intakeKcal: r.averageKcal,
                                     burnKcal: r.burnKcal, dietBreakEveryWeeks: DietProgram.dietBreakEveryWeeks(plan))
        return DietJourney.stops(plan: plan, result: r, forecast: f)
    }

    private func plan(_ goal: DietPlan.Goal, goalWeight: Double? = nil) -> DietPlan {
        var p = DietPlan(goal: goal, mode: .simple, form: .balanced, strength: true, startDay: "2026-12-30", startWeightKg: 90)
        p.goalWeightKg = goalWeight
        return p
    }

    func testLosingRunsFromWaterOverBreaksToTheGoal() {
        let out = stops(plan(.lose, goalWeight: 84))
        XCTAssertEqual(Array(out.prefix(3)), [.start, .water, .trend])
        XCTAssertTrue(out.contains(.dietBreak(everyWeeks: 8)))
        guard case .goal(let weeks)? = out.last else { return XCTFail("no goal at the end: \(out)") }
        XCTAssertGreaterThan(weeks.lowerBound, 2)
    }

    func testWithoutAGoalWeightNoWeekIsNamed() {
        XCTAssertFalse(stops(plan(.lose)).contains { if case .goal = $0 { return true }; return false })
    }

    func testHoldingHasNoWaterWeeksAndNoBreak() {
        XCTAssertEqual(stops(plan(.maintain)).prefix(2), [.start, .band])
        XCTAssertFalse(stops(plan(.maintain)).contains(.water))
    }

    func testRecompositionEndsOverMonths() {
        XCTAssertEqual(stops(plan(.recomp)), [.start, .water, .band, .trainingDays, .months])
    }

    func testFoodsLeftOutAreNeverNamedAsOften() {
        for form in DietForm.allCases {
            for addon in [DietAddon?.none] + DietAddon.allCases.map(Optional.some) {
                let often = Set(form.often(addon: addon)), seldom = form.seldom(addon: addon)
                XCTAssertTrue(often.isDisjoint(with: seldom), "\(form) \(String(describing: addon))")
                XCTAssertTrue(Set(seldom).isSuperset(of: addon?.leavesOut ?? []))
                XCTAssertEqual(seldom.count, Set(seldom).count)
            }
        }
    }
}
