import XCTest
@testable import StrandTraining

/// A saved plan opened again on the board (item 6 of the 2026-12-08 plan): the change is saved over the plan, its
/// sessions keep their ids, the weights the sessions taught stay, and the board remembers why each exercise is there.
final class PlanBoardMemoryTests: XCTestCase {

    private var library: [TrainingExercise] { TrainingStarterCatalog.exercises + BundledExerciseCatalog.exercises }

    private func request(days: Int, minutes: Int = 60) -> PlanRequest {
        PlanRequest(daysPerWeek: days, equipment: Set(library.flatMap(\.equipmentIds)), experience: .intermediate,
                    emphasis: .balanced, minutesPerSession: minutes, weightStepKg: 2.5, title: "Mein Plan")
    }

    private func saved() -> (program: TrainingProgram, routines: [TrainingRoutine]) {
        var built = PlanBuilder.build(request(days: 3), exercises: library, now: 0)
        built.program.isActive = true
        var routines = built.routines
        // Progression already wrote a target weight into the first work set of the first exercise.
        if let set = routines[0].exercises[0].sets.firstIndex(where: { $0.phase == .work }) {
            routines[0].exercises[0].sets[set].targetWeightKg = 82.5
        }
        return (built.program, routines)
    }

    func testAChangedPlanKeepsItsIdItsFollowingAndItsSessionIds() {
        let old = saved()
        let draft = PlanBuilder.draft(request(days: 3, minutes: 45), exercises: library, now: 100)
        let memory = PlanBoardMemory.of(request(days: 3, minutes: 45), draft: draft)
        let replaced = PlanBuilder.replacing(old.program, routines: old.routines, with: draft, memory: memory, now: 100)

        XCTAssertEqual(replaced.program.id, old.program.id)
        XCTAssertTrue(replaced.program.isActive)
        XCTAssertEqual(replaced.program.createdAt, old.program.createdAt)
        XCTAssertEqual(Set(replaced.routines.map(\.id)), Set(old.routines.map(\.id)))
        let scheduled = Set(replaced.program.schedule.values.flatMap { $0 })
        XCTAssertEqual(scheduled, Set(replaced.routines.map(\.id)), "the week names only the plan's own sessions")
        XCTAssertTrue(replaced.routines.allSatisfy { $0.programId == old.program.id })
        XCTAssertEqual(replaced.program.origin.board?.minutes, 45)
    }

    func testAWeightTheSessionsTaughtStaysWithItsExercise() {
        let old = saved()
        let draft = PlanBuilder.draft(request(days: 3, minutes: 45), exercises: library, now: 100)
        let replaced = PlanBuilder.replacing(old.program, routines: old.routines, with: draft, memory: nil, now: 100)
        let before = old.routines[0].exercises[0]
        guard let after = replaced.routines.first(where: { $0.id == old.routines[0].id })?
            .exercises.first(where: { $0.exerciseId == before.exerciseId }) else {
            return XCTFail("the first exercise stays in its session when only the minutes change")
        }
        XCTAssertEqual(after.id, before.id)
        XCTAssertEqual(after.sets.first { $0.phase == .work }?.targetWeightKg, 82.5)
    }

    func testTheReasonsFollowTheKeptEntries() {
        let old = saved()
        var changed = request(days: 3, minutes: 45)
        changed.focus = [.back]
        changed.spare = [.knee]
        let draft = PlanBuilder.draft(changed, exercises: library, now: 100)
        let memory = PlanBoardMemory.of(changed, draft: draft)
        let replaced = PlanBuilder.replacing(old.program, routines: old.routines, with: draft, memory: memory, now: 100)
        let entries = Set(replaced.routines.flatMap { $0.exercises.map(\.id.uuidString) })
        let reasons = replaced.program.origin.board?.reasons ?? [:]
        XCTAssertFalse(reasons.isEmpty)
        XCTAssertTrue(Set(reasons.keys).isSubset(of: entries), "every reason names an entry the saved plan has")
    }

    func testFewerDaysDropTheLastSessionsAndKeepTheFirst() {
        let old = saved()
        let draft = PlanBuilder.draft(request(days: 2), exercises: library, now: 100)
        let replaced = PlanBuilder.replacing(old.program, routines: old.routines, with: draft, memory: nil, now: 100)
        let oldOrder = TrainingProgramEditing.inWeekOrder(old.routines, schedule: old.program.schedule).map(\.id)
        XCTAssertEqual(replaced.routines.count, 2)
        XCTAssertTrue(Set(replaced.routines.map(\.id)).isSubset(of: Set(oldOrder.prefix(2))))
    }

    func testTheMemoryTravelsInTheOriginAndOldPlansStillRead() throws {
        var origin = TrainingProgramOrigin.builder
        origin.board = PlanBoardMemory(minutes: 45, experience: .beginner, focus: [.back],
                                       reasons: ["x": .spares(.knee)], coachMessage: "Knie zwickt")
        let data = try JSONEncoder().encode(origin)
        XCTAssertEqual(try JSONDecoder().decode(TrainingProgramOrigin.self, from: data), origin)
        let old = try JSONDecoder().decode(TrainingProgramOrigin.self, from: Data(#"{"kind":"builder"}"#.utf8))
        XCTAssertNil(old.board)
    }

    func testOnlyAPlanTheBuilderMadeIsRebuilt() {
        var program = TrainingProgram(title: "x")
        program.origin = .builder
        XCTAssertTrue(PlanBoardMemory.rebuilds(program))
        program.origin.board = PlanBoardMemory(templateId: "stronglifts-5x5")
        XCTAssertFalse(PlanBoardMemory.rebuilds(program))
        program.origin = .own
        XCTAssertFalse(PlanBoardMemory.rebuilds(program))
        XCTAssertTrue(PlanBoardMemory.rebuilds(PlanBoardMemory.madeOwn(program)))
    }

    func testReopeningReadsTheAnswersBack() {
        let old = saved()
        var program = old.program
        program.origin.board = PlanBoardMemory(minutes: 45, experience: .advanced, focus: [.back])
        let again = PlanBoardMemory.request(for: program, spare: [.knee], equipment: [], fallbackStepKg: 2.5)
        XCTAssertEqual(again.minutesPerSession, 45)
        XCTAssertEqual(again.experience, .advanced)
        XCTAssertEqual(again.focus, [.back])
        XCTAssertEqual(again.spare, [.knee])
        XCTAssertEqual(again.daysPerWeek, 3)
    }
}
