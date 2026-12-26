import XCTest
@testable import StrandTraining

final class RunOutlookTests: XCTestCase {
    private func shown(_ m: Double, _ s: Double, _ hard: Bool?, _ id: String = "a") -> RunShown { RunShown(sessionId: id, day: "2026-12-01", distanceM: m, seconds: s, hard: hard) }
    private func profile(_ cs: Double? = nil, efforts: Int = 5) -> AthleteProfile {
        AthleteProfile(criticalSpeed: cs.map { StudioEstimate(value: $0, low: $0 * 0.97, high: $0 * 1.03, basis: .personal, observations: efforts) },
                       vo2max: StudioEstimate(value: 55, basis: .measured), computedFor: "2026-12-20")
    }
    private func rows(_ r: RunOutlook.Reading) -> [RunOutlook.Row] { if case .rows(let x, _, _) = r { return x } else { return [] } }

    func testVO2maxAloneGivesNothing() {
        XCTAssertEqual(RunOutlook.read(profile: profile(), shown: [], longestM: 12_000), .nothing)
        XCTAssertEqual(RunOutlook.read(profile: profile(3.5), shown: [], longestM: 12_000, stopped: true), .stopped)
    }

    func testTheRacePlannerAndTheForecastGiveOneTime() throws {
        let p = profile(3.6)
        for d in RunOutlook.distances {
            var race = StudioGoal(id: "r", kind: .race, dueDay: "2027-04-01", family: .running, distanceM: d)
            race.race = RaceSetup(strategy: .safe)
            let planned = try XCTUnwrap(EnduranceRace.levelTime(race, profile: p))
            let row = try XCTUnwrap(rows(RunOutlook.read(profile: p, shown: [], longestM: 30_000, race: race)).first { $0.distanceM == d })
            XCTAssertEqual(row.time, planned); XCTAssertEqual(row.goalId, "r")
        }
        // Without a race of that distance the row is the planner's time for a race with the usual answers.
        let plain = StudioGoal(id: "x", kind: .race, family: .running, distanceM: 10_000)
        XCTAssertEqual(rows(RunOutlook.read(profile: p, shown: [], longestM: 30_000))[1].time, EnduranceRace.levelTime(plain, profile: p))
    }

    func testTheBasisIsChosenOnceForBoth() {
        let p = profile(3.6), result = RunReference(distanceM: 10_000, seconds: 2_700), run = shown(5_000, 1_500, true)
        guard case .stated = RunBasis.pick(known: result, profile: p, shown: [run]),
              case .efforts(_, 5) = RunBasis.pick(known: nil, profile: p, shown: [run]),
              case .shown(_, run) = RunBasis.pick(known: nil, profile: profile(), shown: [run]) else { return XCTFail() }
        XCTAssertNil(RunBasis.pick(known: nil, profile: profile(), shown: []))
        // The race page reads the same: its ability changes with what recent runs show.
        let race = StudioGoal(id: "r", kind: .race, family: .running, distanceM: 10_000)
        XCTAssertNil(EnduranceRace.ability(race, profile: profile(), weightKg: nil))
        XCTAssertNotNil(EnduranceRace.ability(race, profile: profile(), weightKg: nil, shown: [run]))
    }

    func testADistanceFarBeyondAnythingRunHasNoTime() {
        let r = rows(RunOutlook.read(profile: profile(3.4), shown: [], longestM: 10_000))
        XCTAssertNotNil(r[0].time); XCTAssertNotNil(r[1].time); XCTAssertNotNil(r[2].time)
        XCTAssertNil(r[3].time)
        XCTAssertEqual(r[3].needsM ?? 0, 19_180, accuracy: 10)
        XCTAssertNotNil(rows(RunOutlook.read(profile: profile(3.4), shown: [], longestM: 21_000))[3].time)
    }

    func testThinEvidenceIsWideAndAnEasyRunSaysItMayBeFaster() throws {
        func width(_ t: TimeRange?) -> Double { t.map { ($0.highS - $0.lowS) / $0.valueS } ?? 0 }
        let many = rows(RunOutlook.read(profile: profile(3.6, efforts: 12), shown: [], longestM: 15_000))[1].time
        let hard = rows(RunOutlook.read(profile: profile(), shown: [shown(5_000, 1_500, true)], longestM: 15_000))[1].time
        let easy = rows(RunOutlook.read(profile: profile(), shown: [shown(5_000, 1_500, nil)], longestM: 15_000))[1].time
        XCTAssertGreaterThan(width(hard), width(many)); XCTAssertGreaterThan(width(easy), width(hard))
        XCTAssertLessThan(try XCTUnwrap(easy).valueS, try XCTUnwrap(hard).valueS)
        // An easy 5 km in 25:00 is no slower limit than itself: the range for 5 km still holds the time that was run.
        let five = try XCTUnwrap(rows(RunOutlook.read(profile: profile(), shown: [shown(5_000, 1_500, nil)], longestM: 15_000))[0].time)
        XCTAssertGreaterThan(five.highS, 1_490); XCTAssertLessThan(five.lowS, 1_400)
    }

    func testTheBestOfSeveralRunsCounts() {
        let slow = shown(10_000, 3_600, true, "slow"), quick = shown(5_000, 1_400, true, "quick")
        guard case .shown(_, let s) = RunBasis.pick(known: nil, profile: profile(), shown: [slow, quick]) else { return XCTFail() }
        XCTAssertEqual(s.sessionId, "quick")
        XCTAssertNil(RunBasis.pick(known: nil, profile: profile(), shown: [shown(500, 100, true)]), "too short to say anything")
    }

    func testDifferentRunnersGetDifferentTimes() throws {
        let t = try [2.6, 3.2, 3.9, 4.8].map { try XCTUnwrap(rows(RunOutlook.read(profile: profile($0), shown: [], longestM: 40_000))[2].time).valueS }
        XCTAssertEqual(t, t.sorted(by: >))
        XCTAssertGreaterThan(t[0] / t[3], 1.7)
    }
}

final class RunFitnessTests: XCTestCase {
    typealias R = RouteFollowerTests
    let rest = 55.0, top = 190.0

    /// A runner whose speed at 145 beats is `speed`: kilometres at different pulses, on hills and in the heat, with noise.
    private func runs(_ speeds: [(String, Double)], perMonth: Int = 6, noise: Double = 0.02, up: Double = 0, heat: (String) -> Double? = { _ in 12 }, seed: UInt64 = 1) -> [RunFitness.Run] {
        var g = R.Rng(s: seed), out: [RunFitness.Run] = []
        for (month, v) in speeds {
            for i in 0..<perMonth {
                let bpm = 145 + g.normal() * 6, load = heat(month), day = 1 + g.normal() * noise
                var pieces: [RunFitness.Piece] = [], t = 0.0
                for _ in 0..<8 {
                    let b = bpm + g.normal() * 2, flat = v * day * (b - rest) / (145 - rest)
                    let g0 = up / 1_000, cost = up > 0 ? 0.5 * PersonalGradient.everyday.paceRatio(gradient: g0) + 0.5 * PersonalGradient.everyday.paceRatio(gradient: -g0) : 1
                    let warm = 1 + RunFitness.heat(load, seconds: 1_800, usedToHeat: false)
                    let s = 1_000 / (flat / cost / warm)
                    pieces.append(.init(from: t, seconds: s, meters: 1_000, up: up / 2, down: up / 2, bpm: b)); t += s
                }
                out.append(.init(id: "\(month)-\(i)", day: String(format: "%@-%02d", month, 2 + i * 4), pieces: pieces, heatLoad: load))
            }
        }
        return out
    }
    private let months = ["2026-07", "2026-08", "2026-09", "2026-10", "2026-11", "2026-12"]
    private func read(_ r: [RunFitness.Run]) -> RunFitness.Reading? { RunFitness.read(r, today: "2026-12-26", maxHeartRate: top, restingHeartRate: rest) }

    func testKnownSpeedsComeBack() throws {
        // Several made-up courses, not one: the reading has to follow each.
        for (speeds, want) in [([2.8, 2.85, 2.9, 2.95, 3.0, 3.05], RunFitness.Direction.up), ([3.2, 3.15, 3.1, 3.05, 3.0, 2.95], .down), ([3.0, 3.0, 3.0, 3.0, 3.0, 3.0], .steady)] {
            for seed in 1...8 {
                let r = try XCTUnwrap(read(runs(Array(zip(months, speeds)), seed: UInt64(seed))))
                XCTAssertEqual(r.points.count, 6)
                for (p, v) in zip(r.points, speeds) {
                    let at = v * (r.bpm - rest) / (145 - rest)
                    XCTAssertEqual(p.speed, at, accuracy: at * 0.03, "\(want) seed \(seed)")
                    XCTAssertLessThanOrEqual(p.low, p.speed); XCTAssertGreaterThanOrEqual(p.high, p.speed)
                }
                XCTAssertEqual(r.direction, want, "seed \(seed), change \(r.change ?? 0)")
            }
        }
    }

    func testHillsAndHeatAreTakenOut() throws {
        let flat = try XCTUnwrap(read(runs(months.map { ($0, 3.0) })))
        let hilly = try XCTUnwrap(read(runs(months.map { ($0, 3.0) }, up: 28)))
        XCTAssertEqual(hilly.points[0].speed / hilly.bpm, flat.points[0].speed / flat.bpm, accuracy: 0.0006)
        // A hot summer alone is no loss of fitness.
        let summer = try XCTUnwrap(read(runs(months.map { ($0, 3.0) }, heat: { $0 < "2026-09" ? 23 : 10 })))
        XCTAssertEqual(summer.direction, .steady, "\(summer.change ?? 0)")
        XCTAssertEqual(summer.withoutWeather, 0)
    }

    func testWhatCannotBeCorrectedIsLeftOut() throws {
        var all = runs(months.map { ($0, 3.0) })
        for i in 0..<6 { all[i].heatLoad = 27 }
        for i in 6..<12 { all[i].pieces = all[i].pieces.map { var p = $0; p.up = nil; return p } }
        for i in 12..<18 { all[i].pieces = all[i].pieces.map { var p = $0; p.up = 60; p.down = 40; return p } }
        let r = try XCTUnwrap(read(all))
        for why in [RunFitness.Skipped.hot, .noHeights, .hilly] { XCTAssertEqual(r.skipped[why], 6, "\(why)") }
        XCTAssertEqual(r.points.map(\.month), ["2026-10", "2026-11", "2026-12"])
        XCTAssertGreaterThanOrEqual(r.used, 16)
    }

    func testFewRunsGiveNoPointAndFewMonthsNoDirection() throws {
        let two = try XCTUnwrap(read(runs(months.map { ($0, 3.0) }, perMonth: 2)))
        XCTAssertTrue(two.points.isEmpty); XCTAssertEqual(two.thin, months); XCTAssertNil(two.direction)
        let r = try XCTUnwrap(read(runs([("2026-11", 2.8), ("2026-12", 3.1)])))
        XCTAssertEqual(r.points.count, 2); XCTAssertNil(r.direction)
        XCTAssertNil(read([])); XCTAssertNil(read(runs([("2026-03", 3.0)])), "older than six months")
    }

    func testAScatterLargerThanTheChangeIsUnclear() throws {
        var unclear = 0
        for seed in 1...10 { if try XCTUnwrap(read(runs(Array(zip(months, [2.9, 2.93, 2.96, 2.99, 3.02, 3.05])), perMonth: 3, noise: 0.12, seed: UInt64(seed)))).direction == .unclear { unclear += 1 } }
        XCTAssertGreaterThanOrEqual(unclear, 7)
    }

    func testWithoutWeatherOnlyALargeChangeIsNamed() throws {
        let four = Array(zip(months, [3.0, 2.98, 2.96, 2.94, 2.92, 2.89]))
        XCTAssertEqual(try XCTUnwrap(read(runs(four, noise: 0.005))).direction, .down)
        XCTAssertNotEqual(try XCTUnwrap(read(runs(four, noise: 0.005, heat: { _ in nil }))).direction, .down)
    }

    func testIntervalsAndWarmUpsAreNoSteadyStretch() {
        var g = R.Rng(s: 5), pieces: [RunFitness.Piece] = [], t = 0.0
        for i in 0..<10 { let s = i % 2 == 0 ? 240.0 : 420; pieces.append(.init(from: t, seconds: s, meters: 1_000, up: 0, down: 0, bpm: 150 + g.normal())); t += s }
        XCTAssertThrowsError(try RunFitness.steady(.init(id: "i", day: "2026-12-01", pieces: pieces), maxHeartRate: top).get())
        let short = [RunFitness.Piece(from: 0, seconds: 330, meters: 1_000, up: 0, down: 0, bpm: 140)]
        XCTAssertThrowsError(try RunFitness.steady(.init(id: "s", day: "2026-12-01", pieces: short), maxHeartRate: top).get())
    }
}

final class StepBeatTests: XCTestCase {
    private func runs(_ c: [Double]) -> [StepBeat.Run] { c.enumerated().map { .init(day: StudioDay.add("2026-12-20", -3 * $0.offset), cadence: $0.element) } }

    func testTheTargetGrowsWithTheRunnerAndNeverJumps() {
        XCTAssertNil(StepBeat.usual(runs([160, 162]), today: "2026-12-20"))
        XCTAssertEqual(StepBeat.usual(runs([160, 166, 162, 95]), today: "2026-12-20"), .init(cadence: 162, runs: 3))
        var c = 155
        for _ in 0..<12 {
            let next = StepBeat.target(.init(cadence: c, runs: 5), aim: .quicker)
            XCTAssertLessThanOrEqual(Double(next), Double(c) * 1.04); XCTAssertGreaterThanOrEqual(next, c); XCTAssertLessThanOrEqual(next, 180)
            c = next
        }
        XCTAssertEqual(StepBeat.target(.init(cadence: 184, runs: 5), aim: .quicker), 184)
        XCTAssertEqual(StepBeat.target(.init(cadence: 164, runs: 5), aim: .hold), 164)
        XCTAssertEqual(StepBeat.counted(82, oneFoot: false)?.cadence, 164)
        XCTAssertEqual(StepBeat.counted(41, oneFoot: true)?.cadence, 164)
        XCTAssertNil(StepBeat.counted(41, oneFoot: false))
    }

    func testWhenItBeatsAndWhenItIsQuiet() {
        func at(_ s: Int, running: Bool = true, paused: Bool = false, cadence: Double? = nil, voice: Bool = false) -> StepBeat.Beat {
            StepBeat.now(target: 170, running: running, paused: paused, secondsInStep: s, cadence: cadence, voice: voice)
        }
        XCTAssertEqual(at(10).quiet, .settling)
        XCTAssertEqual(at(40).interval ?? 0, 60.0 / 170, accuracy: 0.0001)
        XCTAssertEqual(at(100).quiet, .listening); XCTAssertTrue(at(30 + 240 + 5).isOn)
        XCTAssertEqual(at(40, running: false).quiet, .notRunning)
        XCTAssertEqual(at(40, paused: true).quiet, .stopped)
        XCTAssertEqual(at(40, voice: true).quiet, .voice)
        XCTAssertEqual(at(40, cadence: 171).quiet, .onTarget); XCTAssertEqual(at(40, cadence: 168).quiet, .onTarget)
        XCTAssertTrue(at(40, cadence: 160).isOn)
        XCTAssertEqual(at(40, cadence: 110).quiet, .notRunning)
        XCTAssertEqual(StepBeat.now(target: 170, running: true, paused: false, secondsInStep: 40, cadence: nil, voice: false, everySecondStep: true).interval ?? 0, 120.0 / 170, accuracy: 0.0001)
    }
}

final class StrengthTestWeekTests: XCTestCase {
    let lb = 0.45359237
    private var bar: Loadable { .bar(barKg: 20, platePairsKg: [20, 15, 10, 5, 2.5, 1.25]) }
    private var pounds: Loadable { .bar(barKg: 45 * lb, platePairsKg: [45, 35, 25, 10, 5, 2.5].map { $0 * lb }) }

    /// Somebody who can lift `max` once, by Epley, and answers truthfully or off by `error` repetitions.
    private func answer(_ kg: Double, max top: Double, error: Int = 0) -> StrengthTestWeek.TestSet {
        let can = Swift.max(0, Int((30 * (top / kg - 1)).rounded(.down))), reps = min(8, Swift.max(1, can)), left = Swift.max(0, can - reps + error)
        return .init(weightKg: kg, reps: reps, left: left == 0 ? .none : left == 1 ? .one : left <= 3 ? .twoOrThree : left <= 5 ? .fourOrFive : .more)
    }

    private func week(_ ids: [String], beginner: Bool = false) -> StrengthTestWeek {
        StrengthTestWeek.make(lifts: ids.map { (.init(exerciseId: $0, large: true), $0) }, days: ["2026-12-21", "2026-12-23", "2026-12-25"], beginner: beginner)!
    }

    private func test(_ gear: Loadable, max: Double, error: Int = 0, beginner: Bool = false) -> (sets: [StrengthTestWeek.TestSet], out: StrengthTestWeek.Suggestion) {
        var w = week(["squat"], beginner: beginner)
        let lift = w.days[0].lifts[0]
        while case .set(let kg, let reps, _, _) = w.step(lift, gear: gear) {
            XCTAssertEqual(reps, 8)
            XCTAssertTrue(w.add(answer(kg, max: max, error: error), to: "squat", day: "2026-12-21"))
        }
        return (w.records[0].sets, w.suggestion("squat", reps: 10, gear: gear)!)
    }

    func testDifferentPeopleGetTheirOwnWeights() {
        var last = 0.0
        for top in [30.0, 45, 60, 80] {
            let (sets, s) = test(bar, max: top)
            XCTAssertLessThanOrEqual(sets.count, 5)
            // Nobody comes near a maximum, and the weight for ten repetitions leaves two or more.
            XCTAssertLessThanOrEqual(sets.map(\.weightKg).max()!, top * 0.85)
            XCTAssertLessThanOrEqual(s.weightKg, top / (1 + 12.0 / 30) + 0.01, "max \(top)")
            XCTAssertGreaterThanOrEqual(s.weightKg, last); last = s.weightKg
            XCTAssertEqual(s.weightKg.truncatingRemainder(dividingBy: 2.5), 0, accuracy: 0.001)
        }
        XCTAssertGreaterThan(last, 45)
    }

    func testWhoSaysMoreThanIsTrueStillStaysBelowTheirMaximum() {
        for top in [45.0, 70, 100] { XCTAssertLessThanOrEqual(test(bar, max: top, error: 2).out.weightKg, top * 0.80) }
        XCTAssertLessThanOrEqual(test(bar, max: 60, beginner: true).out.weightKg, test(bar, max: 60).out.weightKg)
    }

    func testPoundsUsePlatesThatExist() {
        let s = test(pounds, max: 70).out, inPounds = s.weightKg / lb
        XCTAssertEqual(inPounds.truncatingRemainder(dividingBy: 5), 0, accuracy: 0.001)
        XCTAssertEqual((s.platesPerSideKg ?? []).reduce(0, +) * 2 + 45 * lb, s.weightKg, accuracy: 0.001)
        let bells = Loadable.list([5, 7.5, 12.5, 20])
        XCTAssertTrue([5, 7.5, 12.5, 20].contains(test(bells, max: 26).out.weightKg))
        XCTAssertEqual(bells.down(to: 3), 5); XCTAssertNil(bells.next(above: 20))
        XCTAssertEqual(Loadable.steps(5).lightest, 5); XCTAssertEqual(Loadable.steps(5).next(above: 5), 10)
    }

    /// Dumbbells of 5, 10 and 20 kg: the next one there is may be twice as heavy.
    func testTheNextWeightIsNeverOneTheLastSetDoesNotSupport() {
        let gears = [Loadable.list([5, 10, 20]), .steps(5), .steps(2.5), .steps(10), bar]
        for gear in gears { for large in [true, false] { for tenth in 60...800 { for error in [0, 1] {
            let top = Double(tenth) / 10
            var w = StrengthTestWeek.make(lifts: [(.init(exerciseId: "x", large: large), nil)], days: ["2026-12-21"], beginner: false)!
            guard gear.lightest < top / 1.3 else { continue }
            while case .set(let kg, _, let number, _) = w.step(w.days[0].lifts[0], gear: gear) {
                // The one exception: 2.5 kg more for the legs and the back, which matters only below 7.5 kg.
                if number > 1, !(large && kg <= 7.5) { XCTAssertLessThan(kg, top, "\(gear) max \(top), set \(number)") }
                guard w.add(answer(kg, max: top, error: error), to: "x", day: "2026-12-21") else { return XCTFail() }
            }
            let sets = w.records[0].sets, s = w.suggestion("x", reps: 10, gear: gear)!
            XCTAssertLessThanOrEqual(s.weightKg, top)
            if sets.last!.left == .more || sets.last!.left == .fourOrFive { XCTAssertTrue(s.atLeast) }
        } } } }
        var w = week(["raise"])
        _ = w.add(.init(weightKg: 5, reps: 8, left: .fourOrFive), to: "raise", day: "2026-12-21")
        XCTAssertEqual(w.step(w.days[0].lifts[0], gear: .list([5, 10, 20])), .done, "8 x 10 kg would be more than the most this set allows")
        for (large, next) in [(true, StrengthTestWeek.Step.set(weightKg: 5, reps: 8, number: 2, first: false)), (false, .done)] {
            var m = StrengthTestWeek.make(lifts: [(.init(exerciseId: "press", large: large), nil)], days: ["2026-12-21"], beginner: true)!
            _ = m.add(.init(weightKg: 2.5, reps: 8, left: .more), to: "press", day: "2026-12-21")
            XCTAssertEqual(m.step(m.days[0].lifts[0], gear: .steps(2.5)), next, "a leg press that begins at 2.5 kg goes on")
        }
        for (kg, gear) in [(5.0, Loadable.steps(2.5)), (10, .steps(5))] {
            var far = StrengthTestWeek.make(lifts: [(.init(exerciseId: "raise", large: false), nil)], days: ["2026-12-21"], beginner: true)!
            _ = far.add(.init(weightKg: kg, reps: 8, left: .more), to: "raise", day: "2026-12-21")
            XCTAssertEqual(far.step(far.days[0].lifts[0], gear: gear), .done, "half as much again can be more than the maximum")
        }
    }

    /// Five repetitions on the heavy day and ten on the other are two weights, and last week stays as it was trained.
    func testAConfirmedWeightIsFittedToEachRange() {
        func lift(_ id: String, _ day: TrainingWeekday, _ reps: Int) -> StudioSession {
            StudioSession(id: id, family: .strength, effort: .steady, title: id, weekday: day, minutes: 40, content: .strength(StudioStrength(exercises: [
                StudioExercise(exerciseId: "squat", sets: [StudioSet(kind: .working, repsMin: reps, repsMax: reps, weightKg: 30)])])))
        }
        let plan = StudioPlan(id: "p", title: "x", goals: StudioGoalStack([]), availability: StudioAvailability(days: []), setup: StudioSetup(), startDay: "2026-12-14",
                              phases: [StudioPhase(kind: .base, weeks: 4, template: [lift("heavy", .monday, 5), lift("light", .thursday, 10)])], createdAt: 1)
        var w = week(["squat"])
        for kg in [40.0, 50] { _ = w.add(.init(weightKg: kg, reps: 8, left: kg == 50 ? .twoOrThree : .more), to: "squat", day: "2026-12-21") }
        w.confirmed["squat"] = 50; w.confirmedReps = ["squat": 5]
        let out = w.applied(to: plan, today: "2026-12-22", now: 5) { _ in self.bar }
        func kg(_ week: Int) -> [Double?] { out.week(week).map { if case .strength(let c) = $0.content { return c.exercises[0].sets[0].weightKg }; return nil } }
        XCTAssertEqual(kg(0), [30, 30]); XCTAssertEqual(kg(1), [30, 42.5], "Monday is over"); XCTAssertEqual(kg(2), [50, 42.5]); XCTAssertEqual(kg(3), [50, 42.5])
    }

    func testPainEndsAnExerciseWithoutAWeight() {
        var w = week(["squat", "press"])
        _ = w.add(.init(weightKg: 20, reps: 8, left: .more), to: "squat", day: "2026-12-21")
        w.hurt("squat", day: "2026-12-21")
        XCTAssertEqual(w.step(w.days[0].lifts[0], gear: bar), .stoppedForPain)
        XCTAssertNil(w.suggestion("squat", reps: 10, gear: bar))
        w.undo("squat")
        guard case .set = w.step(w.days[0].lifts[0], gear: bar) else { return XCTFail() }
        XCTAssertFalse(w.add(.init(weightKg: 20, reps: 8, left: .more), to: "unknown", day: "2026-12-21"))
        XCTAssertFalse(w.add(.init(weightKg: .nan, reps: 8, left: .more), to: "press", day: "2026-12-21"))
    }

    func testTheWeekSpreadsMusclesAndWaitsForMissedDays() {
        let lifts = [("squat", "quads"), ("bench", "chest"), ("row", "back"), ("legpress", "quads"), ("incline", "chest"), ("pulldown", "back"), ("squat", "quads")]
        var w = StrengthTestWeek.make(lifts: lifts.map { (.init(exerciseId: $0.0, large: true), $0.1) }, days: ["2026-12-25", "2026-12-21", "2026-12-23"], beginner: true)!
        XCTAssertEqual(w.days.map(\.day), ["2026-12-21", "2026-12-23", "2026-12-25"])
        XCTAssertEqual(w.days.flatMap(\.lifts).count, 6)
        for d in w.days { XCTAssertEqual(Set(d.lifts.map { id in lifts.first { $0.0 == id.exerciseId }!.1 }).count, d.lifts.count) }
        let gear: (String) -> Loadable = { _ in self.bar }
        guard case .today(let d) = w.standing(today: "2026-12-22", gear: gear) else { return XCTFail() }
        XCTAssertEqual(d.day, "2026-12-21")
        for l in d.lifts { _ = w.add(.init(weightKg: 40, reps: 8, left: .twoOrThree), to: l.exerciseId, day: "2026-12-22") }
        XCTAssertEqual(w.standing(today: "2026-12-22", gear: gear), .next(day: "2026-12-23"))
        guard case .today(let e) = w.standing(today: "2026-12-23", gear: gear) else { return XCTFail() }
        XCTAssertEqual(e.day, "2026-12-23")
        for l in w.days.flatMap(\.lifts) where !w.isDone(l, gear: bar) { w.hurt(l.exerciseId, day: "2026-12-25") }
        XCTAssertEqual(w.standing(today: "2026-12-26", gear: gear), .finished)
        let logged = w.workout(day: "2026-12-22", title: "Test", id: UUID(), startedAt: 100, endedAt: 2_000)
        XCTAssertEqual(logged?.exercises.count, d.lifts.count)
        XCTAssertEqual(logged?.exercises.first?.sets.first?.effort?.scale, .rir)
        XCTAssertNil(w.workout(day: "2026-12-20", title: "Test", id: UUID(), startedAt: 100, endedAt: 2_000))
    }
}
