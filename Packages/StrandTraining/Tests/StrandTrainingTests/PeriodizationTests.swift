import XCTest
@testable import StrandTraining

/// The model choice and the season's shape (`Periodization`).
final class PeriodizationTests: XCTestCase {

    static let start = "2027-01-04"   // a Monday

    static func request(_ goals: [StudioGoal], experience: TrainingExperience = .intermediate,
                        profile: AthleteProfile? = nil, weeks: Int = 12) -> StudioRequest {
        StudioRequest(goals: StudioGoalStack(goals),
                      availability: StudioAvailability(days: [.monday, .wednesday, .friday, .sunday]
                        .map { StudioAvailability.Day(weekday: $0, minutes: 60) }),
                      setup: StudioSetup(experience: experience),
                      profile: profile ?? AthleteProfile(experience: experience, computedFor: start),
                      startDay: start, today: start, openEndedWeeks: weeks)
    }

    /// A race on the Sunday of week `weeks` (1-based) of the plan.
    static func race(_ distance: Double, weeks: Int, id: String = "race") -> StudioGoal {
        StudioGoal(id: id, kind: .race, dueDay: StudioDay.add(start, (weeks - 1) * 7 + 6), family: .running,
                   distanceM: distance)
    }

    func testTheModelFollowsTheGoalAndExperience() {
        let strength = StudioGoalStack([StudioGoal(id: "s", kind: .strength)])
        XCTAssertEqual(Periodization.choose(goals: strength, experience: .beginner), .linear)
        XCTAssertEqual(Periodization.choose(goals: strength, experience: .intermediate), .undulating)
        XCTAssertEqual(Periodization.choose(goals: strength, experience: .advanced), .block)
        let race = StudioGoalStack([Self.race(21_097, weeks: 14)])
        XCTAssertEqual(Periodization.choose(goals: race, experience: .intermediate, weeklyEnduranceMinutes: 150),
                       .pyramidal)
        XCTAssertEqual(Periodization.choose(goals: race, experience: .advanced, weeklyEnduranceMinutes: 420),
                       .polarized)
        XCTAssertEqual(Periodization.choose(goals: race, experience: .beginner, weeklyEnduranceMinutes: 420),
                       .pyramidal, "polarised only for experienced athletes at high volume")
        for kind in [StudioGoal.Kind.health, .maintain, .weightLoss, .mobility] {
            XCTAssertEqual(Periodization.choose(goals: StudioGoalStack([StudioGoal(id: "g", kind: kind)]),
                                                experience: .advanced), .linear)
        }
    }

    func testAHalfMarathonSeasonRunsBackFromTheRace() {
        let shapes = Periodization.season(request: Self.request([Self.race(21_097, weeks: 14)]))
        XCTAssertEqual(shapes.map(\.kind), [.base, .build, .peak, .taper, .race])
        XCTAssertEqual(shapes.map(\.weeks), [3, 6, 3, 1, 1])
        XCTAssertEqual(shapes.reduce(0) { $0 + $1.weeks }, 14)
        XCTAssertEqual(shapes.first?.weeksToEvent, 13)
        XCTAssertEqual(shapes.last?.weeksToEvent, 0)
        XCTAssertEqual(shapes.first?.lighterEvery, StudioConstants.lighterEveryWeeks(.intermediate))
        XCTAssertEqual(shapes.first(where: { $0.kind == .peak })?.lighterEvery, 0)
    }

    func testTheTaperFollowsTheDistance() {
        XCTAssertEqual(Periodization.taperWeeks(distanceM: 10_000), 1)
        XCTAssertEqual(Periodization.taperWeeks(distanceM: 21_097), 1)
        XCTAssertEqual(Periodization.taperWeeks(distanceM: 42_195), 2)
        let marathon = Periodization.season(request: Self.request([Self.race(42_195, weeks: 18)]))
        XCTAssertEqual(marathon.first { $0.kind == .taper }?.weeks, 2)
        // Taper plus race week reach the distance's taper days.
        let days = (marathon.first { $0.kind == .taper }!.weeks + 1) * 7
        XCTAssertTrue(StudioConstants.taperDays(distanceM: 42_195).contains(days))
    }

    func testAStrengthPrimaryPlanWithoutADateRunsBlocks() {
        let shapes = Periodization.season(request: Self.request([StudioGoal(id: "s", kind: .strength)], weeks: 12))
        XCTAssertEqual(shapes.map(\.kind), [.accumulation, .intensification, .realization])
        XCTAssertEqual(shapes.map(\.weeks), [4, 4, 4])
    }

    func testABeginnersPlanHasALighterWeekEveryThird() {
        let request = Self.request([StudioGoal(id: "h", kind: .health)], experience: .beginner, weeks: 12)
        XCTAssertEqual(Periodization.resolved(request), .linear)
        let shapes = Periodization.season(request: request)
        XCTAssertEqual(shapes.map(\.kind), [.base, .build])
        XCTAssertTrue(shapes.allSatisfy { $0.lighterEvery == 3 })
        XCTAssertTrue(shapes[0].isLighter(2))
        XCTAssertFalse(shapes[0].isLighter(1))
    }

    func testFieldTestsComeEverySixToEightWeeksAndNeverInTheTaper() {
        let shapes = Periodization.season(request: Self.request([Self.race(42_195, weeks: 26)]))
        var weeks: [Int] = []
        var start = 0
        for s in shapes {
            if s.kind == .taper || s.kind == .race { XCTAssertTrue(s.testWeeks.isEmpty) }
            weeks += s.testWeeks.map { start + $0 }
            start += s.weeks
        }
        XCTAssertFalse(weeks.isEmpty)
        var last = -1
        for w in weeks {
            XCTAssertTrue(StudioConstants.testEveryWeeks.contains(w - last), "test gap \(w - last)")
            last = w
        }
    }

    func testARaceTooCloseForABuildSaysSo() {
        var profile = AthleteProfile(experience: .intermediate, longestRecentMinutes: [.running: 30],
                                     computedFor: Self.start)
        let near = Self.request([Self.race(21_097, weeks: 4)], profile: profile)
        XCTAssertEqual(Periodization.dateConflicts(request: near).map(\.code), [.dateTooClose])
        profile.longestRecentMinutes = [.running: 60]
        let far = Self.request([Self.race(21_097, weeks: 14)], profile: profile)
        XCTAssertTrue(Periodization.dateConflicts(request: far).isEmpty)
    }

    func testMaintenanceDosesComeFromTheConstants() {
        let dose = Periodization.maintenanceDose(age: nil)
        XCTAssertEqual(dose.enduranceSessions, StudioConstants.maintainEnduranceSessions)
        XCTAssertEqual(dose.strengthSessions, 1)
        XCTAssertEqual(dose.setsPerExercise, 1)
        XCTAssertEqual(Periodization.maintenanceDose(age: 65).strengthSessions, 2)
    }
}
