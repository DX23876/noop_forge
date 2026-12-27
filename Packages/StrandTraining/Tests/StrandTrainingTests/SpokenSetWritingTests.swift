import XCTest
@testable import StrandTraining

/// Where a spoken set lands in the running workout, and that no number gets there that nobody said.
final class SpokenSetWritingTests: XCTestCase {
    private let bench = "noop:barbell-bench-press", squat = "noop:back-squat", pullUp = "noop:pull-up"
    private let library = TrainingStarterCatalog.exercises

    private func definition(_ id: String) -> TrainingExercise? { library.first { $0.id == id } }

    /// Bench press with one set done at 80 × 8 and one open with the plan's numbers, then squats with two open sets.
    private func draft() -> WorkoutDraft {
        var draft = WorkoutDraft(title: "T", startedAt: 100, plannedDay: "2026-12-27", updatedAt: 100)
        NativeWorkoutEngine.addExercise(bench, to: &draft, sets: [.init(index: 0, weightKg: 80, reps: 8, isCompleted: true), .init(index: 1, weightKg: 82.5, reps: 8)], definition: definition(bench))
        NativeWorkoutEngine.addExercise(squat, to: &draft, sets: [.init(index: 0, weightKg: 100, reps: 5), .init(index: 1, weightKg: 100, reps: 5)], definition: definition(squat))
        draft.cursor = .init(exerciseId: draft.exercises[0].id, setId: draft.exercises[0].sets[1].id)
        return draft
    }

    private func read(_ text: String, _ draft: WorkoutDraft, entry: Int = 0, chosen: String? = nil) throws -> SpokenSet.Proposal {
        let context = SpokenSet.context(draft: draft, entry: draft.exercises[entry].id, chosen: chosen, exercises: library, language: "en", unit: .kg)
        return try XCTUnwrap(SpokenSet.read(alternatives: [text], context: context).first?.proposal, text)
    }

    func testTheSetGoesIntoTheNextOpenRowOfItsExercise() throws {
        var d = draft()
        let p = try read("85 kilos for 6", d)
        XCTAssertTrue(p.isComplete)
        let at = try XCTUnwrap(NativeWorkoutEngine.write(p, near: d.exercises[0].id, definition: definition(bench), in: &d))
        XCTAssertEqual(at.exercise, 0); XCTAssertEqual(at.set, 1)
        XCTAssertEqual(d.exercises[0].sets[1].weightKg, 85); XCTAssertEqual(d.exercises[0].sets[1].reps, 6)
        XCTAssertFalse(d.exercises[0].sets[1].isCompleted, "ticking it off is the logger's step")
        XCTAssertEqual(d.exercises[0].sets[0].weightKg, 80, "the set before stays")
    }

    func testWithNoOpenRowASetIsAdded() throws {
        var d = draft()
        d.exercises[0].sets[1].isCompleted = true
        let at = try XCTUnwrap(NativeWorkoutEngine.write(try read("85 kilos for 6", d), near: d.exercises[0].id, definition: definition(bench), in: &d))
        XCTAssertEqual(d.exercises[0].sets.count, 3); XCTAssertEqual(at.set, 2)
        XCTAssertEqual(d.exercises[0].sets[2].weightKg, 85)
    }

    func testWhatIsMissingIsAskedAndNeverTakenFromThePlan() throws {
        var d = draft()
        let before = d
        let p = try read("85 kilos", d)
        XCTAssertEqual(p.missing, [.reps])
        XCTAssertNil(NativeWorkoutEngine.write(p, near: d.exercises[0].id, definition: definition(bench), in: &d))
        XCTAssertEqual(d, before, "nothing is written before the number is there")
        for wrong in ["", "eight", "0", "-3", "6.5", "1001"] { XCTAssertNil(p.filled(.reps, typed: wrong, unit: .kg), wrong) }
        let filled = try XCTUnwrap(p.filled(.reps, typed: " 6 ", unit: .kg))
        XCTAssertTrue(filled.isComplete); XCTAssertEqual(filled.reps?.value, 6)
    }

    func testATypedWeightKeepsItsUnitAndTheDecimalComma() throws {
        let p = try read("12 reps", draft())
        XCTAssertEqual(p.missing, [.weight], "the weight of the last set is never assumed")
        XCTAssertEqual(p.filled(.weight, typed: "82,5", unit: .kg)?.weight?.kg, 82.5)
        XCTAssertEqual(try XCTUnwrap(p.filled(.weight, typed: "185", unit: .lb)?.weight?.kg), 185 * 0.45359237, accuracy: 0.001)
        XCTAssertNil(p.filled(.weight, typed: "701", unit: .kg))
    }

    func testACorrectionChangesOnlyWhatWasSaid() throws {
        var d = draft()
        let p = try read("last one was 9", d)
        guard p.kind == .correctsLast else { return XCTFail("\(p)") }
        let at = try XCTUnwrap(NativeWorkoutEngine.write(p, near: d.exercises[0].id, definition: definition(bench), in: &d))
        XCTAssertEqual(at.set, 0)
        XCTAssertEqual(d.exercises[0].sets[0].reps, 9); XCTAssertEqual(d.exercises[0].sets[0].weightKg, 80)
        XCTAssertTrue(d.exercises[0].sets[0].isCompleted)
        XCTAssertEqual(d.exercises[0].sets[1].reps, 9, "an open set that still held the old number follows, as when it is typed")
    }

    func testBodyweightAloneClearsTheWeightOfTheRow() throws {
        var d = draft()
        NativeWorkoutEngine.addExercise(pullUp, to: &d, sets: [.init(index: 0, weightKg: 10, reps: 5)], definition: definition(pullUp), loadSemantics: .addedBodyweight)
        let p = try read("bodyweight 7", d, entry: 2)
        XCTAssertNotNil(NativeWorkoutEngine.write(p, near: d.exercises[2].id, definition: definition(pullUp), in: &d))
        XCTAssertNil(d.exercises[2].sets[0].weightKg); XCTAssertEqual(d.exercises[2].sets[0].reps, 7)
    }

    func testAnExerciseThatIsNotInTheWorkoutIsNotWritten() throws {
        var d = draft()
        let p = try read("60 kilos for 8", d, chosen: "noop:barbell-row")
        XCTAssertEqual(p.exercise?.id, "noop:barbell-row")
        XCTAssertNil(NativeWorkoutEngine.write(p, near: d.exercises[0].id, definition: definition("noop:barbell-row"), in: &d))
    }

    func testTheLastSetIsTheOneInFrontOfTheWearer() {
        var d = draft()
        XCTAssertEqual(SpokenSet.lastDone(in: d)?.exercise, 0)
        d.exercises[1].sets[0].isCompleted = true
        d.cursor = .init(exerciseId: d.exercises[1].id)
        XCTAssertEqual(SpokenSet.lastDone(in: d)?.exercise, 1)
        XCTAssertEqual(SpokenSet.lastDone(in: d, of: bench)?.exercise, 0)
        XCTAssertNil(SpokenSet.lastDone(in: d, of: pullUp))
    }

    func testTheWeightsAroundOneAreTheOnesThatCanBeLoaded() {
        XCTAssertEqual(Loadable.list([5, 7.5, 10, 12.5]).around(10), [5, 7.5, 10, 12.5])
        XCTAssertEqual(Loadable.steps(5).around(15, below: 5, above: 2), [5, 10, 15, 20, 25])
        let bar = Loadable.bar(barKg: 20, platePairsKg: [1.25, 2.5, 5, 10, 20]).around(25, above: 2)
        XCTAssertEqual(bar.first, 20); XCTAssertEqual(bar.last, 30)
        XCTAssertEqual(bar, bar.sorted())
    }
}
