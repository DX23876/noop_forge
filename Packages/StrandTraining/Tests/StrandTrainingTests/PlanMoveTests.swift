import XCTest
@testable import StrandTraining

final class PlanMoveTests: XCTestCase {
    /// Monday 2026-12-14.
    private let monday = "2026-12-14"
    private func day(_ n: Int) -> String { StudioDay.add(monday, n) }

    private func run(_ id: String, _ day: TrainingWeekday, _ minutes: Int = 40, effort: StudioEffort = .easy, key: Bool = false, reasons: [StudioReason] = [], after: String? = nil,
                     family: PlannedDay.Family = .running) -> StudioSession {
        StudioSession(id: id, family: family, effort: effort, title: id, weekday: day, startMinute: 420, minutes: minutes, isKey: key,
                      content: .endurance(StudioEndurance(steps: [StudioStep(id: "m", role: .steady, length: .seconds(minutes * 60), target: .effort(effort))])), reasons: reasons, brickAfter: after)
    }
    private func plan(_ template: [StudioSession], days: [TrainingWeekday] = TrainingWeekday.allCases, minutes: Int = 180) -> StudioPlan {
        StudioPlan(title: "T", goals: StudioGoalStack([StudioGoal(id: "g", kind: .endurance)]),
                   availability: StudioAvailability(days: days.map { .init(weekday: $0, minutes: minutes) }), setup: StudioSetup(), startDay: monday,
                   phases: [StudioPhase(kind: .base, weeks: 3, template: template)], createdAt: 0)
    }
    private func ids(_ p: StudioPlan, _ n: Int) -> [String] { p.sessions(on: day(n)).map(\.id) }

    /// Hard on Tuesday and Friday, easy on Wednesday, the long one on Sunday.
    private var usual: StudioPlan {
        plan([run("hard1", .tuesday, effort: .hard), run("easy", .wednesday), run("hard2", .friday, effort: .hard), run("long", .sunday, 100, key: true, reasons: [.keyLongSession])])
    }

    func testAFreeDayAndTheWeeksAfterStayAsTheyWere() throws {
        let p = usual, o = try PlanMove.options(p, from: day(2), to: day(3), today: monday)
        XCTAssertEqual(o.map(\.way), [.move]); XCTAssertEqual(o[0].warnings, [])
        let q = PlanMove.apply(o[0], to: p, now: 5)
        XCTAssertEqual(ids(q, 2), []); XCTAssertEqual(ids(q, 3), ["easy"])
        XCTAssertNil(q.sessions(on: day(3))[0].startMinute, "the hour was for the other day")
        XCTAssertEqual(q.week(1), p.week(1)); XCTAssertEqual(q.phases, p.phases)
    }

    func testWhatFollowsIsToldForEachWay() throws {
        let p = usual, o = try PlanMove.options(p, from: day(1), to: day(4), today: monday)
        XCTAssertEqual(Set(o.map(\.way)), [.swap, .push, .join])
        let by = Dictionary(uniqueKeysWithValues: o.map { ($0.way, $0) })
        XCTAssertEqual(by[.join]?.warnings.map(\.kind).sorted { $0.rawValue < $1.rawValue }, [.twoHardOnOneDay, .twoSessions])
        XCTAssertEqual(by[.push]?.warnings, [.init(kind: .hardBackToBack, days: [day(4), day(5)])])
        XCTAssertEqual(by[.push]?.steps, [.init(id: "hard1", from: day(1), to: day(4)), .init(id: "hard2", from: day(4), to: day(5))])
        XCTAssertEqual(o.first?.way, .swap); XCTAssertEqual(o.first?.warnings, [])
        let q = PlanMove.apply(o[0], to: p, now: 5)
        XCTAssertEqual(ids(q, 1), ["hard2"]); XCTAssertEqual(ids(q, 4), ["hard1"])
        XCTAssertEqual(q.sessions(on: day(1))[0].reasons, [.dayChosen], "only the one the wearer moved is theirs")
    }

    func testAHardDayOfTheNextWeekCounts() throws {
        let p = plan([run("hard", .monday, effort: .hard), run("easy", .sunday)])
        let o = try PlanMove.options(p, from: day(0), to: day(6), today: monday)
        XCTAssertEqual(o.first { $0.way == .swap }?.warnings, [.init(kind: .hardBackToBack, days: [day(6), day(7)])])
    }

    /// What was shown is what is stored: the validator that every plan passes keeps the chosen days and the next weeks.
    func testTheValidatorKeepsTheChosenDays() throws {
        let p = usual, context = ValidationContext(catalogue: [], today: monday)
        for (from, to, way) in [(1, 4, PlanMove.Way.push), (1, 4, .join), (1, 0, .move), (4, 6, .swap), (4, 6, .join)] {
            let o = try XCTUnwrap(PlanMove.options(p, from: day(from), to: day(to), today: monday).first { $0.way == way })
            let q = PlanMove.apply(o, to: p, now: 5), stored = PlanValidator.validate(q, context: context).plan
            for n in 0..<7 { XCTAssertEqual(ids(stored, n), ids(q, n), "\(from) to \(to), \(way), day \(n)") }
            XCTAssertEqual(stored.phases, PlanValidator.validate(p, context: context).plan.phases, "\(from) to \(to), \(way)")
        }
        let back = PlanMove.apply(try XCTUnwrap(PlanMove.options(p, from: day(1), to: day(4), today: monday).first { $0.way == .push }), to: p, now: 5)
        XCTAssertTrue(PlanValidator.validate(back, context: context).findings.contains { $0.code == .hardDaysTooClose && $0.severity == .notice })
        XCTAssertFalse(PlanValidator.validate(p, context: context).findings.contains { $0.code == .hardDaysTooClose })
    }

    func testARaceIsNotMovedAndALongSessionBesideItIsTold() throws {
        let p = plan([run("long", .tuesday, 100, key: true, reasons: [.keyLongSession]), run("race", .saturday, 50, effort: .hard, reasons: [.raceDay])])
        XCTAssertEqual(try PlanMove.options(p, from: day(1), to: day(3), today: monday)[0].warnings, [.init(kind: .longBesideRace, days: [day(3), day(5)])])
        XCTAssertEqual(try PlanMove.options(p, from: day(1), to: day(5), today: monday).map(\.way), [.join], "a race changes places with nothing")
        XCTAssertThrowsError(try PlanMove.options(p, from: day(5), to: day(3), today: monday)) { XCTAssertEqual($0 as? PlanMove.Refusal, .fixed) }
        // A race the plan does not know.
        XCTAssertEqual(try PlanMove.options(usual, from: day(6), to: day(5), today: monday, raceDays: [day(7)])[0].warnings, [.init(kind: .longBesideRace, days: [day(5), day(7)])], "a day earlier is still close")
        XCTAssertEqual(try PlanMove.options(usual, from: day(6), to: day(0), today: monday, raceDays: [day(2)])[0].warnings.map(\.kind), [.longBesideRace])
    }

    func testRefusals() {
        func why(_ from: Int, _ to: Int, today: Int = 0, done: Set<String> = []) -> PlanMove.Refusal? {
            do { _ = try PlanMove.options(usual, from: day(from), to: day(to), today: day(today), done: done); return nil } catch { return error as? PlanMove.Refusal }
        }
        XCTAssertEqual(why(1, 8), .otherWeek); XCTAssertEqual(why(0, 1), .nothingToMove); XCTAssertEqual(why(1, 0, today: 1), .past)
        XCTAssertEqual(why(1, 3, done: ["hard1"]), .fixed); XCTAssertNil(why(1, 3, today: 2), "yesterday's session can still be done")
    }

    func testAPastDayGetsNothingBack() throws {
        let o = try PlanMove.options(usual, from: day(1), to: day(2), today: day(2))
        XCTAssertFalse(o.contains { $0.way == .swap })
        XCTAssertEqual(o.first?.way, .push); XCTAssertEqual(o.first?.steps.map(\.to), [day(2), day(3)])
    }

    func testDaysOffAndShortDays() throws {
        let p = plan([run("a", .monday, 90)], days: [.monday, .tuesday])
        XCTAssertEqual(try PlanMove.options(p, from: day(0), to: day(2), today: monday)[0].warnings.map(\.kind), [.noTrainingDay])
        var short = p
        short.availability.days[1].minutes = 45
        XCTAssertEqual(try PlanMove.options(short, from: day(0), to: day(1), today: monday)[0].warnings.map(\.kind), [.moreTimeThanUsual])
    }

    func testARunOffTheBikeGoesWithItsRide() throws {
        let p = plan([run("ride", .saturday, 120, family: .cycling), run("off", .saturday, 20, after: "ride")])
        let both = PlanMove.apply(try PlanMove.options(p, from: day(5), to: day(3), sessionId: "ride", today: monday)[0], to: p, now: 1)
        XCTAssertEqual(ids(both, 3), ["ride", "off"])
        let alone = PlanMove.apply(try PlanMove.options(p, from: day(5), to: day(3), sessionId: "off", today: monday)[0], to: p, now: 1)
        XCTAssertEqual(ids(alone, 3), ["off"]); XCTAssertEqual(ids(alone, 5), ["ride"])
        XCTAssertNil(alone.sessions(on: day(3))[0].brickAfter)
    }

    func testDatedEntries() throws {
        func entry(_ id: String, _ n: Int, _ intent: PlannedDay.Intent, _ source: PlannedDay.Source = .runPlan) -> PlannedDay {
            PlannedDay(id: id, day: day(n), source: source, intent: intent, family: .running, title: id, durationMin: 40, createdAt: 0, updatedAt: 0)
        }
        let all = [entry("a", 1, .hard), entry("b", 3, .easy), entry("c", 4, .hard, .coach)]
        let o = try PlanMove.options(all, from: day(1), to: day(3), week: day(0)...day(6), today: monday)
        XCTAssertEqual(o.first { $0.way == .swap }?.warnings.map(\.kind), [.hardBackToBack])
        XCTAssertNil(o.first { $0.way == .push }, "the coach's day stands in the way")
        let moved = PlanMove.apply(try XCTUnwrap(o.first { $0.way == .swap }), to: all, now: 9)
        XCTAssertEqual(moved.map(\.id), ["a", "b"]); XCTAssertEqual(moved[0].status, .moved); XCTAssertEqual(moved[0].movedFrom, day(1)); XCTAssertEqual(moved[1].day, day(1))
        let back = PlanMove.apply(PlanMove.Option(way: .move, steps: [.init(id: "a", from: day(3), to: day(1))], warnings: []), to: moved, now: 10)
        XCTAssertEqual(back[0].status, .planned); XCTAssertNil(back[0].movedFrom)
    }
}
