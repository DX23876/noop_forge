import StrandTraining
import XCTest

final class RadarRaceGoalTests: XCTestCase {
    private func goal(_ family: PlannedDay.Family, meters: Double?, seconds: Int?, due: String?) -> StudioGoal {
        var g = StudioGoal(kind: .race)
        g.family = family; g.distanceM = meters; g.targetTimeS = seconds; g.dueDay = due
        return g
    }

    func testOnlyARaceWithATargetTimeHasARadar() {
        XCTAssertNil(RadarRace(goal: goal(.running, meters: 10_000, seconds: nil, due: nil)))
        XCTAssertNil(RadarRace(goal: goal(.hiking, meters: 10_000, seconds: 9_000, due: nil)))
        let race = RadarRace(goal: goal(.running, meters: 10_000, seconds: 3_000, due: nil))
        XCTAssertEqual(race?.sport, .running)
        XCTAssertEqual(race?.seconds, 3_000)
    }

    func testARaceThatIsOverIsSkipped() throws {
        let stack = StudioGoalStack([goal(.running, meters: 10_000, seconds: 3_000, due: "2027-01-01")])
        XCTAssertNil(RadarRace.next(in: stack, today: "2027-01-02"))
        let next = try XCTUnwrap(RadarRace.next(in: stack, today: "2026-12-18"))
        XCTAssertEqual(try XCTUnwrap(next.weeksLeft), 2, accuracy: 0.001)
    }
}
