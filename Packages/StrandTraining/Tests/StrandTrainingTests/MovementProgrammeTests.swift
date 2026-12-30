import XCTest
@testable import StrandTraining

final class MovementProgrammeTests: XCTestCase {
    private let catalogue = Dictionary(uniqueKeysWithValues: BundledExerciseCatalog.exercises.map { ($0.id, $0) })

    func testEveryDrillIsAnExerciseWithAFigureAndItsOwnSteps() throws {
        for p in MovementProgrammes.all {
            for d in p.drills {
                let id = try XCTUnwrap(d.exerciseId)
                let exercise = try XCTUnwrap(catalogue[id], id)
                XCTAssertNotNil(exercise.mediaId, "\(id) has no figure")
                XCTAssertEqual(exercise.equipmentIds, ["bodyweight"], id)
                XCTAssertNotNil(ExerciseInstructions.table(code: "de")[id], "\(id) has no steps in the app's languages")
            }
        }
    }

    func testIdsAndNamesAreUniqueAndReadBack() {
        let all = MovementProgrammes.all
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(Set(all.map(\.title)).count, all.count)
        for p in all {
            let s = p.session(weekday: .tuesday)
            XCTAssertEqual(MovementProgrammes.named(s), p)
            XCTAssertNil(MovementProgrammes.extraKind(s))
            XCTAssertNil(StudioSessionTitle.match(s))
            XCTAssertEqual(s.family, .mobility)
            XCTAssertFalse(s.countsTowardDayLimit)
        }
    }

    func testDosesFollowTheGuidance() {
        for p in MovementProgrammes.all {
            for d in p.drills {
                XCTAssertTrue((20...60).contains(d.seconds), "\(p.id) \(d.seconds)")
                XCTAssertGreaterThan(d.ready ?? 0, 0)
                XCTAssertLessThanOrEqual(d.seconds * d.rounds, 120, p.id)
            }
        }
        // Held stretches of the long programme reach a minute per muscle and side.
        for d in MovementProgrammes.programme("whole-body-stretch")!.drills where d.exerciseId != "exdb:1403" {
            XCTAssertEqual(d.seconds * d.rounds, 60)
        }
        // No warm-up holds a stretch.
        let held: Set<String> = ["1407", "0613", "1424", "2567", "1548", "1494", "1346", "0669", "0643", "1405", "1403"]
        for p in MovementProgrammes.all where p.moment == .beforeTraining || p.moment == .beforeRun {
            XCTAssertTrue(held.isDisjoint(with: p.drills.compactMap { $0.exerciseId?.replacingOccurrences(of: "exdb:", with: "") }), p.id)
        }
    }

    func testShortOnesAreFiveToTenMinutes() {
        for p in MovementProgrammes.all where p.moment != nil {
            XCTAssertTrue((4...10).contains(p.minutes), "\(p.id) \(p.minutes)")
        }
        XCTAssertGreaterThan(MovementProgrammes.programme("whole-body-stretch")!.minutes, 10)
    }

    func testTheFilter() {
        XCTAssertEqual(MovementProgrammes.list(kind: nil).count, MovementProgrammes.all.count)
        for kind in MovementProgramme.Kind.allCases {
            let list = MovementProgrammes.list(kind: kind)
            XCTAssertFalse(list.isEmpty)
            XCTAssertTrue(list.allSatisfy { $0.kind == kind })
            let short = MovementProgrammes.list(kind: kind, length: .upTo10), long = MovementProgrammes.list(kind: kind, length: .longer)
            XCTAssertEqual(short.count + long.count, list.count)
        }
    }

    func testEveryAreaHasAShortProgramme() {
        for area in MovementArea.allCases {
            let p = MovementProgrammes.short(for: [area])
            XCTAssertNotNil(p, area.rawValue)
            XCTAssertTrue(p?.isShort ?? false)
        }
        XCTAssertNil(MovementProgrammes.short(for: []))
        XCTAssertEqual(MovementProgrammes.short(for: [.hamstrings])?.id, "legs")
        XCTAssertEqual(MovementProgrammes.short(for: [.shoulders, .upperBack])?.id, "shoulders")
    }

    // MARK: The guided run

    func testGetReadyChangeSidesAndAgainStandBetweenTheDrills() {
        let session = StudioSession(id: "x", family: .mobility, effort: .recovery, title: "t", weekday: .monday, minutes: 3, content: .mobility([
            StudioDrill(exerciseId: "a", seconds: 30, perSide: true, rounds: 2, ready: 8), StudioDrill(exerciseId: "b", seconds: 40, ready: 8),
        ]))
        let steps = GuidedScript.make(session: session, profile: nil)
        XCTAssertEqual(steps.compactMap(\.cueKey), ["get-ready", "change-sides", "again", "change-sides", "get-ready"])
        XCTAssertEqual(steps.filter { !$0.isReady && $0.startCue != .done }.map(\.side), [0, 1, 0, 1, nil])
        XCTAssertEqual(steps.first?.startCue, .start)
        XCTAssertEqual(GuidedScript.duration(of: steps).seconds, 4 * 38 + 48)

        var player = GuidedPlayer(steps: steps)
        XCTAssertEqual(player.stepCount, 5)
        XCTAssertEqual(player.drill?.number, 1); XCTAssertEqual(player.drill?.count, 2)
        XCTAssertEqual(player.nextDrill?.exerciseId, "b")
        _ = player.skip()
        XCTAssertEqual(player.skippedSteps, 0, "skipping the seconds before a drill leaves nothing out")
        XCTAssertFalse(player.step?.isReady ?? true)
        _ = player.skip()
        XCTAssertEqual(player.skippedSteps, 1)
        while player.step?.exerciseId == "a" { _ = player.skip() }
        XCTAssertEqual(player.drill?.number, 2)
        XCTAssertNil(player.nextDrill)
    }

    func testEveryProgrammeTakesTheMinutesItSays() {
        for p in MovementProgrammes.all {
            let steps = GuidedScript.make(session: p.session(weekday: .monday), profile: nil)
            let seconds = GuidedScript.duration(of: steps).seconds
            XCTAssertLessThanOrEqual(abs(seconds - p.minutes * 60), 30, p.id)
        }
    }

    // MARK: The block after a Studio session

    func testABlockFitsItsMinutes() {
        for kind in MovementProgramme.Kind.allCases {
            for minutes in StudioMovementExtra.minuteChoices {
                for family in [PlannedDay.Family.strength, .running] {
                    let drills = MovementProgrammes.block(kind, minutes: minutes, after: family)
                    XCTAssertFalse(drills.isEmpty)
                    XCTAssertLessThanOrEqual(StudioDuration.drillSeconds(drills), Double(minutes * 60))
                    XCTAssertGreaterThan(StudioDuration.drillSeconds(drills), Double(minutes * 60) * 0.6, "\(kind) \(minutes)")
                    XCTAssertEqual(Set(drills.map(\.exerciseId)).count, drills.count)
                }
            }
        }
        XCTAssertTrue(MovementProgrammes.block(.core, minutes: 10, after: .strength, spared: { _ in true }).isEmpty)
    }

    func testTheSolverAddsTheBlockInsideTheDaysMinutes() throws {
        for persona in StudioPersonaBankTests.personas where StudioMovementExtra.offered(persona.request.goals) && !persona.request.limits.stop {
            let plain = PlanSolver.solve(persona.request, catalog: PlanSolverTests.library)
            XCTAssertTrue(plain.allSatisfy { c in c.plan.week(0).allSatisfy { MovementProgrammes.extraKind($0) == nil } })
            var request = persona.request
            request.setup.movementExtra = StudioMovementExtra(kind: .stretching, minutes: 10)
            for c in PlanSolver.solve(request, catalog: PlanSolverTests.library) {
                XCTAssertEqual(c.plan.availability, persona.request.availability)
                for week in 0..<min(4, c.plan.totalWeeks) {
                    let sessions = c.plan.week(week)
                    let extras = sessions.filter { MovementProgrammes.extraKind($0) != nil }
                    XCTAssertLessThanOrEqual(extras.count, StudioMovementExtra.days)
                    for e in extras {
                        XCTAssertLessThanOrEqual(e.minutes, 10)
                        XCTAssertTrue(sessions.contains { $0.weekday == e.weekday && $0.id != e.id }, "never alone on a rest day")
                        XCTAssertFalse(sessions.contains { $0.weekday == e.weekday && $0.isRace })
                    }
                }
            }
        }
    }

    func testTheWeekGetsItsBlocksStrengthDaysFirstAndNoCoreBeforeARace() {
        func run(_ id: String, _ day: TrainingWeekday) -> StudioSession {
            StudioSession(id: id, family: .running, effort: .easy, title: "Easy run", weekday: day, minutes: 30,
                          content: .endurance(StudioEndurance(steps: [StudioStep(id: "m", role: .steady, length: .seconds(1800))])))
        }
        let lift = StudioSession(id: "l", family: .strength, effort: .steady, title: "Full body", weekday: .friday, minutes: 45,
                                 content: .strength(StudioStrength(exercises: [])))
        let days = TrainingWeekday.allCases.map { StudioAvailability.Day(weekday: $0, minutes: 60) }
        let week = [run("a", .monday), run("b", .tuesday), run("c", .wednesday), lift]
        let extra = StudioMovementExtra(kind: .stretching, minutes: 10)
        let out = extra.added(to: week, availability: StudioAvailability(days: days), phase: .base)
        XCTAssertEqual(out.filter { $0.family == .mobility }.map(\.weekday), [.monday, .tuesday, .friday])
        XCTAssertEqual(out.last?.id, "l-extra")
        let tight = StudioAvailability(days: [.init(weekday: .monday, minutes: 32)])
        XCTAssertEqual(extra.added(to: [run("a", .monday)], availability: tight, phase: .base).count, 1, "no room, no block")
        let core = StudioMovementExtra(kind: .core, minutes: 10)
        XCTAssertEqual(core.added(to: week, availability: StudioAvailability(days: days), phase: .taper), week)
    }

    func testOlderSetupsAndDrillsDecode() throws {
        let setup = try JSONEncoder().encode(StudioSetup())
        XCTAssertFalse(String(decoding: setup, as: UTF8.self).contains("movementExtra"))
        XCTAssertNil(try JSONDecoder().decode(StudioSetup.self, from: setup).movementExtra)
        let drill = Data(#"{"key":"cat-cow","seconds":45,"perSide":true,"rounds":1}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(StudioDrill.self, from: drill).ready)
    }
}

final class MovementCheckTests: XCTestCase {
    private func check(_ day: String, wall: (Double, Double) = (10, 10), leg: (Double, Double) = (2, 2), arms: Double = 8, squat: Double = 2) -> MovementCheck {
        MovementCheck(day: day, results: [
            .init(test: .kneeToWall, left: wall.0, right: wall.1), .init(test: .legRaise, left: leg.0, right: leg.1),
            .init(test: .armsOverhead, left: arms), .init(test: .deepSquat, left: squat),
        ])
    }

    func testOnlyOwnEarlierValuesAreComparedAndTheRulerHasItsSlack() {
        let first = check("2026-11-01"), second = check("2026-12-01", wall: (11.5, 12), arms: 5)
        XCTAssertNil(MovementCheckup.compare(.kneeToWall, in: first, history: [first, second]).left?.change)
        let c = MovementCheckup.compare(.kneeToWall, in: second, history: [first, second])
        XCTAssertEqual(c.left?.change, .same); XCTAssertEqual(c.right?.change, .further)
        XCTAssertEqual(c.right?.beforeDay, "2026-11-01")
        XCTAssertEqual(MovementCheckup.compare(.armsOverhead, in: second, history: [first]).left?.change, .further, "a smaller gap is further")
        XCTAssertEqual(MovementCheckup.compare(.legRaise, in: check("2026-12-01", leg: (1, 3)), history: [first]).left?.change, .less)
    }

    func testDueAfterFourWeeksAndNeverBeforeTheFirst() {
        XCTAssertFalse(MovementCheckup.isDue([], today: "2026-12-31"))
        let checks = [check("2026-12-03")]
        XCTAssertEqual(MovementCheckup.due(after: checks), "2026-12-31")
        XCTAssertFalse(MovementCheckup.isDue(checks, today: "2026-12-30"))
        XCTAssertTrue(MovementCheckup.isDue(checks, today: "2026-12-31"))
    }

    func testAPainfulTestKeepsNoValueAndSuggestsNothingForItsAreas() {
        let r = MovementResult(test: .legRaise, left: 1, right: 1, hurt: true)
        XCTAssertNil(r.left); XCTAssertTrue(r.isComplete)
        let c = MovementCheck(day: "2026-12-01", results: [r, .init(test: .kneeToWall, left: 9, right: 9)])
        XCTAssertEqual(MovementFocus.areas([c]), [.ankles])
        XCTAssertNil(MovementFocus.suggestion([MovementCheck(day: "2026-12-01", results: [r])]))
    }

    func testTheOrderOfTheAreas() {
        XCTAssertEqual(MovementFocus.areas([]), [])
        let first = check("2026-11-01")
        XCTAssertEqual(MovementFocus.areas([first, check("2026-12-01", leg: (2, 1))]).first, .hamstrings, "less than last time first")
        XCTAssertEqual(MovementFocus.areas([check("2026-12-01", wall: (8, 11))]).first, .ankles, "then an uneven pair")
        XCTAssertEqual(MovementFocus.areas([check("2026-12-01", wall: (12, 12), leg: (3, 3), arms: 18, squat: 3)]).first, .shoulders)
        XCTAssertEqual(MovementFocus.suggestion([check("2026-12-01", wall: (12, 12), leg: (3, 3), arms: 18, squat: 3)])?.id, "shoulders")
    }

    func testValuesOffTheScaleAndUnfinishedTestsAreNotKept() {
        XCTAssertNil(MovementResult(test: .kneeToWall, left: 90, right: 10).left)
        XCTAssertNil(MovementResult(test: .deepSquat, left: 4).left)
        XCTAssertNil(MovementResult(test: .armsOverhead, left: .nan).left)
        XCTAssertEqual(MovementCheck(day: "2026-12-01", results: [.init(test: .kneeToWall, left: 9)]).results, [])
    }

    func testTheWeekKeepsProgrammesOnTheirDays() {
        var week = MovementWeek()
        week.set("desk", [.monday, .thursday]); week.set("nope", [.monday]); week.set("before-bed", [.monday])
        XCTAssertEqual(week.kept.map(\.id), ["desk", "before-bed"])
        XCTAssertEqual(week.on("2026-12-28").map(\.id), ["desk", "before-bed"])
        XCTAssertEqual(week.on("2026-12-31").map(\.id), ["desk"])
        week.set("desk", [])
        XCTAssertEqual(week.kept.map(\.id), ["before-bed"])
    }
}
