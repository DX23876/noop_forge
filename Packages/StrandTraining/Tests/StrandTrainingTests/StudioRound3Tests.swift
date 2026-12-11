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

extension StudioRound3Tests {
    /// Eating too little in a heavy stretch offers a lighter week, with no period needed (S50).
    func testLowEnergyOffersALighterWeek() throws {
        let persona = try XCTUnwrap(StudioPersonaBankTests.personas.first { $0.id == "beginner" })
        let plan = try XCTUnwrap(PlanSolver.solve(persona.request, catalog: PlanSolverTests.library).first).plan
        let week = plan.isLighterWeek(1) ? 2 : 1
        XCTAssertTrue(PlanAdaptation.weeklyOffer(plan: plan, weekIndex: week).isEmpty)
        let offer = try XCTUnwrap(PlanAdaptation.weeklyOffer(plan: plan, weekIndex: week, lowEnergy: true)
            .first { $0.kind == .lighterWeek })
        XCTAssertEqual(offer.because, [PlanAdaptation.Because.lowEnergy.rawValue])
        XCTAssertFalse(offer.changes.isEmpty)
    }
}
