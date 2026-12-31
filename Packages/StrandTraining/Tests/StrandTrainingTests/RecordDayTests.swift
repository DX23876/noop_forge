import XCTest
@testable import StrandTraining

/// The one record in reach today (`RecordDay`): rare, only when rested, only with recent evidence.
final class RecordDayTests: XCTestCase {
    private let today = "2027-03-20"
    private func ago(_ n: Int) -> String { StudioDay.add(today, -n) }

    /// A rested wearer with four weeks of running, a 25:00 best and a hard 3 km that says more.
    private func runner(_ change: (inout RecordDay.Input) -> Void = { _ in }) -> RecordDay.Input {
        var i = RecordDay.Input(today: today, now: 1_000, advice: .push)
        i.charge = 80; i.sleptMin = 470; i.usualSleepMin = 460
        i.lastHard = .on(ago(5))
        i.runDays = [2, 5, 8, 11, 14, 17, 20].map(ago)
        i.runBests = [.init(distanceM: 5_000, seconds: 1_507, day: ago(120), sessionId: "old", sessions: 9)]
        i.shown = [RunShown(sessionId: "new", day: ago(5), distanceM: 3_000, seconds: 850, hard: true)]
        change(&i)
        return i
    }

    private func lifter(_ change: (inout RecordDay.Input) -> Void = { _ in }) -> RecordDay.Input {
        var i = RecordDay.Input(today: today, now: 1_000, advice: .push)
        i.charge = 80; i.sleptMin = 470; i.usualSleepMin = 460
        for d in [3, 10, 17, 24, 31] { i.sets.append(.init(exerciseId: "bench", day: ago(d), weightKg: 80, reps: 6)) }
        i.sets.append(.init(exerciseId: "bench", day: ago(3), weightKg: 80, reps: 6, left: 2))
        change(&i)
        return i
    }

    private func call(_ i: RecordDay.Input, file: StaticString = #filePath, line: UInt = #line) -> RecordCall? {
        guard case .call(let c) = RecordDay.day(i) else { XCTFail("quiet: \(RecordDay.day(i))", file: file, line: line); return nil }
        return c
    }

    func testARestedRunnerGetsARoundTime() throws {
        let c = try XCTUnwrap(call(runner()))
        guard case .run(let m, let under) = c.goal else { return XCTFail("a run") }
        XCTAssertEqual(m, 5_000)
        XCTAssertEqual(under.truncatingRemainder(dividingBy: 30), 0, "a round time")
        XCTAssertLessThan(under, 1_507)
        XCTAssertGreaterThanOrEqual(under, 1_507 * (1 - RecordDay.mostGain), "never far beyond the best")
        XCTAssertEqual(c.why, [.recentRun, .freshLegs])
        XCTAssertEqual(c.evidenceDay, ago(5))
        XCTAssertEqual(c.best, 1_507)
    }

    /// 25:07.4 shows as 25:07, so a 25:07 is no record over it.
    func testTheGoalIsInWholeSeconds() {
        var seen = 0
        for seconds in stride(from: 820.0, through: 900.0, by: 5.0) {
            let i = runner {
                $0.runBests[0].seconds = 1_507.4
                $0.shown[0].seconds = seconds
            }
            guard case .call(let c) = RecordDay.day(i), case .run(_, let under) = c.goal else { continue }
            seen += 1
            XCTAssertEqual(under, under.rounded(), "\(seconds)")
            XCTAssertNotEqual(RecordDay.outcome(c, runs: [1_507.2], sets: [], today: today)?.0, .reached, "\(seconds)")
        }
        XCTAssertGreaterThan(seen, 0)
    }

    func testTheDayIsAskedFirst() {
        let cases: [(RecordDay.Quiet, (inout RecordDay.Input) -> Void)] = [
            (.stop, { $0.stop = true }), (.unwell, { $0.unwell = true }), (.held, { $0.held = true }),
            (.waiting, { $0.waiting = true }), (.trained, { $0.trainedToday = true }),
            (.tired, { $0.advice = .easy }), (.tired, { $0.advice = .rest }), (.tired, { $0.charge = 60 }), (.tired, { $0.charge = nil }),
            (.tired, { $0.sleptMin = 330 }), (.tired, { $0.sleptMin = nil }), (.tired, { $0.usualSleepMin = 560 }), (.tired, { $0.roughNight = true }),
            (.loaded, { $0.loaded = true }), (.lighter, { $0.lighter = true }), (.planEasy, { $0.plan = .easyOrRest }),
            (.raceClose, { $0.raceDays = [StudioDay.add("2027-03-20", 10)] }), (.raceClose, { $0.raceDays = [StudioDay.add("2027-03-20", -7)] }),
            (.recentHard, { $0.lastHard = .on("2027-03-18") }), (.recentHard, { $0.lastHard = .unknown }),
        ]
        for (reason, change) in cases { XCTAssertEqual(RecordDay.day(runner(change)), .quiet(reason), "\(reason)") }
        XCTAssertNotNil(call(runner { $0.raceDays = [StudioDay.add("2027-03-20", 11)] }))
    }

    func testNoDataAndFirstWeeks() {
        var empty = RecordDay.Input(today: today, now: 0, advice: .push)
        empty.charge = 90; empty.sleptMin = 480
        XCTAssertEqual(RecordDay.day(empty), .quiet(.noData))
        XCTAssertEqual(RecordDay.day(runner { $0.runDays = Array($0.runDays.prefix(5)) }), .quiet(.noData), "five runs are too few")
        XCTAssertEqual(RecordDay.day(runner { $0.runBests[0].sessions = 2 }), .quiet(.notClose))
    }

    func testAnOldBestAloneIsNoEvidence() {
        XCTAssertEqual(RecordDay.day(runner { $0.shown = [] }), .quiet(.notClose))
        XCTAssertEqual(RecordDay.day(runner { $0.shown[0].sessionId = "old" }), .quiet(.notClose), "the record itself")
        XCTAssertEqual(RecordDay.day(runner { $0.shown[0].hard = nil }), .quiet(.notClose), "nobody knows how hard it was")
        XCTAssertEqual(RecordDay.day(runner { $0.shown[0].seconds = 960 }), .quiet(.notClose), "a slower runner than then")
    }

    func testHeatAndFullSpeedAtRisk() {
        XCTAssertEqual(RecordDay.day(runner { $0.weather = RaceConditions(temperatureC: 29, dewPointC: 18) }), .quiet(.notClose))
        XCTAssertEqual(RecordDay.day(runner { $0.noFullSpeed = true }), .quiet(.notClose))
        XCTAssertEqual(RecordDay.day(runner { $0.limited = .cardio }), .quiet(.notClose))
        XCTAssertEqual(call(runner { $0.weather = RaceConditions(temperatureC: 5, dewPointC: 2) })?.why, [.recentRun, .coolAir])
    }

    func testRareAndNeverTheSameGoalSoon() {
        let made = RecordCall(day: ago(13), goal: .lift(exerciseId: "x", weightKg: 50, reps: 5), best: 4, bestDay: nil, chance: .good, why: [], madeAt: 0)
        XCTAssertEqual(RecordDay.day(runner { $0.past = [made] }), .quiet(.recentCall))
        var older = made; older.day = ago(14)
        XCTAssertNotNil(call(runner { $0.past = [older] }))
        older.goal = .run(meters: 5_000, under: 1_500)
        XCTAssertEqual(RecordDay.day(runner { $0.past = [older] }), .quiet(.notClose))
    }

    func testTodaysCallStandsUnlessSomethingSpeaksAgainstIt() throws {
        let c = try XCTUnwrap(call(runner()))
        XCTAssertEqual(RecordDay.day(runner { $0.past = [c]; $0.shown = [] }), .call(c), "never changed afterwards")
        XCTAssertEqual(RecordDay.day(runner { $0.past = [c]; $0.trainedToday = true }), .call(c))
        XCTAssertEqual(RecordDay.day(runner { $0.past = [c]; $0.unwell = true }), .quiet(.unwell))
        XCTAssertEqual(RecordDay.day(runner { $0.past = [c]; $0.roughNight = true }), .quiet(.tired))
    }

    func testAPlansHardDayOnlyAllowsItsOwnKind() {
        XCTAssertNotNil(call(runner { $0.plan = .hard([.running]) }))
        XCTAssertEqual(RecordDay.day(runner { $0.plan = .hard([.strength]) }), .quiet(.notClose))
    }

    func testARatedSetPointsAtOneMoreRepetition() throws {
        let c = try XCTUnwrap(call(lifter()))
        XCTAssertEqual(c.goal, .lift(exerciseId: "bench", weightKg: 80, reps: 7))
        XCTAssertEqual(c.chance, .good)
        XCTAssertEqual(c.why, [.recentSet, .rested])
        XCTAssertEqual(RecordDay.day(lifter { $0.sets.removeLast() }), .quiet(.notClose), "six repetitions alone promise no seventh")
    }

    func testAHeavierSetPointsAtMoreAtTheLighterWeight() throws {
        let c = try XCTUnwrap(call(lifter { $0.sets.removeLast(); $0.sets.append(.init(exerciseId: "bench", day: "2027-03-17", weightKg: 87.5, reps: 5)) }))
        XCTAssertEqual(c.goal, .lift(exerciseId: "bench", weightKg: 80, reps: 7))
    }

    func testNeverATestedMaximum() {
        for reps in 1...2 {
            let i = lifter { x in x.sets = x.sets.map { var s = $0; s.reps = reps; return s } }
            if case .call(let c) = RecordDay.day(i), case .lift(_, _, let goal) = c.goal { XCTAssertGreaterThanOrEqual(goal, RecordDay.leastReps) }
        }
        XCTAssertEqual(RecordDay.day(lifter { x in x.sets = x.sets.map { var s = $0; s.reps = 1; return s } }), .quiet(.notClose))
    }

    func testRestBetweenTwoSessionsOfALift() {
        XCTAssertEqual(RecordDay.day(lifter { $0.sets.append(.init(exerciseId: "bench", day: "2027-03-19", weightKg: 60, reps: 5)) }), .quiet(.notClose))
        XCTAssertEqual(RecordDay.day(lifter { $0.heldExercises = ["bench"] }), .quiet(.notClose))
        XCTAssertEqual(RecordDay.day(lifter { $0.limited = .strength }), .quiet(.notClose))
    }

    func testOnesOwnBody() throws {
        let c = try XCTUnwrap(call(lifter { x in x.sets = x.sets.map { var s = $0; s.weightKg = nil; return s } }))
        XCTAssertEqual(c.goal, .bodyweight(exerciseId: "bench", reps: 7))
    }

    func testAfterwards() {
        let run = RecordCall(day: today, goal: .run(meters: 5_000, under: 1_500), best: 1_507, bestDay: nil, chance: .good, why: [], madeAt: 0)
        func out(_ t: [Double], _ day: String) -> RecordCall.Outcome? { RecordDay.outcome(run, runs: t, sets: [], today: day)?.0 }
        XCTAssertEqual(out([1_499.4], today), .reached)
        XCTAssertEqual(out([1_499.6], today), .close, "shown as 25:00, which is not under 25:00")
        XCTAssertEqual(out([1_560], today), .notToday)
        XCTAssertNil(out([1_800], today), "a jog was no attempt and the day is not over")
        XCTAssertEqual(out([], StudioDay.add(today, 1)), .notTried)
        let lift = RecordCall(day: today, goal: .lift(exerciseId: "b", weightKg: 80, reps: 7), best: 6, bestDay: nil, chance: .good, why: [], madeAt: 0)
        func lifted(_ reps: Int, _ kg: Double) -> RecordCall.Outcome? {
            RecordDay.outcome(lift, runs: [], sets: [.init(exerciseId: "b", day: today, weightKg: kg, reps: reps)], today: today)?.0
        }
        XCTAssertEqual(lifted(7, 80), .reached); XCTAssertEqual(lifted(8, 82.5), .reached)
        XCTAssertEqual(lifted(6, 80), .close); XCTAssertEqual(lifted(5, 80), .notToday); XCTAssertNil(lifted(2, 80)); XCTAssertNil(lifted(9, 70))
    }

    func testTheTallyLeavesOutWhatNobodyTried() {
        func c(_ o: RecordCall.Outcome?) -> RecordCall { RecordCall(day: today, goal: .bodyweight(exerciseId: "p", reps: 9), best: 8, bestDay: nil, chance: .even, why: [], madeAt: 0, outcome: o) }
        let t = RecordDay.tally([c(.reached), c(.close), c(.notTried), c(nil)])
        XCTAssertEqual(t.reached, 1); XCTAssertEqual(t.tried, 2)
    }

    func testTheSessionHoldsTheGoalsPaceAndWarmsUp() throws {
        let run = RecordCall(day: today, goal: .run(meters: 5_000, under: 1_500), best: 1_507, bestDay: nil, chance: .good, why: [], madeAt: 0)
        guard case .endurance(let e) = RecordDay.session(run, title: "r", weekday: .saturday).content else { return XCTFail("a run") }
        XCTAssertEqual(e.steps.first?.role, .warmup)
        let work = try XCTUnwrap(e.steps.first { $0.role == .work })
        XCTAssertEqual(work.length, .meters(5_000))
        XCTAssertEqual(work.target, .pace(fastS: 294, slowS: 300))
        let lift = RecordCall(day: today, goal: .lift(exerciseId: "b", weightKg: 80, reps: 7), best: 6, bestDay: nil, chance: .good, why: [], madeAt: 0)
        guard case .strength(let s) = RecordDay.session(lift, title: "l", weekday: .saturday).content else { return XCTFail("a lift") }
        XCTAssertEqual(s.exercises[0].sets.filter { $0.kind == .warmup }.count, 3)
        XCTAssertEqual(s.exercises[0].sets.last?.repsMin, 7)
        XCTAssertEqual(s.progression, .off, "a record moves no plan")
    }

    func testACallSurvivesItsStore() throws {
        let c = try XCTUnwrap(call(runner()))
        XCTAssertEqual(try JSONDecoder().decode(RecordCall.self, from: JSONEncoder().encode(c)), c)
    }
}
