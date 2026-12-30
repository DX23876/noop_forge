import XCTest
@testable import NoopCore
import StrandAnalytics
@testable import StrandCore
import StrandTraining
import WhoopProtocol
import WhoopStore

/// The demo account both phones seed (`DemoDataset`). What is tested is what a comparison depends on:
/// that it is the same account every time and on every platform, and that nothing it writes is empty.
final class DemoDatasetTests: XCTestCase {

    private let day = Date(timeIntervalSince1970: 1_763_424_000)   // 2026-11-18

    func testTheSameAccountComesOutEveryTime() {
        let a = DemoDataset.build(today: day), b = DemoDataset.build(today: day)
        XCTAssertEqual(a.daily.map(\.day), b.daily.map(\.day))
        XCTAssertEqual(a.daily.compactMap(\.recovery), b.daily.compactMap(\.recovery))
        XCTAssertEqual(a.series.map(\.value), b.series.map(\.value))
        XCTAssertEqual(a.whoopWorkouts.map(\.startTs), b.whoopWorkouts.map(\.startTs))
    }

    /// "Changes to your plan" has one entry to take back, which works, and one that was.
    func testTheDemoHasAChangeToTakeBackAndOneThatWas() async throws {
        let store = try await WhoopStore.inMemory()
        try await DemoDataset.seed(store: store, today: day)
        var changes = try await store.trainingChanges()
        XCTAssertEqual(changes.map(\.source), [.workout, .coach])
        XCTAssertEqual(changes.map { $0.undoneAt != nil }, [false, true])
        let undone = try await store.undoTrainingChange(id: try XCTUnwrap(changes.first?.id), now: Int(day.timeIntervalSince1970))
        XCTAssertTrue(undone)
        changes = try await store.trainingChanges()
        XCTAssertEqual(changes.map { $0.undoneAt != nil }, [true, true])
    }

    /// The whole point of the dataset: no tile may be left looking broken because its measure is missing.
    func testEveryMeasureATileReadsIsFilled() {
        let plan = DemoDataset.build(today: day)
        XCTAssertEqual(plan.daily.count, DemoDataset.days)
        XCTAssertEqual(plan.sleeps.count, DemoDataset.days)
        XCTAssertEqual(plan.apple.count, DemoDataset.days)
        for field in ["recovery", "strain", "avgHrv", "restingHr", "spo2Pct", "respRateBpm", "skinTempDevC",
                      "skinTempC"] {
            let filled: Int
            switch field {
            case "recovery": filled = plan.daily.compactMap(\.recovery).count
            case "strain": filled = plan.daily.compactMap(\.strain).count
            case "avgHrv": filled = plan.daily.compactMap(\.avgHrv).count
            case "restingHr": filled = plan.daily.compactMap(\.restingHr).count
            case "spo2Pct": filled = plan.daily.compactMap(\.spo2Pct).count
            case "respRateBpm": filled = plan.daily.compactMap(\.respRateBpm).count
            case "skinTempDevC": filled = plan.daily.compactMap(\.skinTempDevC).count
            // The wrist temperature, not only the deviation: the tile leads with it, and a demo without
            // it showed every skin tile on its fallback scale ("+0.1 Δ°C") on both phones.
            default: filled = plan.daily.compactMap(\.skinTempC).count
            }
            XCTAssertEqual(filled, DemoDataset.days, "\(field) has holes, and a tile reading it would look broken")
        }
        for key in ["weightKg", "bodyFatPct", "sleep_need_min", "sleep_debt_min", "sleep_performance",
                    "sleep_consistency", "stress"] {
            XCTAssertFalse(plan.series.filter { $0.key == key }.isEmpty, "\(key) is missing from the demo")
        }
        for key in ["fitness_age", "vo2max_est", "vitality", "body_age"] {
            XCTAssertFalse(plan.computedSeries.filter { $0.key == key }.isEmpty, "\(key) is missing from the demo")
        }
        XCTAssertFalse(plan.whoopWorkouts.isEmpty)
        // The weigh-ins themselves, not only the series: the weight tile reads the weight store, and with
        // the series alone it said "No data yet" beside a screen full of figures.
        XCTAssertFalse(plan.weights.isEmpty)
        XCTAssertEqual(plan.hydration.count, DemoDataset.days, "the water tile reads a day, so every day has one")
        XCTAssertLessThan(plan.weights.count, plan.daily.count, "not every day has a weigh-in, and the tile says how long ago the last one was")
        XCTAssertFalse(plan.apple.compactMap(\.steps).isEmpty)
        XCTAssertFalse(plan.apple.compactMap(\.vo2max).isEmpty)
    }

    /// Plausible, not merely present: a reader should not be able to tell at a glance that it is invented.
    func testTheFiguresStayInsideTheirHumanRange() {
        let plan = DemoDataset.build(today: day)
        for d in plan.daily {
            XCTAssert((8...99).contains(d.recovery ?? -1), "charge \(d.recovery ?? -1)")
            XCTAssert((28...150).contains(d.avgHrv ?? -1), "hrv \(d.avgHrv ?? -1)")
            XCTAssert((42...70).contains(d.restingHr ?? -1), "resting hr \(d.restingHr ?? -1)")
            XCTAssert((300...540).contains(d.totalSleepMin ?? -1), "sleep \(d.totalSleepMin ?? -1)")
            XCTAssert((93...100).contains(d.spo2Pct ?? -1), "spo2 \(d.spo2Pct ?? -1)")
        }
        for d in plan.daily {
            XCTAssert((30...36).contains(d.skinTempC ?? -1), "wrist temperature \(d.skinTempC ?? -1) is not a worn one")
        }
        for s in plan.sleeps { XCTAssertGreaterThan(s.endTs, s.startTs) }
        // Every night has its stages in order, end to end over the time in bed, and they add up to the day's own minutes.
        for (s, row) in zip(plan.sleeps, plan.daily) {
            let night = try? XCTUnwrap(SleepNight.segments(s.stagesJSON, sessionStart: s.effectiveStartTs))
            guard let night else { continue }
            XCTAssertEqual(night.intervals.first?.start, 0)
            XCTAssertEqual(night.intervals.last.map { Int($0.end) }, s.endTs - s.startTs)
            for (a, b) in zip(night.intervals, night.intervals.dropFirst()) { XCTAssertEqual(a.end, b.start) }
            XCTAssertEqual(night.minutes.deep, row.deepMin ?? 0, accuracy: 0.02)
            XCTAssertEqual(night.minutes.rem, row.remMin ?? 0, accuracy: 0.02)
            XCTAssertEqual(night.minutes.light, row.lightMin ?? 0, accuracy: 0.02)
        }
        for w in plan.whoopWorkouts {
            XCTAssertGreaterThan(w.endTs, w.startTs)
            XCTAssertNotNil(w.zonesJSON, "a strap workout carries its zones, as a real import does")
        }
        for w in plan.appleWorkouts {
            XCTAssertNil(w.zonesJSON, "an Apple row never carries zones, and the demo must not invent them")
        }
    }

    /// The days run up to today, so "today" on a demo phone is a day with data on it.
    func testItEndsToday() {
        let plan = DemoDataset.build(today: day)
        XCTAssertEqual(plan.daily.last?.day, DemoDataset.dayKey(day))
        XCTAssertEqual(plan.daily.first?.day,
                       DemoDataset.dayKey(day.addingTimeInterval(-Double(DemoDataset.days - 1) * 86_400)))
    }

    /// The weekly scores are stamped on Saturdays, where the engine stamps them, and they move.
    func testTheWeeklyScoresAreStampedAndTrend() {
        let plan = DemoDataset.build(today: day)
        let ages = plan.computedSeries.filter { $0.key == "fitness_age" }.map(\.value)
        XCTAssertGreaterThanOrEqual(ages.count, 15)
        XCTAssertLessThan(ages.last ?? 99, ages.first ?? 0, "the fitness age should fall across the window")
        let vo2 = plan.computedSeries.filter { $0.key == "vo2max_est" }.map(\.value)
        XCTAssertGreaterThan(vo2.last ?? 0, vo2.first ?? 99, "VO₂max should climb across the window")
    }

    /// The demo person's weight is the demo's own last weigh-in, not a figure beside it: a profile that
    /// disagreed with the scale is the fault this dataset exists to expose, not one to ship inside it.
    func testThePersonsWeightIsTheLastWeighIn() throws {
        let plan = DemoDataset.build(today: day)
        let person = DemoDataset.person(today: day)
        XCTAssertEqual(person.weightKg, plan.weights.last?.weightKg)
        XCTAssertEqual(person.sex, "male")
        XCTAssertGreaterThan(person.heightCm, 100)
        XCTAssertGreaterThan(person.ageYears, 13)
        // The calorie goal follows the weight goal: a rate that loses, the one the goal asks for by its date.
        XCTAssertEqual(person.targetKgPerWeek,
                       try XCTUnwrap(WeightGoalRate.implied(goal: DemoDataset.goals(today: day)[0], current: person.weightKg, now: day)))
        XCTAssertLessThan(person.targetKgPerWeek, 0)
    }

    /// And the whole person is the same person every time, so both phones write one body.
    func testThePersonIsDeterministic() {
        XCTAssertEqual(DemoDataset.person(today: day), DemoDataset.person(today: day))
    }

    /// The cycle log: a start behind today and one ahead, with flow on the first days, so the cycle page
    /// and its Today card both have something to read.
    func testTheCycleLogHasStartsAroundToday() {
        let plan = DemoDataset.build(today: day)
        let starts = plan.cycle.filter { $0.key == CycleTrackingStore.periodStartKey }.map(\.day).sorted()
        XCTAssertGreaterThanOrEqual(starts.count, 4, "a 28-day cycle over the window")
        let today = DemoDataset.dayKey(day)
        XCTAssertNotNil(starts.last { $0 < today }, "a start behind today, so there is a cycle day to be on")
        let flow = plan.cycle.filter { $0.key == CycleLog.flowKey }
        XCTAssertEqual(flow.count, starts.count * 4, "four flow days per start")
        XCTAssertTrue(flow.allSatisfy { (1...4).contains(Int($0.value)) }, "flow is one of its four levels")
        XCTAssertTrue(plan.cycle.contains { $0.key == CycleLog.ovulationTestKey })
        XCTAssertTrue(plan.cycle.contains { $0.key.hasPrefix(CycleLog.symptomPrefix) })
        XCTAssertTrue(plan.cycle.contains { $0.key.hasPrefix(CycleLog.moodPrefix) })
    }

    /// Every exercise the demo plan names must exist in a shipped catalogue (ExerciseDB or NOOP's own starters). Without this the plan would
    /// still write and its days would simply be blank, which reads as a broken screen rather than a demo.
    func testTheDemoPlansExercisesAreInTheShippedCatalogue() throws {
        let catalogue = Set((BundledExerciseCatalog.archive.exercises + TrainingStarterCatalog.exercises).map(\.id))
        XCTAssertFalse(catalogue.isEmpty, "the catalogue is shipped with the package")
        let p = DemoDataset.program(today: day)
        let named = p.routines.flatMap { $0.exercises.map(\.exerciseId) }
        XCTAssertEqual(named.count, 8)
        for id in named {
            XCTAssertTrue(catalogue.contains(id), "\(id) is not in the shipped exercise catalogue")
        }
        XCTAssertTrue(p.program.isActive, "the demo plan is the one being followed")
        XCTAssertEqual(Set(p.program.schedule.values.flatMap { $0 }), Set(p.routines.map(\.id)),
                       "the week references exactly the routines the plan carries")
    }

    /// The goals stand on the history this dataset wrote: the weight goal's baseline is the weigh-in nearest the day it began.
    func testTheGoalsBaselineIsTheDatasetsOwnHistory() throws {
        let plan = DemoDataset.build(today: day)
        let goals = DemoDataset.goals(today: day)
        XCTAssertEqual(goals.count, 3)
        let weight = try XCTUnwrap(goals.first { $0.kind == .weight })
        let began = weight.createdAt.timeIntervalSince1970
        let weighIn = try XCTUnwrap(plan.weights.min { abs(Double($0.takenAt) - began) < abs(Double($1.takenAt) - began) })
        XCTAssertLessThan(abs(Double(weighIn.takenAt) - began), 2 * 86_400)
        XCTAssertEqual(try XCTUnwrap(weight.baseline), weighIn.weightKg, accuracy: 0.6)
        XCTAssertLessThan(try XCTUnwrap(weight.target), try XCTUnwrap(weight.baseline))
        XCTAssertTrue(goals.allSatisfy { $0.targetDate ?? day > day }, "every goal is still ahead")
        XCTAssertTrue(goals.allSatisfy { $0.status == .active })
    }

    /// Seeding the whole dataset into a store must land every lane, the plan among them. The plan write is
    /// the one that can throw, and a throw there used to take the rest of the seed down with it.
    func testSeedingAStoreLandsEveryLane() async throws {
        let store = try await WhoopStore.inMemory()
        let wrote = try await DemoDataset.seedIfEmpty(store: store, today: day)
        XCTAssertTrue(wrote)
        let programs = try await store.trainingPrograms()
        XCTAssertEqual(programs.map(\.title), ["Upper and lower, twice a week"])
        XCTAssertEqual(programs.first?.schedule.count, 4, "four training days in the week")
        let cycle = try await store.metricSeries(deviceId: CycleTrackingStore.sourceId,
                                                 key: CycleTrackingStore.periodStartKey,
                                                 from: "0000-01-01", to: "9999-12-31")
        XCTAssertFalse(cycle.isEmpty)
    }

    /// AgeLess settles at 182 days; the demo must stand on a full window, not "still settling".
    func testTheHistoryCoversAgeLesssWindow() {
        XCTAssertGreaterThan(DemoDataset.days, HealthspanWindow.ageWindowDays)
    }

    /// The lift logs: the plan's own routines and exercises, loads that climb over the window, and every
    /// working set with reps and an effort rating, the inputs of 1RM, strength trend and volume tolerance.
    func testTheLiftsFollowThePlanAndProgress() throws {
        let plan = DemoDataset.build(today: day)
        let catalogue = Set((BundledExerciseCatalog.archive.exercises + TrainingStarterCatalog.exercises).map(\.id))
        let routines = Set(DemoDataset.program(today: day).routines.map(\.id))
        XCTAssertGreaterThan(plan.lifts.count, 80, "about four sessions a week for half a year")
        XCTAssertEqual(Set(plan.lifts.map(\.id)).count, plan.lifts.count)
        let setIds = plan.lifts.flatMap { $0.exercises.flatMap { $0.sets.map(\.id) } }
        XCTAssertEqual(Set(setIds).count, setIds.count, "every set has an id of its own")
        for lift in plan.lifts {
            XCTAssertTrue(Set(lift.routineIds).isSubset(of: routines))
            for exercise in lift.exercises {
                XCTAssertTrue(catalogue.contains(exercise.exerciseId), exercise.exerciseId)
                for set in exercise.sets where set.phase == .work {
                    XCTAssertNotNil(set.reps)
                    XCTAssertNotNil(set.effort)
                    XCTAssertTrue(set.isCompleted)
                }
            }
        }
        func bench(_ lift: NativeWorkout) -> Double? {
            lift.exercises.first { $0.exerciseId == "noop:barbell-bench-press" }?.sets.filter { $0.phase == .work }
                .compactMap(\.weightKg).max()
        }
        let first = try XCTUnwrap(plan.lifts.lazy.compactMap(bench).first)
        let last = try XCTUnwrap(plan.lifts.reversed().lazy.compactMap(bench).first)
        XCTAssertGreaterThan(last, first, "the bench press load climbs over the window")
        XCTAssertEqual(last, 75, accuracy: 2.5, "and ends at the routine's target")
        // Every lift log lies on a strength row, as a session logged with the strap on would.
        let rows = (plan.whoopWorkouts + plan.appleWorkouts).filter { $0.sport == "Strength Training" }
        for lift in plan.lifts {
            XCTAssertTrue(rows.contains { $0.startTs == lift.startedAt && $0.endTs == lift.endedAt })
        }
    }

    /// The runs of the last eight weeks are recorded with splits and heart rate, and their payload decodes
    /// as the app's recording does.
    func testTheRecentRunsAreRecorded() throws {
        let plan = DemoDataset.build(today: day)
        XCTAssertGreaterThanOrEqual(plan.recordedRuns.count, 10)
        for run in plan.recordedRuns {
            XCTAssertTrue(run.timeline.isValid)
            XCTAssertGreaterThanOrEqual(run.timeline.splits.count, 4)
            XCTAssertFalse(run.timeline.readings.isEmpty)
            XCTAssertEqual(run.row.distanceM ?? 0, run.timeline.distanceM, accuracy: 0.1)
        }
        let earliest = day.addingTimeInterval(-56 * 86_400).timeIntervalSince1970
        XCTAssertTrue(plan.recordedRuns.allSatisfy { Double($0.row.startTs) >= earliest - 86_400 })
    }

    /// The point of the lifts and runs: seeded into a store, the athlete model learns a whole person from them.
    func testTheAthleteModelLearnsTheDemoPerson() async throws {
        // No catalogue in the store, as on a fresh phone before Training is opened: the seed brings the
        // definitions its lifts name.
        let store = try await WhoopStore.inMemory()
        let wrote = try await DemoDataset.seedIfEmpty(store: store, today: day)
        XCTAssertTrue(wrote)
        let now = day.addingTimeInterval(20 * 3_600)
        let reader = StoreReader(store: store, activeDeviceId: DemoDataset.deviceId,
                                 registeredWhoopIds: [DemoDataset.deviceId])
        let nowTs = Int(now.timeIntervalSince1970)
        let sessions = await TrainingSessionResolver.read(reader: reader,
                                                          from: nowTs - AthleteModelPass.historyDays * 86_400,
                                                          to: nowTs + 86_400, dismissedDetectedSpans: [])
        let person = DemoDataset.person(today: day)
        let learned = await AthleteModelPass.run(
            reader: reader, sessions: sessions,
            maxHeartRate: MaxHeartRate.resolve(overrideBpm: 0, age: Double(person.ageYears), measured: nil),
            enteredVO2max: nil, sex: person.sex, now: now)
        let profile = try XCTUnwrap(learned)
        XCTAssertGreaterThanOrEqual(profile.oneRepMax.count, 5, "the main lifts each have a 1RM")
        XCTAssertTrue(profile.oneRepMax.keys.allSatisfy { !$0.contains("exdb") }, "every lift known by name")
        XCTAssertTrue(profile.oneRepMax.values.contains { $0.basis == .personal })
        XCTAssertNotNil(profile.strengthGainPerWeek)
        XCTAssertFalse(profile.volumeTolerance.isEmpty)
        let cs = try XCTUnwrap(profile.criticalSpeed, "the time trials give a critical speed")
        XCTAssertEqual(cs.value, DemoDataset.criticalSpeed, accuracy: 0.1)
        XCTAssertGreaterThan(profile.recentRunMinutesPerWeek ?? 0, 0)
        XCTAssertNotNil(profile.aerobicDecoupling)
        // A Studio strength goal names NOOP's own lifts; the forecast finds the demo's 1RM for each of them.
        let catalog = TrainingStarterCatalog.exercises
        for lift in ["noop:back-squat", "noop:barbell-bench-press", "noop:overhead-press", "noop:romanian-deadlift",
                     "noop:barbell-row"] {
            XCTAssertNotNil(profile.oneRepMax(ofExercise: lift, catalog: catalog), lift)
        }
    }

    /// The trials sit inside the model's duration buckets, so the fit holds on whichever weekday the demo is
    /// seeded: on 2026-12-11 a trial a second faster than its twin fell into the next bucket, and a warm-up at
    /// easy pace made a fourth point, and the fit was refused.
    func testTheCriticalSpeedHoldsWhicheverDayTheDemoIsSeeded() async throws {
        for offset in 0..<7 {
            let seeded = day.addingTimeInterval(Double(offset) * 86_400)
            let store = try await WhoopStore.inMemory()
            _ = try await DemoDataset.seedIfEmpty(store: store, today: seeded)
            let now = seeded.addingTimeInterval(14 * 3_600)
            let reader = StoreReader(store: store, activeDeviceId: DemoDataset.deviceId,
                                     registeredWhoopIds: [DemoDataset.deviceId])
            let nowTs = Int(now.timeIntervalSince1970)
            let sessions = await TrainingSessionResolver.read(reader: reader,
                                                              from: nowTs - AthleteModelPass.historyDays * 86_400,
                                                              to: nowTs + 86_400, dismissedDetectedSpans: [])
            let inputs = await AthleteModelPass.readInputs(
                reader: reader, sessions: sessions,
                maxHeartRate: MaxHeartRate.resolve(overrideBpm: 0, age: 34, measured: nil),
                enteredVO2max: nil, sex: "male", now: now)
            let result = AthleteModel.evaluate(inputs: inputs, today: StoreReader.localDayKey(now)).criticalSpeed
            XCTAssertNil(result.refusal, "seeded \(offset) days later")
            XCTAssertEqual(result.efforts.map(\.meters), [1_000, 2_000, 3_000], "seeded \(offset) days later")
        }
    }

    /// AgeLess reads NOOP's own scored days under the computed owner. Seeded, the demo's newest week stands on
    /// the full window with every core measure, so the page shows an age instead of "still settling".
    func testAgeLessStandsOnAFullWindow() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await DemoDataset.seedIfEmpty(store: store, today: day)
        let plan = DemoDataset.build(today: day)
        let today = DemoDataset.dayKey(day)
        let from = HealthspanWindow.dayKey(today, plus: -(HealthspanWindow.ageWindowDays + 13))
        let steps = Dictionary(plan.apple.compactMap { a in a.steps.map { (a.day, Double($0)) } },
                               uniquingKeysWith: { first, _ in first })
        let days = try await DailyAnalysis.healthspanDays(store: store, strapId: DemoDataset.deviceId,
                                                          computedId: DemoDataset.computedDeviceId, from: from,
                                                          to: today, tzOffset: TimeZone.current.secondsFromGMT(),
                                                          steps: steps)
        let person = DemoDataset.person(today: day)
        let week = try XCTUnwrap(HealthspanWindow.weekly(days: days, endingOn: today, age: Double(person.ageYears),
                                                         sex: .male, vo2max: nil, leanMassPct: nil))
        XCTAssertFalse(week.isProvisional, "the window is full")
        XCTAssertEqual(week.coveredDays, HealthspanWindow.ageWindowDays)
        XCTAssertNotNil(week.pace)
    }

    /// A week with runs in it has active minutes, and the pulse of the last night has a line to draw.
    func testTheWeekHasActiveMinutesAndTheNightAPulse() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await DemoDataset.seedIfEmpty(store: store, today: day)
        let reader = StoreReader(store: store, activeDeviceId: DemoDataset.deviceId, registeredWhoopIds: [])
        let today = DemoDataset.dayKey(day)
        let minutes = await reader.storedActiveMinutesByDay(fromDay: WeeklyDigestEngine.addDays(today, -6), toDay: today)
        XCTAssertGreaterThan(minutes.values.map(\.equivalentMinutes).reduce(0, +), 90)
        let night = try XCTUnwrap(DemoDataset.build(today: day).sleeps.last { $0.endTs <= Int(day.timeIntervalSince1970) })
        let buckets = await reader.hrBuckets(from: night.startTs, to: night.endTs)
        XCTAssertGreaterThan(buckets.count, 60)
        let low = try XCTUnwrap(buckets.map(\.bpm).min())
        XCTAssertEqual(low, Double(night.restingHr ?? 0), accuracy: 4, "the chart's low is the night's resting pulse")
    }

    /// The account is written once. Opened hours later it had no pulse since then and Forgecore showed nothing.
    @MainActor
    func testOpenedLaterThePulseGoesOnAndForgecoreHasAReading() async throws {
        let store = try await WhoopStore.inMemory()
        let night = try XCTUnwrap(DemoDataset.build(today: day).sleeps.max { $0.endTs < $1.endTs })
        let seeded = Date(timeIntervalSince1970: Double(night.endTs + 600))
        _ = try await DemoDataset.seedIfEmpty(store: store, today: seeded)
        let later = seeded.addingTimeInterval(8 * 3_600)
        let reader = StoreReader(store: store, activeDeviceId: DemoDataset.deviceId, registeredWhoopIds: [])
        let args: [String: Any] = ["now": Int(later.timeIntervalSince1970), "maxHR": 190.0, "age": 34.0, "sex": "male"]
        let before = await CoreEnergyBattery.read(args, reader: reader)
        XCTAssertTrue(before.contains("\"missing\":\"readings\""), before)
        let wrote = try await DemoPulseSeed.catchUp(store: store, deviceId: DemoDataset.deviceId, now: later)
        XCTAssertGreaterThan(wrote, 400)
        let after = await CoreEnergyBattery.read(args, reader: reader)
        XCTAssertTrue(after.contains("\"portions\""), after)
        let again = try await DemoPulseSeed.catchUp(store: store, deviceId: DemoDataset.deviceId, now: later)
        XCTAssertEqual(again, 0, "nothing twice")
    }

    /// A real account has readings but no demo days, and gets nothing.
    func testARealAccountGetsNoDemoPulse() async throws {
        let store = try await WhoopStore.inMemory()
        let ts = Int(day.timeIntervalSince1970)
        _ = try await store.insert(Streams(hr: [HRSample(ts: ts, bpm: 60)]), deviceId: DemoDataset.deviceId)
        let wrote = try await DemoPulseSeed.catchUp(store: store, deviceId: DemoDataset.deviceId, now: day.addingTimeInterval(7_200))
        XCTAssertEqual(wrote, 0)
    }

    /// The seeded pulse feeds charts only: the pass that runs when the demo opens leaves what the pages read as it was
    /// written. The days and nights are read merged, as the pages read them, and the computed ones on their own as well,
    /// because AgeLess reads only those. The pass used to drop eighteen of them, set the active minutes of the last
    /// days to zero and lower the week's Vitality from 80 to 50.
    @MainActor
    func testTheDailyPassLeavesTheDemosDaysAlone() async throws {
        let store = try await WhoopStore.inMemory(), now = Date()
        _ = try await DemoDataset.seedIfEmpty(store: store, today: now)
        let today = DemoDataset.dayKey(now), from = WeeklyDigestEngine.addDays(today, -13)
        let reader = StoreReader(store: store, activeDeviceId: DemoDataset.deviceId, registeredWhoopIds: [])
        func nights() async -> [CachedSleepSession] {
            await reader.allSleepSessions(from: Int(now.timeIntervalSince1970) - 14 * 86_400,
                                          to: Int(now.timeIntervalSince1970))
        }
        let daysBefore = await reader.dailyRows(from: from, to: today), nightsBefore = await nights()
        let computedBefore = try await store.dailyMetrics(deviceId: DemoDataset.computedDeviceId, from: from, to: today)
        func figures() async throws -> [String: [MetricPoint]] {
            var out: [String: [MetricPoint]] = [:]
            for key in ["vitality", "body_age", "rhr_primary_session", "active_min_session_moderate",
                        "active_min_everyday_moderate"] {
                out[key] = try await store.metricSeries(deviceId: DemoDataset.computedDeviceId, key: key,
                                                        from: from, to: today)
            }
            return out
        }
        let figuresBefore = try await figures()
        XCTAssertTrue(figuresBefore.values.allSatisfy { !$0.isEmpty })
        XCTAssertGreaterThan(daysBefore.count, 10)
        XCTAssertGreaterThan(nightsBefore.count, 10)
        let person = DemoDataset.person(today: now)
        _ = await CoreAnalysis.run(store: store, deviceId: DemoDataset.deviceId,
                                   profile: .init(age: person.ageYears, sex: "male", weightKg: 73, heightCm: 180,
                                                  hrMaxOverride: 0))
        let daysAfter = await reader.dailyRows(from: from, to: today), nightsAfter = await nights()
        let computedAfter = try await store.dailyMetrics(deviceId: DemoDataset.computedDeviceId, from: from, to: today)
        XCTAssertEqual(daysBefore, daysAfter, "the days the pages read")
        XCTAssertEqual(nightsBefore, nightsAfter, "the nights the pages read")
        XCTAssertEqual(computedBefore, computedAfter, "the computed days AgeLess reads")
        let figuresAfter = try await figures()
        XCTAssertEqual(figuresBefore, figuresAfter, "the figures the pages read beside the days")
    }

    /// The day's drinks are the day's total, none of them later than now.
    func testTheDrinksAddUpToTheDaysWater() {
        let now = day.addingTimeInterval(15 * 3_600)
        let drinks = DemoDataset.drinks(today: now)
        XCTAssertEqual(Double(drinks.map(\.ml).reduce(0, +)), DemoDataset.build(today: now).hydration.last?.value)
        XCTAssertTrue(drinks.allSatisfy { $0.at <= now && $0.ml > 0 })
    }

    /// Nothing is logged in the future: seeded in the afternoon, the evening's session is not yet done.
    func testNothingStartsAfterTheSeedingMoment() {
        let now = day.addingTimeInterval(15 * 3_600)
        let plan = DemoDataset.build(today: now)
        let rows = plan.whoopWorkouts + plan.appleWorkouts + plan.recordedRuns.map(\.row)
        let nowTs = Int(now.timeIntervalSince1970)
        XCTAssertTrue(rows.allSatisfy { $0.endTs <= nowTs })
        XCTAssertTrue(plan.lifts.allSatisfy { $0.endedAt <= nowTs })
    }

    /// The daily rhythm reads as a finished readout on the newest day, with a full hour profile and a history
    /// that moves, so the page and its chart show on both phones without a strap.
    func testTheDailyRhythmHasAReadout() {
        let plan = DemoDataset.build(today: day)
        var series: [String: [String: Double]] = [:]
        for p in plan.computedSeries where DailyAnalysis.rhythmKeys.contains(p.key) { series[p.key, default: [:]][p.day] = p.value }
        guard case .reading(let r) = RhythmAgeSnapshot.latest(series) else { return XCTFail("no rhythm readout") }
        XCTAssertEqual(r.day, plan.daily.map(\.day).max())
        XCTAssertEqual(r.hourly.compactMap { $0 }.count, 24)
        let history = RhythmAgeSnapshot.history(series)
        XCTAssertEqual(history.count, DemoDataset.rhythmDays)
        XCTAssertLessThan(history.last!.advance, history.first!.advance)
    }
}
