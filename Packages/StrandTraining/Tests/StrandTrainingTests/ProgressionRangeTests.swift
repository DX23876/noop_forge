import XCTest
@testable import StrandTraining

final class ProgressionRangeTests: XCTestCase {
    private let routine = ProgressionConfiguration(policy: .doubleProgression)
    private func sets(_ low: Int?, _ high: Int?, _ n: Int = 3) -> [RoutineSetPlan] {
        (0..<n).map { _ in RoutineSetPlan(phase: .work, repsMin: low, repsMax: high) }
    }
    private func next(_ plan: [RoutineSetPlan], did reps: [Int], kg: Double) -> ProgressionPrescription {
        let c = routine.forSets(plan, routineDefault: routine)
        let last = ProgressionSession(weightKg: kg, completedReps: reps, targetReps: c.targets(for: plan, count: reps.count))
        return TrainingProgressionEngine.next(configuration: c, history: [last, last, last], mode: .weightReps,
                                              currentWeightKg: kg, currentReps: reps.min(), currentSets: plan.count)
    }

    func testALateralRaiseOfTwelveToFifteenNeverGoesBackToSix() {
        let up = next(sets(12, 15), did: [15, 15, 15], kg: 11)
        XCTAssertEqual(up.reps, 12)
        XCTAssertEqual(up.weightKg, 13.5)
        let more = next(sets(12, 15), did: [12, 12, 12], kg: 11)
        XCTAssertEqual(more.reps, 13)
        XCTAssertEqual(more.weightKg, 11)
    }

    func testAHeavyPressOfFourToSixIsNoMiss() {
        let p = next(sets(4, 6), did: [5, 5, 5], kg: 140)
        XCTAssertEqual(p.reason, .addRepetition)
        XCTAssertEqual(p.reps, 6)
    }

    func testAChosenRangeAndSetsWithoutOneStay() {
        var own = routine; own.repsMin = 8; own.repsMax = 12
        XCTAssertEqual(own.forSets(sets(12, 15), routineDefault: routine).repsMin, 8)
        XCTAssertEqual(routine.forSets(sets(nil, nil), routineDefault: routine), routine)
        XCTAssertEqual(routine.forSets(sets(5, nil), routineDefault: routine).repsMax, 5)
    }

    func testEverySetHasItsOwnTarget() {
        let plan = sets(4, 6, 1) + sets(8, 12, 2)
        let c = routine.forSets(plan, routineDefault: routine)
        XCTAssertEqual([c.repsMin, c.repsMax], [4, 6])
        XCTAssertEqual(c.targets(for: plan, count: 4), [4, 8, 8, 4])
    }
}
