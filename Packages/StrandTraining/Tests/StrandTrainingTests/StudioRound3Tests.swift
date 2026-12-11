import XCTest
@testable import StrandTraining

/// Review findings of round 2 and the round-3 core (S47 onward).
final class StudioRound3Tests: XCTestCase {
    /// At home with nothing listed the plan lifts body weight only, never a barbell (S47).
    func testHomeWithoutEquipmentPlansBodyWeight() throws {
        let p = StudioPersonaBankTests.self
        let request = p.request([StudioGoal(id: "strength", kind: .strength)],
                                p.days([(.monday, 45), (.wednesday, 45), (.friday, 45)]),
                                StudioSetup(place: .home, experience: .intermediate), AthleteProfile(computedFor: p.start))
        XCTAssertEqual(request.setup.usableEquipment, ["bodyweight"])
        XCTAssertEqual(StudioSetup(place: .gym).usableEquipment, [])
        let byId = Dictionary(PlanSolverTests.library.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for c in PlanSolver.solve(request, catalog: PlanSolverTests.library) {
            for s in c.plan.week(0) {
                guard case .strength(let strength) = s.content else { continue }
                for e in strength.exercises {
                    let gear = byId[e.exerciseId]?.equipmentIds ?? []
                    XCTAssertTrue(TrainingEquipmentCatalog.matches(gear, available: ["bodyweight"]),
                                  "\(c.strategy): \(e.exerciseId) needs \(gear)")
                }
            }
        }
    }
}
