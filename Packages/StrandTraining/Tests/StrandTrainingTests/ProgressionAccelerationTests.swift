import XCTest
@testable import StrandTraining

final class ProgressionAccelerationTests: XCTestCase {
    let c = ProgressionConfiguration(policy: .linear, weightIncrementKg: 2.5, repsMin: 5, repsMax: 5)

    func testOnlyAClearlyEasySessionDoublesTheStep() {
        let up = ProgressionPrescription(weightKg: 62.5, reps: 5, setCount: 3, reason: .successfulSession)
        let easy = ProgressionSession(weightKg: 60, completedReps: [7, 8, 7], targetReps: [5, 5, 5])
        let a = TrainingProgressionEngine.accelerated(up, last: easy, configuration: c, currentWeightKg: 60)
        XCTAssertEqual(a.weightKg, 65)
        XCTAssertEqual(a.reason, .importantDate)
        let justMade = ProgressionSession(weightKg: 60, completedReps: [7, 6, 7], targetReps: [5, 5, 5])
        XCTAssertEqual(TrainingProgressionEngine.accelerated(up, last: justMade, configuration: c, currentWeightKg: 60), up)
    }

    func testNeverOnAHoldOrADeload() {
        let easy = ProgressionSession(weightKg: 60, completedReps: [9, 9, 9], targetReps: [5, 5, 5])
        for reason in [ProgressionReason.repeatTarget, .stalledDeload, .heldBySafety, .lightWeek] {
            let p = ProgressionPrescription(weightKg: 60, reps: 5, setCount: 3, reason: reason)
            XCTAssertEqual(TrainingProgressionEngine.accelerated(p, last: easy, configuration: c, currentWeightKg: 60), p)
        }
        // The safety layer runs afterwards and still caps it.
        let fast = ProgressionPrescription(weightKg: 65, reps: 5, setCount: 3, reason: .importantDate)
        let held = TrainingProgressionEngine.limited(fast, hold: true, lightWeek: false, currentWeightKg: 60,
                                                     currentReps: 5, currentSets: 3, currentDurationS: nil)
        XCTAssertEqual(held.weightKg, 60)
    }
}
