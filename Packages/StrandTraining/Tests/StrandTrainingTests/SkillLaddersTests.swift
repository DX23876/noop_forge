import XCTest
@testable import StrandTraining

/// Step by step to the first pull-up and the other skills (`SkillLadders`).
final class SkillLaddersTests: XCTestCase {
    private func sets(_ id: String, _ day: String, _ reps: Int...) -> [SkillLadders.LoggedSet] { reps.map { .init(exerciseId: id, day: day, reps: $0) } }

    func testEveryStepIsInTheCatalogueAndLogsRepetitions() {
        let all = BundledExerciseCatalog.exercises + TrainingStarterCatalog.exercises
        let byId = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for l in SkillLadder.allCases {
            XCTAssertGreaterThanOrEqual(l.steps.count, 4)
            XCTAssertEqual(l.steps.last?.reps, 1, "the last step is the skill")
            for s in l.steps {
                XCTAssertEqual(byId[s.id]?.mode.recordsRepetitions, true, "\(l) \(s.id)")
                for a in s.also { XCTAssertNotNil(byId[a], "\(l) \(a)") }
            }
        }
        for m in RepMove.allCases { XCTAssertEqual(byId[m.exerciseId]?.mode, .bodyweightReps, "\(m)") }
    }

    func testNothingLogged() {
        let p = SkillLadders.progress(.pullUp, sets: [])
        XCTAssertEqual(p.current, 0); XCTAssertFalse(p.started); XCTAssertFalse(p.reached); XCTAssertEqual(p.share, 0)
        XCTAssertNil(SkillLadders.latest([p]))
    }

    func testTwoDaysMeetTheMark() {
        let first = SkillLadders.progress(.pullUp, sets: sets("exdb:0688", "2027-01-01", 8, 8, 9))
        XCTAssertEqual(first.current, 0); XCTAssertEqual(first.steps[0].days, 1); XCTAssertEqual(first.share, 0.1, accuracy: 1e-9)
        let short = SkillLadders.progress(.pullUp, sets: sets("exdb:0688", "2027-01-01", 8, 8, 9) + sets("exdb:0688", "2027-01-03", 8, 7, 8))
        XCTAssertEqual(short.current, 0, "one set was short"); XCTAssertEqual(short.steps[0].bestSets, 3)
        let two = SkillLadders.progress(.pullUp, sets: sets("exdb:0688", "2027-01-01", 8, 8, 9) + sets("exdb:0688", "2027-01-03", 8, 8, 8))
        XCTAssertEqual(two.current, 1)
    }

    func testAHarderStepCarriesTheEasierOnes() {
        let p = SkillLadders.progress(.pullUp, sets: sets("exdb:0499", "2027-01-01", 10, 10, 10) + sets("exdb:0499", "2027-01-04", 12, 10, 10))
        XCTAssertEqual(p.current, 3); XCTAssertTrue(p.steps[0].passed)
    }

    func testOneRepetitionIsTheSkill() {
        let p = SkillLadders.progress(.pullUp, sets: sets("exdb:1326", "2027-02-02", 1) + sets("noop:pull-up", "2027-02-09", 3))
        XCTAssertTrue(p.reached); XCTAssertEqual(p.reachedOn, "2027-02-02"); XCTAssertEqual(p.share, 1)
        XCTAssertNil(SkillLadders.latest([p]), "a finished ladder is not the one to work on")
    }

    func testARoutineHoldsOneStepOfALadder() throws {
        let row = RoutineExercise(exerciseId: "noop:barbell-row", sets: [])
        let plain = TrainingRoutine(title: "Pull", exercises: [row], createdAt: 0, updatedAt: 0)
        let first = try XCTUnwrap(SkillLadders.placed(.pullUp, step: 0, in: plain))
        XCTAssertEqual(first.exercises.map(\.exerciseId), ["exdb:0688", "noop:barbell-row"])
        XCTAssertNil(SkillLadders.placed(.pullUp, step: 0, in: first), "it is there")
        let next = try XCTUnwrap(SkillLadders.placed(.pullUp, step: 1, in: first))
        XCTAssertEqual(next.exercises.map(\.exerciseId), ["exdb:2300", "noop:barbell-row"])
        XCTAssertNil(SkillLadders.placed(.pullUp, step: 9, in: plain))
    }

    /// The logger works with what the ladder asks for: from 8 repetitions up to its 12, and it stays there until the second day.
    func testAStepGrowsToItsMarkAndStaysThere() {
        let step = SkillLadder.pistol.steps[0]
        let plan = SkillLadders.progression(step)
        XCTAssertEqual([plan.repsMin, plan.repsMax, plan.bodyweightMaxSets], [step.reps - 4, step.reps, step.sets])
        func next(_ reps: Int) -> ProgressionPrescription {
            let done = Array(repeating: reps, count: step.sets)
            return TrainingProgressionEngine.next(configuration: plan, history: [.init(weightKg: nil, completedReps: done, targetReps: done)],
                                                  mode: .bodyweightReps)
        }
        XCTAssertEqual(next(8).reps, 9)
        XCTAssertEqual(next(step.reps).reps, step.reps)
        XCTAssertEqual(next(step.reps).setCount, step.sets, "never a further set at fewer repetitions")
    }

    func testAnExerciseWithTheWearersOwnSetsIsNeverReplaced() throws {
        var own = SkillLadders.exercise(SkillLadder.pullUp.steps[1])
        own.sets = [RoutineSetPlan(targetWeightKg: 40, repsMin: 6, repsMax: 8)]
        let row = RoutineExercise(exerciseId: "noop:barbell-row", sets: [])
        let mine = TrainingRoutine(title: "Pull", exercises: [row, own], createdAt: 0, updatedAt: 0)
        let next = try XCTUnwrap(SkillLadders.placed(.pullUp, step: 2, in: mine))
        XCTAssertEqual(next.exercises.map(\.exerciseId), ["exdb:0499", "noop:barbell-row", "exdb:2300"])
        XCTAssertEqual(next.exercises.last, own)
        XCTAssertNil(SkillLadders.placed(.pullUp, step: 1, in: mine), "the very same exercise is there")
        // The ladder's own entry moves on, the wearer's stays.
        let later = try XCTUnwrap(SkillLadders.placed(.pullUp, step: 3, in: next))
        XCTAssertEqual(later.exercises.map(\.exerciseId), ["exdb:0970", "noop:barbell-row", "exdb:2300"])
        for change in [{ $0.note = "slow" }, { $0.restSeconds = 90 }, { $0.sets[0].targetWeightKg = 5 }] as [(inout RoutineExercise) -> Void] {
            var edited = first(.pullUp)
            XCTAssertTrue(SkillLadders.isOwn(edited, SkillLadder.pullUp.steps[0]))
            change(&edited)
            XCTAssertFalse(SkillLadders.isOwn(edited, SkillLadder.pullUp.steps[0]))
        }
    }

    private func first(_ l: SkillLadder) -> RoutineExercise { SkillLadders.exercise(l.steps[0]) }

    func testTheHandstandIsHeld() {
        let last = SkillLadder.handstand.steps[SkillLadder.handstand.steps.count - 1]
        XCTAssertEqual(SkillLadders.sets(last).map(\.holdPerRepS), [10, 10, 10])
    }
}
