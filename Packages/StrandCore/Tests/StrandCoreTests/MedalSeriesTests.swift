import XCTest
import StrandAnalytics
import WhoopStore
@testable import StrandCore

final class MedalSeriesTests: XCTestCase {
    private typealias Training = TrainingFacts

    private func ts(_ day: String) -> Int { WallClock.moment(day: day, minute: 600, timeZone: TimeZone(identifier: "UTC")!)! }
    private func session(_ day: String, _ sport: String = "Running", _ kind: TrainingActivityKind = .endurance, km: Double? = nil,
                         minutes: Double = 40) -> Training.Session {
        .init(id: "\(sport)\(day)", day: day, startTs: ts(day), sport: sport, kind: kind, minutes: minutes, distanceKm: km)
    }
    private func lift(_ day: String, key: String = "bench", sets: Int = 3, volume: Double? = nil) -> Training.Lift {
        .init(workoutId: "w\(day)", day: day, startTs: ts(day), exerciseKey: key, title: key, weightKg: nil, reps: nil, sets: sets, volumeKg: volume)
    }
    private func change(_ facts: MedalFacts, _ rows: [MedalRow] = [], today: String = "2026-03-31", quiet: Bool = false) -> MedalSeries.Change {
        MedalSeries.reconcile(facts, awarded: rows, today: today, now: 99, quiet: quiet)
    }
    private func standing(_ s: MedalSeries, _ facts: MedalFacts, today: String = "2026-03-31") throws -> MedalSeries.Standing {
        try XCTUnwrap(change(facts, today: today).standings.first { $0.series == s })
    }
    private func days(_ from: String, _ n: Int, _ make: (String) -> MedalDay) -> [MedalDay] { (0..<n).map { make(WallClock.shift(from, by: $0)) } }

    func testFoodCountsDaysVarietyAndPlannedMealsOnce() throws {
        let facts = MedalFacts(food: MedalFood(eaten: [.init(day: "2026-03-01", food: "oats"), .init(day: "2026-03-01", food: "milk"),
                                                       .init(day: "2026-03-02", food: "oats")],
                                               fullDays: ["2026-03-02"], planned: [.init(id: "a", day: "2026-03-02")]))
        XCTAssertEqual(try standing(.foodDays, facts).have, 2)
        XCTAssertEqual(try standing(.differentFoods, facts).have, 2)
        XCTAssertEqual(try standing(.fullFoodDays, facts).medals.first?.earnedDay, "2026-03-02")
        XCTAssertEqual(try standing(.plannedMeals, facts).medals.map(\.mark), [1])
    }

    func testEverySeriesRisesAndItsLookGoesFromTheFirstStageToTheLast() {
        for s in MedalSeries.allCases {
            XCTAssertEqual(s.marks, Array(Set(s.marks)).sorted(), s.rawValue)
            let stages = s.marks.map(s.stage)
            XCTAssertEqual(stages, stages.sorted(), s.rawValue)
            XCTAssertEqual(stages.first, 1, s.rawValue)
            XCTAssertEqual(stages.last, 5, s.rawValue)
        }
        XCTAssertEqual(Set(MedalSeries.allCases.map(\.area)), Set(MedalSeries.Area.allCases))
    }

    func testDistancesAddUpAndEachStepIsDatedToTheDayThatReachedIt() throws {
        let runs = zip(["2026-01-05", "2026-01-12", "2026-01-19"], [6.0, 5, 42.3]).map { session($0, km: $1) }
        let facts = MedalFacts(training: Training(sessions: runs))
        let far = try standing(.runDistance, facts)
        XCTAssertEqual(far.medals.map(\.mark), [50, 10])
        XCTAssertEqual(far.medals.map(\.earnedDay), ["2026-01-19", "2026-01-12"])
        XCTAssertEqual(far.next, 100)
        XCTAssertEqual(far.share, 3.3 / 50, accuracy: 1e-9)
        XCTAssertEqual(try standing(.runs5, facts).have, 3)
        XCTAssertEqual(try standing(.runsMarathon, facts).medals.map(\.earnedDay), ["2026-01-19"])
        XCTAssertEqual(try standing(.rideDistance, facts).medals, [])
    }

    func testAStrengthWorkoutLoggedSetBySetCountsOnce() throws {
        let facts = MedalFacts(training: Training(
            sessions: [session("2026-01-05", "Strength Training", .strength), session("2026-01-07", "Strength Training", .strength)],
            lifts: [lift("2026-01-05", volume: 900), lift("2026-01-05", key: "squat", volume: 200)]))
        XCTAssertEqual(try standing(.strengthWorkouts, facts).have, 2)
        XCTAssertEqual(try standing(.exercises, facts).have, 2)
        XCTAssertEqual(try standing(.liftedWeight, facts).medals.map(\.mark), [1_000])
    }

    func testABreakTakesNothingAndComingBackCounts() throws {
        let facts = MedalFacts(training: Training(sessions: ["2025-01-06", "2025-01-08", "2026-02-02"].map { session($0) }))
        XCTAssertEqual(try standing(.runs, facts).have, 3)
        XCTAssertEqual(try standing(.comebacks, facts).medals.map(\.earnedDay), ["2026-02-02"])
        // Two weeks to the day are no break yet.
        XCTAssertEqual(try standing(.comebacks, MedalFacts(training: Training(sessions: ["2026-01-05", "2026-01-19"].map { session($0) }))).have, 0)
    }

    func testRestCountsOnlyOnAFinishedDayWithALowCharge() throws {
        let low = days("2026-03-29", 3) { MedalDay(day: $0, charge: 30) }
        let facts = MedalFacts(training: Training(sessions: [session("2026-03-29")]), days: low)
        XCTAssertEqual(try standing(.restTaken, facts).have, 1, "one day was trained, today is not over")
        XCTAssertEqual(try standing(.restTaken, MedalFacts(days: [MedalDay(day: "2026-03-01")])).have, 0, "no Charge says nothing")
    }

    func testWeeksNeedTheirNightsAndABalancedOneItsRest() throws {
        let nights = days("2026-03-02", 7) { MedalDay(day: $0, sleepMin: 450) }
        func facts(_ trained: [String]) -> MedalFacts { MedalFacts(training: Training(sessions: trained.map { session($0) }), days: nights) }
        let three = facts(["2026-03-02", "2026-03-04", "2026-03-06"])
        XCTAssertEqual(try standing(.fullWeeks, three).medals.map(\.earnedDay), ["2026-03-06"])
        XCTAssertEqual(try standing(.balancedWeeks, three).have, 1)
        XCTAssertEqual(try standing(.balancedWeeks, three, today: "2026-03-08").have, 0, "the week is still running")
        XCTAssertEqual(try standing(.balancedWeeks, facts(nights.map(\.day))).have, 0, "seven days of training leave no rest")
    }

    func testAnAllRoundWeekIsDatedToItsThirdKind() throws {
        let facts = MedalFacts(training: Training(sessions: [session("2026-03-02"), session("2026-03-06", "Yoga", .mobilityRecovery)], lifts: [lift("2026-03-04")]))
        XCTAssertEqual(try standing(.allRoundWeeks, facts).medals.map(\.earnedDay), ["2026-03-06"])
    }

    func testOnlyTheHighestStepIsNewsAndOldHistoryIsSilent() throws {
        let recent = change(MedalFacts(training: Training(sessions: [session("2026-03-30", km: 60)])))
        let news = recent.standings.flatMap(\.medals).filter(\.isNew)
        XCTAssertEqual(news.filter { $0.series == .runDistance }.map(\.mark), [50])
        XCTAssertTrue(change(MedalFacts(training: Training(sessions: [session("2024-03-30", km: 60)]))).standings.flatMap(\.medals).allSatisfy { !$0.isNew })
        XCTAssertTrue(change(MedalFacts(training: Training(sessions: [session("2026-03-30", km: 60)])), quiet: true).standings.flatMap(\.medals).allSatisfy { !$0.isNew })
    }

    func testAMedalKeepsItsDayMovesWithItsEvidenceAndGoesWithIt() throws {
        let runs = ["2026-01-05", "2026-01-12"].map { session($0, km: 12) }
        let first = change(MedalFacts(training: Training(sessions: runs)))
        XCTAssertEqual(change(MedalFacts(training: Training(sessions: runs)), first.write).write, [], "nothing changes on a second look")
        let older = [session("2025-06-02", km: 12)] + runs
        XCTAssertFalse(change(MedalFacts(training: Training(sessions: older)), first.write).write.contains { $0.id == "series.runDistance.10" })
        let moved = change(MedalFacts(training: Training(sessions: [runs[1]])), first.write)
        XCTAssertEqual(moved.write.first { $0.id == "series.runDistance.10" }?.earnedDay, "2026-01-12")
        XCTAssertTrue(change(MedalFacts(), first.write).remove.contains("series.runDistance.10"))
    }

    func testTheTwoKindsOfMedalsLeaveEachOtherAlone() {
        let rows = ["series.runs.1", "records.5"].map { MedalRow(id: $0, groupName: "x", earnedDay: "2026-01-01", evidenceId: "e", awardedTs: 1) }
        XCTAssertEqual(Medals.reconcile(TrainingFacts(), awarded: rows, today: "2026-03-31", now: 99, quiet: false).remove, ["records.5"])
        XCTAssertEqual(change(MedalFacts(), rows).remove, ["series.runs.1"])
    }
}
