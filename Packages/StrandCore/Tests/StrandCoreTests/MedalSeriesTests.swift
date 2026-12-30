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
    private func lift(_ day: String, key: String = "bench", sets: Int = 3, volume: Double? = nil, kg: Double? = nil) -> Training.Lift {
        .init(workoutId: "w\(day)", day: day, startTs: ts(day), exerciseKey: key, title: key, weightKg: kg, reps: nil, sets: sets, volumeKg: volume)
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

    func testAPersonalBestNeedsSomethingToBeat() throws {
        let lifts = [lift("2026-01-05", kg: 80), lift("2026-01-08", kg: 80), lift("2026-01-12", kg: 82.5), lift("2026-01-19", key: "squat", kg: 100),
                     lift("2026-01-26", kg: 75)]
        let best = try standing(.bestLifts, MedalFacts(training: Training(lifts: lifts)))
        XCTAssertEqual(best.have, 1)
        XCTAssertEqual(best.medals.map(\.earnedDay), ["2026-01-12"])
    }

    func testHeavyWorkoutsCountOnceAndWeeksNeedFourStrengthDays() throws {
        let lifts = [lift("2026-03-02", kg: 100), lift("2026-03-02", key: "squat", kg: 140), lift("2026-03-03", kg: 95), lift("2026-03-05", kg: 60),
                     lift("2026-03-07", kg: 99.79), lift("2026-03-09", kg: 60), lift("2026-03-10", kg: 60), lift("2026-03-12", kg: 60)]
        let facts = MedalFacts(training: Training(lifts: lifts))
        XCTAssertEqual(try standing(.lightWeight, facts).have, 2, "two lifts of one workout count once, 220 lb counts")
        XCTAssertEqual(try standing(.gainz, facts).medals.map(\.earnedDay), ["2026-03-07"], "three days in the second week are not four")
    }

    func testThePictureFitsTheWearer() {
        XCTAssertEqual(MedalSeries.farthest.picture(.man), "medal_art_farthest_m")
        XCTAssertEqual(MedalSeries.farthest.picture(.woman), "medal_art_farthest_f")
        XCTAssertEqual(MedalSeries.strengthWeeks.picture(.man), "medal_art_strength_weeks")
        XCTAssertEqual(MedalSeries.lightWeight.frame, "plate")
        XCTAssertTrue(MedalSeries.allCases.allSatisfy { s in s.colours.count >= 3 && s.colours.allSatisfy { $0.count == 6 && UInt32($0, radix: 16) != nil } })
        XCTAssertEqual(MedalSeries.workingSets.frame, "strength")
        XCTAssertEqual(MedalSeries.Person(sex: "male"), .man)
        XCTAssertEqual(MedalSeries.Person(sex: "nonbinary", bodyFormulaSex: "female"), .woman)
        XCTAssertNil(MedalSeries.Person(sex: "nonbinary"))
        let open = MedalSeries.allCases.filter(\.showsPerson).map { $0.picture(nil).suffix(1) }
        XCTAssertEqual(Set(open), ["m", "f"], "without a sex the drawings take turns")
    }

    func testWeeksMonthsAndYearsAreDatedToTheDayThatCompletesThem() throws {
        // Monday to Thursday, 2 to 5 March 2026.
        let week = ["2026-03-02", "2026-03-03", "2026-03-05"]
        let facts = MedalFacts(training: Training(sessions: week.map { session($0, minutes: 60) }),
                               days: days("2026-03-01", 25) { MedalDay(day: $0, sleepMin: 450) })
        XCTAssertEqual(try standing(.activeWeeks, facts).medals.map(\.earnedDay), ["2026-03-03"])
        XCTAssertEqual(try standing(.longSessions, facts).have, 3)
        XCTAssertEqual(try standing(.fullMonths, facts).medals.map(\.earnedDay), ["2026-03-20"])
        XCTAssertEqual(try standing(.restWeeks, facts).medals.map(\.earnedDay), ["2026-03-08"])
        XCTAssertEqual(try standing(.restWeeks, facts, today: "2026-03-08").have, 0, "the week is still running")
        XCTAssertEqual(try standing(.restWeeks, MedalFacts(training: facts.training)).have, 0, "days nobody recorded are no rest")
        let year = MedalFacts(training: Training(sessions: (0..<100).map { session(WallClock.shift("2026-01-01", by: $0 * 2)) }))
        XCTAssertEqual(try standing(.trainingYears, year, today: "2026-12-31").medals.map(\.earnedDay), ["2026-07-18"])
    }

    func testAVariedWeekCountsDifferentFoodsAndNotPortions() throws {
        let many = (0..<20).map { MedalFood.Eaten(day: WallClock.shift("2026-03-02", by: $0 / 5), food: "food\($0)") }
        XCTAssertEqual(try standing(.variedWeeks, MedalFacts(food: MedalFood(eaten: many))).medals.map(\.earnedDay), ["2026-03-05"])
        let same = (0..<20).map { MedalFood.Eaten(day: WallClock.shift("2026-03-02", by: $0 / 5), food: "oats") }
        XCTAssertEqual(try standing(.variedWeeks, MedalFacts(food: MedalFood(eaten: same))).have, 0)
        XCTAssertEqual(try standing(.foodWeeks, MedalFacts(food: MedalFood(eaten: many))).have, 0, "four days are not five")
    }

    func testTheBestStepDayIsADayAndNotASum() throws {
        let steps = ["2026-03-01": 9_000, "2026-03-02": 12_000, "2026-03-03": 11_000, "2026-03-04": 15_500]
        let best = try standing(.bestStepDay, MedalFacts(days: steps.map { MedalDay(day: $0.key, steps: $0.value) }))
        XCTAssertEqual(best.have, 15_500)
        XCTAssertEqual(best.medals.map(\.mark), [15_000, 10_000])
        XCTAssertEqual(best.medals.map(\.earnedDay), ["2026-03-04", "2026-03-02"])
    }

    func testStepsComeFromTheStrapAndElseFromThePhonesHealthData() async throws {
        let store = try await WhoopStore.inMemory()
        let zone = TimeZone(identifier: "UTC")!, now = ts("2026-03-10")
        func health(_ day: String, _ steps: Int) -> AppleDaily {
            AppleDaily(day: day, steps: steps, activeKcal: nil, basalKcal: nil, vo2max: nil, avgHr: nil, maxHr: nil, walkingHr: nil, weightKg: nil)
        }
        try await store.upsertAppleDaily([health("2026-03-07", 12_000), health("2026-03-08", 21_000)], deviceId: "apple-health")
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let read = try await MedalSeries.sync(reader: reader, goals: [], weekGoals: [], dismissedDetectedSpans: [], now: now, timeZone: zone, quiet: false, units: .metric).standings
        XCTAssertEqual(read.first { $0.series == .bestStepDay }?.have, 21_000)
        XCTAssertEqual(read.first { $0.series == .steps }?.have, 33_000)
        XCTAssertEqual(read.first { $0.series == .stepDays }?.have, 2)
    }

    func testEveryWorkoutCountsOnceAndWeeklyGoalsByTheirWeek() throws {
        let facts = MedalFacts(training: Training(sessions: [session("2026-03-02"), session("2026-03-03", "Strength", .strength)],
                                                  lifts: [lift("2026-03-03"), lift("2026-03-03", key: "squat")]),
                               weekGoals: ["2026-03-08", "2026-03-15"].map { .init(id: $0, title: "", day: $0) })
        XCTAssertEqual(try standing(.workouts, facts).have, 2)
        XCTAssertEqual(try standing(.weekGoals, facts).have, 2)
    }

    func testTheSurprisesFallOnTheirDay() throws {
        let facts = MedalFacts(training: Training(sessions: [session("2028-02-29"), session("2028-06-21")]))
        XCTAssertEqual(try standing(.leapDay, facts, today: "2028-12-31").have, 1)
        XCTAssertEqual(try standing(.midsummer, facts, today: "2028-12-31").have, 1)
        XCTAssertEqual(MedalSeries.allCases.filter(\.isHidden), [.midsummer, .leapDay, .fridayThirteenth, .halloween, .valentines])
    }

    func testOnlyAFridayTheThirteenthIsOne() throws {
        // 13 November 2026 is a Friday, 13 October 2026 a Tuesday, 6 November 2026 a Friday.
        let facts = MedalFacts(training: Training(sessions: ["2026-10-13", "2026-11-06", "2026-11-13", "2026-10-31", "2026-02-14", "2026-12-31"].map { session($0) }))
        XCTAssertEqual(try standing(.fridayThirteenth, facts, today: "2026-12-31").have, 1)
        for series in [MedalSeries.halloween, .valentines, .yearEnd] { XCTAssertEqual(try standing(series, facts, today: "2026-12-31").have, 1) }
    }

    func testAWeekendCountsOnceAndNeedsSaturdayOrSunday() throws {
        // Friday, Saturday and Sunday of one week, the Monday after, a Sunday later.
        let facts = MedalFacts(training: Training(sessions: ["2026-11-06", "2026-11-07", "2026-11-08", "2026-11-09", "2026-11-15"].map { session($0) }))
        XCTAssertEqual(try standing(.weekends, facts, today: "2026-12-31").have, 2)
    }

    func testAYearWithoutAGapNeedsAllTwelveMonths() throws {
        let year = (1...12).map { session(String(format: "2025-%02d-09", $0)) }
        let whole = try standing(.allSeasons, MedalFacts(training: Training(sessions: year + [session("2025-12-20")])), today: "2026-12-31")
        XCTAssertEqual(whole.have, 1)
        XCTAssertEqual(whole.medals.last?.earnedDay, "2025-12-09")
        XCTAssertEqual(try standing(.allSeasons, MedalFacts(training: Training(sessions: Array(year.dropFirst()))), today: "2026-12-31").have, 0)
    }

    func testPoundsAndMilesHaveRoundStepsOfTheirOwn() throws {
        let miles = MedalSeries.Units(pounds: true, miles: true)
        for series in MedalSeries.allCases {
            let reach = series.marks.map { series.reach($0, miles) }
            XCTAssertEqual(reach, reach.sorted(), series.rawValue)
            XCTAssertEqual(Set(reach).count, series.marks.count, series.rawValue)
            if let own = series.imperialMarks { XCTAssertEqual(own.count, series.marks.count, series.rawValue) }
            // Whoever sums a unit that has an imperial one needs steps for it.
            XCTAssertEqual(series.imperialMarks != nil, [.kilograms, .kilometres, .metres].contains(series.unit), series.rawValue)
            XCTAssertEqual(series.marks.map { series.reach($0, .metric) }, series.marks.map(Double.init))
        }
        // 805 km are 500 miles and a hair: the step of a thousand kilometres there, and not one here.
        let facts = MedalFacts(training: Training(sessions: [session("2026-03-01", km: 805)]))
        func best(_ units: MedalSeries.Units) -> Int? {
            MedalSeries.reconcile(facts, awarded: [], today: "2026-03-31", now: 99, quiet: false, units: units).standings.first { $0.series == .runDistance }?.medals.first?.mark
        }
        XCTAssertEqual(best(miles), 1_000)
        XCTAssertEqual(best(.metric), 500)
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

    func testOnlyALongerDistanceThanBeforeCountsForNewHorizons() throws {
        let km = [5.0, 5, 5, 8, 6, 12]
        let runs = km.enumerated().map { session(WallClock.shift("2026-01-05", by: $0.offset * 7), km: $0.element) }
        let far = try standing(.farthest, MedalFacts(training: Training(sessions: runs)))
        XCTAssertEqual(far.have, 2, "8 km and 12 km; the first three find the level, 6 km is no best")
        XCTAssertEqual(far.medals.map(\.earnedDay), ["2026-01-26"])
    }

    func testEveryMedalHasANameOfItsOwn() {
        let names = MedalSeries.allCases.map { MedalSeriesText.name($0).key }
        XCTAssertEqual(Set(names).count, names.count)
        XCTAssertFalse(names.contains(""))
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

    func testRarityFollowsWhatAMedalAsksFor() {
        XCTAssertEqual(MedalSeries.workouts.rarity(1), .common)
        XCTAssertEqual(MedalSeries.workouts.rarity(2_500), .legendary)
        XCTAssertEqual(MedalSeries.runsMarathon.rarity(1), .epic)
        XCTAssertEqual(MedalSeries.leapDay.rarity(1), .legendary)
        XCTAssertEqual(MedalSeries.comebacks.rarity(5), .common, "being away is nothing to collect")
        for s in MedalSeries.allCases {
            let steps = s.marks.map { s.rarity($0).rawValue }
            XCTAssertEqual(steps, steps.sorted(), "\(s.rawValue) never gets easier")
        }
    }
}
