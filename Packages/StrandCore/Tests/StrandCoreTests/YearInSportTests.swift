import StrandAnalytics
import StrandTraining
import WhoopProtocol
import WhoopStore
import XCTest
@testable import StrandCore

/// The year in sport over a real store: it shows what the other pages show, counts copies once, leaves thin chapters out,
/// compares only like with like and gives nothing private away in a picture.
final class YearInSportTests: XCTestCase {
    private let zone = TimeZone.current

    private func ts(_ day: String, _ minute: Int = 600) -> Int { WallClock.moment(day: day, minute: minute, timeZone: zone)! }
    private func row(_ day: String, minute: Int = 600, minutes: Int = 60, sport: String = "Running", km: Double? = nil, source: String = "manual", late: Int = 0) -> WorkoutRow {
        let start = ts(day, minute) + late
        return WorkoutRow(startTs: start, endTs: start + minutes * 60, sport: sport, source: source, durationS: Double(minutes * 60), energyKcal: nil,
                          avgHr: nil, maxHr: nil, strain: nil, distanceM: km.map { $0 * 1_000 }, zonesJSON: nil, notes: nil, steps: nil)
    }
    private func days(from: String, every step: Int, count: Int) -> [String] { (0..<count).map { WallClock.shift(from, by: $0 * step) } }
    private func open() async throws -> (WhoopStore, StoreReader) {
        let store = try await WhoopStore.inMemory()
        return (store, StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"]))
    }
    private func source(_ reader: StoreReader, now: String, goals: [TrainingFacts.Goal] = []) async throws -> YearInSport.Source {
        try await YearInSport.source(reader: reader, goals: goals, dismissedDetectedSpans: [], now: ts(now, 1_200), timeZone: zone)
    }
    private func page(_ reader: StoreReader, _ year: Int, now: String, goals: [TrainingFacts.Goal] = []) async throws -> YearInSport {
        await YearInSport.read(try await source(reader, now: now, goals: goals), year: year, reader: reader)
    }
    private func chapter(_ page: YearInSport, _ kind: YearInSport.Kind) -> YearInSport.Chapter? { page.chapters.first { $0.kind == kind } }

    private func lift(_ day: String, _ kg: Double, id: String = "0025", title: String = "Barbell Bench Press") -> HevyWorkout {
        let start = ts(day, 1_080)
        let sets = (0..<3).map { HevySet(index: $0, type: .normal, weightKg: kg, reps: 5, distanceM: nil, durationS: nil, rpe: nil, customMetric: nil) }
        return HevyWorkout(id: "w-\(day)", title: "Push", routineId: nil, notes: nil, startTs: start, endTs: start + 3_600, updatedAtTs: start, createdAtTs: start,
                           exercises: [HevyExercise(index: 0, title: title, templateId: id, supersetId: nil, notes: nil, sets: sets)])
    }

    func testAYearShowsWhatTheOtherPagesShowAndCountsCopiesOnce() async throws {
        let (store, reader) = try await open()
        // Twenty runs from January on, every fifth day; each a second time from a watch, half a minute later.
        let runs = days(from: "2025-01-03", every: 5, count: 20)
        try await store.upsertWorkouts(runs.enumerated().map { row($1, minutes: 40 + $0, km: 5 + Double($0) / 4) }, deviceId: "strap")
        try await store.upsertWorkouts(runs.enumerated().map { row($1, minutes: 40 + $0, km: 5 + Double($0) / 4, source: "apple-health", late: 30) }, deviceId: "apple-health")
        // Both recordings of a run measured its climb; it counts once.
        try await store.upsertWorkoutElevations(runs.flatMap { day in
            [("strap", "barometer", 0), ("apple-health", "apple-health", 30)].map { device, source, late in
                .init(key: .init(deviceId: device, startTs: ts(day) + late, sport: "Running"), ascentM: 50, descentM: nil, source: source, updatedAtTs: 1)
            }
        })
        // Eight strength sessions in the evening, a rise of the weight in each.
        let lifts = days(from: "2025-02-01", every: 7, count: 8)
        _ = try await store.upsertStrengthWorkouts(lifts.enumerated().map { lift($1, 60 + 2.5 * Double($0)) })
        _ = try await store.upsertDailyMetrics(days(from: "2025-01-01", every: 1, count: 120).enumerated().map { i, d in
            DailyMetric(day: d, totalSleepMin: 430, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil, restingHr: 58 - i / 30, avgHrv: 60,
                        recovery: 62, strain: 11, exerciseCount: nil, steps: nil)
        }, deviceId: "strap-noop")
        let goal = TrainingFacts.Goal(id: "g", title: "Hamburg", day: "2025-04-01", target: 10, unit: "km")
        let src = try await source(reader, now: "2026-02-01", goals: [goal])
        let year = await YearInSport.read(src, year: 2025, reader: reader)

        // The same figures as the year letter, the medals and the workout list.
        let letterOrNil = await YearReviewRead.letter(reader: reader, year: 2025, kind: .soFar, today: "2026-02-01", goals: nil, dismissedDetectedSpans: [])
        let letter = try XCTUnwrap(letterOrNil)
        let time = try XCTUnwrap(chapter(year, .time))
        XCTAssertEqual(time.value, letter.numbers["trainingMin"])
        XCTAssertEqual(time.basis.map(Double.init), letter.numbers["sessions"])
        XCTAssertEqual(time.months?[1], letter.numbers["trainingMinM2"])
        XCTAssertEqual(time.months?[11], 0, "a month without training after the first is a true zero")
        XCTAssertNil(time.before, "nothing before to compare with")
        XCTAssertGreaterThanOrEqual(time.basis ?? 0, 20)
        XCTAssertLessThan(time.basis ?? 99, 29, "a copy never counts")

        XCTAssertEqual(try XCTUnwrap(chapter(year, .distance)).value, 147.5, accuracy: 1e-6)
        let climb = try XCTUnwrap(chapter(year, .climb))
        XCTAssertEqual([climb.value, Double(climb.basis ?? 0), Double(climb.basisOf ?? 0)], [1_000, 20, 20])
        XCTAssertEqual(chapter(year, .days)?.dates, Set(runs + lifts).sorted())
        XCTAssertEqual(chapter(year, .weeks)?.dates, Medals.weeksOfTraining(src.facts).map(\.monday))
        XCTAssertEqual(chapter(year, .sport)?.name?.text, "Running")
        XCTAssertEqual(chapter(year, .partOfDay)?.name?.text, "morning")
        XCTAssertEqual(chapter(year, .partOfDay)?.hours?[10], 20)
        let exercise = try XCTUnwrap(chapter(year, .exercise))
        XCTAssertEqual([exercise.name?.text, exercise.name?.id], ["Barbell Bench Press", "0025"])
        XCTAssertEqual(exercise.value, 8)
        let heart = try XCTUnwrap(chapter(year, .restingHeartRate))
        XCTAssertEqual(heart.months?.prefix(5).map { $0 }, [58, 57, 56, 55, nil])
        XCTAssertEqual(heart.basis, 120)
        XCTAssertEqual(chapter(year, .strongestMonth)?.month, time.months?.firstIndex { $0 == time.months?.compactMap { $0 }.max() }.map { $0 + 1 })

        // The medals with the dates of their own page, and the records as they stood at the end of the year.
        let medals = try await Medals.sync(reader: reader, goals: [goal], dismissedDetectedSpans: [], now: ts("2026-02-01", 1_200), timeZone: zone, quiet: true).medals
        XCTAssertEqual(chapter(year, .medals)?.items.map(\.id), medals.map(\.id))
        XCTAssertEqual(chapter(year, .medals)?.items.map(\.day), medals.map(\.earnedDay))
        let press = try XCTUnwrap(chapter(year, .records)?.items.first { $0.medalKind == .weight })
        XCTAssertEqual([press.value, press.before], [77.5, 65])
        XCTAssertEqual(press.times, 5)
        XCTAssertEqual(press.day, lifts.last)
        XCTAssertEqual(year.years, [2025])
        XCTAssertEqual(year.through, "2025-12-31")
        XCTAssertFalse(year.isRunning)
    }

    func testReadingAYearWritesNoMedal() async throws {
        let (store, reader) = try await open()
        try await store.upsertWorkouts(days(from: "2025-01-03", every: 3, count: 12).map { row($0, km: 5) }, deviceId: "strap")
        _ = try await page(reader, 2025, now: "2025-03-01")
        let stored = try await store.medals()
        XCTAssertTrue(stored.isEmpty, "the medal page awards them, not a look at the year")
    }

    func testAThinChapterIsLeftOutAndAnEmptyYearHasNone() async throws {
        let (store, reader) = try await open()
        let twelve = days(from: "2025-05-01", every: 2, count: 12)
        // Four of the twelve have a distance, one a climb; half in the morning and half in the evening.
        try await store.upsertWorkouts(twelve.enumerated().map { row($1, minute: $0 % 2 == 0 ? 480 : 1_140, minutes: 30, sport: "Yoga", km: $0 < 4 ? 3 : nil) }, deviceId: "strap")
        let year = try await page(reader, 2025, now: "2025-06-01")
        XCTAssertEqual(year.chapters.map(\.kind), [.time, .days, .weeks, .sport, .medals])
        XCTAssertEqual(chapter(year, .time)?.months, [nil, nil, nil, nil, 360, 0] + [Double?](repeating: nil, count: 6))
        let none = try await page(reader, 2024, now: "2025-06-01")
        XCTAssertTrue(none.chapters.isEmpty)
        let future = try await page(reader, 2030, now: "2025-06-01")
        XCTAssertTrue(future.chapters.isEmpty)
    }

    func testTheYearBeforeIsComparedOnlyLikeWithLike() async throws {
        let (store, reader) = try await open()
        try await store.upsertWorkouts(days(from: "2024-01-05", every: 7, count: 100).map { row($0, minutes: 60, km: 8) }, deviceId: "strap")
        // A running year against the same days of the year before.
        let running = try await page(reader, 2025, now: "2025-04-01")
        XCTAssertTrue(running.isRunning)
        XCTAssertEqual(chapter(running, .time)?.basis, 13)
        XCTAssertEqual(chapter(running, .time)?.before, 13 * 60, "5 January to 1 April 2024, not the whole year")
        XCTAssertEqual(try XCTUnwrap(chapter(running, .distance)?.before), 13 * 8, accuracy: 1e-6)
        // The first year on record has nothing to stand against.
        let first = try await page(reader, 2024, now: "2025-04-01")
        XCTAssertNil(chapter(first, .time)?.before)

        // Recording began in June: a half year is no measure for a whole one.
        let (late, lateReader) = try await open()
        try await late.upsertWorkouts(days(from: "2024-06-05", every: 5, count: 100).map { row($0) }, deviceId: "strap")
        let whole = try await page(lateReader, 2025, now: "2026-01-02")
        XCTAssertNotNil(chapter(whole, .time))
        XCTAssertNil(chapter(whole, .time)?.before)

        // Climb measured in every run of one year and in a few of the other is not compared, the time is.
        let (mixed, mixedReader) = try await open()
        let all = days(from: "2024-01-02", every: 7, count: 104)
        try await mixed.upsertWorkouts(all.map { row($0, km: 8) }, deviceId: "strap")
        let measured = all.filter { $0 >= "2025" } + all.filter { $0 < "2025" }.prefix(6)
        try await mixed.upsertWorkoutElevations(measured.map { .init(key: .init(deviceId: "strap", startTs: ts($0), sport: "Running"), ascentM: 40, descentM: nil, source: "barometer", updatedAtTs: 1) })
        let hills = try await page(mixedReader, 2025, now: "2026-01-02")
        XCTAssertNotNil(chapter(hills, .time)?.before)
        XCTAssertNotNil(chapter(hills, .climb))
        XCTAssertNil(chapter(hills, .climb)?.before)
    }

    func testBestTimesAreThoseOfTheYearAndSayWhetherTheyStillStand() async throws {
        let (store, reader) = try await open()
        // Three years of 3 km runs at an even pace; the fastest in 2024.
        for (year, mps) in [("2023", 3.0), ("2024", 3.6), ("2025", 3.3)] {
            for (i, day) in days(from: "\(year)-01-04", every: 9, count: 12).enumerated() {
                let speed = mps - Double(i % 3) * 0.1, seconds = Int(3_000 / speed), start = ts(day)
                try await store.upsertWorkouts([row(day, minutes: seconds / 60, km: 3)], deviceId: "strap")
                let line = RouteMatch.encode([RouteFix(lat: 48, lon: 11), RouteFix(lat: 48 + 3_000 / 111_195, lon: 11)])
                let key = WorkoutKey(deviceId: "strap", startTs: start, sport: "Running")
                try await store.setWorkoutRoutePolyline(line, key: key)
                _ = try await RouteDigests.refresh(store: store, now: 1)
                _ = try await RouteDigests.put((0...seconds).map { TimedFix(lat: 48 + Double($0) * speed / 111_195, lon: 11, ts: Double(start + $0)) }, for: key, store: store, now: 1)
            }
        }
        let src = try await source(reader, now: "2026-01-02")
        let all = try await RouteBook.bests(.running, store: store, timeZone: zone)
        for (year, ever) in [(2024, true), (2025, false)] {
            let read = await YearInSport.read(src, year: year, reader: reader)
            let km = try XCTUnwrap(chapter(read, .bestTimes)?.items.first)
            XCTAssertEqual(km.distanceM, 1_000)
            XCTAssertEqual(km.isBestEver, ever)
            XCTAssertEqual(km.day?.prefix(4), "\(year)"[...])
            XCTAssertEqual(km.value == all.boards[0].places[0].seconds, ever)
            XCTAssertNotNil(km.before)
        }
    }

    func testTheSharedYearHoldsNothingPrivate() async throws {
        let (store, reader) = try await open()
        let secrets = ["Seaside Villa", "Doctor Miller", "Lose weight in Hamburg"]
        let runs = days(from: "2025-01-03", every: 3, count: 60)
        try await store.upsertWorkouts(runs.enumerated().map { row($1, sport: $0 % 2 == 0 ? "Morning run Seaside Villa" : "Seaside Villa", km: 5 + Double($0)) }, deviceId: "strap")
        _ = try await store.upsertStrengthWorkouts(days(from: "2025-02-01", every: 7, count: 8).enumerated().map { lift($1, 60 + 5 * Double($0), id: "own", title: "Knee plan Doctor Miller") })
        _ = try await store.upsertDailyMetrics(days(from: "2025-01-01", every: 1, count: 200).map {
            DailyMetric(day: $0, totalSleepMin: 430, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil, restingHr: 51, avgHrv: 63,
                        recovery: 62, strain: 11, exerciseCount: nil, steps: nil)
        }, deviceId: "strap-noop")
        let year = try await page(reader, 2025, now: "2026-01-02", goals: [.init(id: "g", title: secrets[2], day: "2025-06-01", target: 71.5, unit: "kg")])
        func text(_ y: YearInSport) throws -> String { String(decoding: try JSONEncoder().encode(y), as: UTF8.self) }
        let own = try text(year)
        for s in secrets { XCTAssertTrue(own.contains(s), "the wearer's own page shows \(s)") }

        let shared = year.forSharing()
        let out = try text(shared)
        for s in secrets + ["71.5", "strap", "\"id\"", "own"] { XCTAssertFalse(out.contains(s), s) }
        XCTAssertFalse(shared.chapters.contains { $0.kind.isHealth || $0.hours != nil })
        XCTAssertNotNil(chapter(year, .partOfDay))
        XCTAssertEqual(shared.chapters.map(\.kind), year.chapters.map(\.kind).filter { !$0.isHealth && $0 != .partOfDay })
        XCTAssertEqual(shared.chapters.map(\.value), year.chapters.filter { !$0.kind.isHealth && $0.kind != .partOfDay }.map(\.value))
        XCTAssertEqual(Set(chapter(shared, .sport)?.items.map(\.name?.text) ?? []), ["Running", nil])
        let health = year.forSharing(includeHealth: true)
        XCTAssertEqual(chapter(health, .restingHeartRate)?.value, 51)
        XCTAssertEqual(chapter(health, .hrv)?.value, 63)

        XCTAssertEqual(YearInSport.commonSport("TraditionalStrengthTraining"), "Strength Training")
        XCTAssertEqual(YearInSport.commonSport("Swimming"), "Swimming")
        XCTAssertEqual(YearInSport.commonSport("Padel"), "Padel")
        XCTAssertTrue(YearInSport.isCatalogueExercise("Barbell Bench Press"))
    }

    func testPairsWaitingForAnAnswerAreNamed() async throws {
        let (store, reader) = try await open()
        let runs = days(from: "2025-01-03", every: 5, count: 12)
        try await store.upsertWorkouts(runs.map { row($0, minutes: 60) }, deviceId: "strap")
        // Seven minutes later on another device: likely the same, not surely.
        try await store.upsertWorkouts([row(runs[0], minutes: 55, source: "apple-health", late: 420)], deviceId: "apple-health")
        let year = try await page(reader, 2025, now: "2025-06-01")
        XCTAssertEqual(year.undecided, 1)
        XCTAssertNotNil(YearText.undecided(1))
        XCTAssertNil(YearText.undecided(0))
    }

    /// Ten years: 260 sessions a year with a copy from a watch, half with a route, strength logs and daily rows.
    func testTenYearsAreFast() async throws {
        let (store, reader) = try await open()
        var strap: [WorkoutRow] = [], watch: [WorkoutRow] = [], lifts: [HevyWorkout] = [], digests: [RouteDigestRow] = [], heights: [WorkoutElevationRow] = []
        for (i, day) in days(from: "2016-01-01", every: 1, count: 3_650).enumerated() where i % 7 < 5 {
            if i % 7 == 1 || i % 7 == 3 { lifts.append(lift(day, 60 + Double(i / 20), id: "\(25 + i % 9)", title: "Exercise \(i % 9)")); continue }
            let r = row(day, minutes: 50 + i / 365, sport: i % 2 == 0 ? "Running" : "Cycling", km: 9 + Double(i % 13))
            strap.append(r)
            watch.append(row(day, minutes: 50 + i / 365, sport: r.sport, km: 9 + Double(i % 13), source: "apple-health", late: 20))
            let key = WorkoutKey(deviceId: "strap", startTs: r.startTs, sport: r.sport)
            heights.append(.init(key: .init(deviceId: "apple-health", startTs: r.startTs + 20, sport: r.sport), ascentM: 80, descentM: nil, source: "apple-health", updatedAtTs: 1))
            let marks = [BestTimes.Mark(distanceM: 5_000, seconds: 1_500 + Double(i % 200), startTs: Double(r.startTs)), .init(distanceM: 10_000, seconds: 3_200 + Double(i % 300), startTs: Double(r.startTs))]
            digests.append(RouteDigestRow(key: key, source: "points", version: RouteDigests.version, pointsAsked: true, track: "", marks: String(decoding: try JSONEncoder().encode(marks), as: UTF8.self), updatedTs: 1))
        }
        try await store.upsertWorkouts(strap, deviceId: "strap")
        try await store.upsertWorkouts(watch, deviceId: "apple-health")
        _ = try await store.upsertStrengthWorkouts(lifts)
        try await store.upsertWorkoutElevations(heights)
        try await store.saveRouteDigests(digests)
        _ = try await store.upsertDailyMetrics(days(from: "2016-01-01", every: 1, count: 3_650).map {
            DailyMetric(day: $0, totalSleepMin: 430, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil, restingHr: 55, avgHrv: 60,
                        recovery: 62, strain: 11, exerciseCount: nil, steps: nil)
        }, deviceId: "strap-noop")
        func measure<T>(_ work: () async throws -> T) async rethrows -> (T, Double) {
            let start = Date()
            let out = try await work()
            return (out, Date().timeIntervalSince(start))
        }
        let goals = [TrainingFacts.Goal(id: "g", title: "A half marathon", day: "2024-05-05", target: 21.1, unit: "km")]
        _ = try await source(reader, now: "2025-12-27", goals: goals)   // the first read also writes the links between the copies
        let (src, reading) = try await measure { try await self.source(reader, now: "2025-12-27", goals: goals) }
        let (year, building) = await measure { await YearInSport.read(src, year: 2024, reader: reader) }
        print("YEAR-IN-SPORT ten years: \(strap.count + watch.count) rows, \(lifts.count) strength logs, read \(reading) s, one year \(building) s")
        XCTAssertEqual(year.years.count, 10)
        XCTAssertEqual(year.chapters.count, YearInSport.Kind.allCases.count, "\(Set(YearInSport.Kind.allCases).subtracting(year.chapters.map(\.kind)))")
        XCTAssertLessThan(reading, 5)
        XCTAssertLessThan(building, 1)
    }

    func testWords() {
        var all = YearInSport.Kind.allCases.map(YearText.title)
        for kind in YearInSport.Kind.allCases {
            var c = YearInSport.Chapter(kind, 1, .count, basis: 3, basisOf: 5)
            all.append(YearText.line(c))
            c.basisOf = 3
            all.append(YearText.line(c))
        }
        for running in [true, false] {
            let y = YearInSport(year: 2025, through: "2025-12-31", isRunning: running, chapters: [], years: [], undecided: 0)
            all += [YearText.title(y), YearText.before(y)]
        }
        all += ["morning", "afternoon", "evening", "night"].map(YearText.partOfDay)
        all += [YearText.hidden(.sport), YearText.hidden(.exercise), YearText.hidden(.goal), YearText.bestEver, YearText.empty(2025), YearText.shareNote, YearText.shareHealth]
        all += [YearText.undecided(1), YearText.undecided(2)].compactMap { $0 }
        for p in all {
            XCTAssertFalse(p.english.isEmpty)
            for bad in ["—", "–", " - ", "%", "RMSSD"] { XCTAssertFalse(p.english.contains(bad), p.english) }
        }
        let ids = Dictionary(all.map { ($0.id, $0.key) }, uniquingKeysWith: { a, b in XCTAssertEqual(a, b); return a })
        XCTAssertEqual(Set(ids.values).count, ids.count)
        XCTAssertEqual(YearText.empty(2025).english, "Not enough training in 2025 yet. This page begins with 10 sessions.")
    }

    func testThePageOpensWithTheYearThatHasSomethingToShow() {
        func facts(_ counts: [Int: Int]) -> TrainingFacts {
            TrainingFacts(sessions: counts.flatMap { year, count in
                (0..<count).map { i in
                    TrainingFacts.Session(id: "\(year)-\(i)", day: WallClock.shift("\(year)-01-01", by: i), startTs: i, sport: "Running", kind: .endurance, minutes: 30)
                }
            })
        }
        func entry(_ counts: [Int: Int], _ today: String) -> YearInSport.Entry? { YearInSport.entry(facts(counts), today: today) }
        XCTAssertNil(entry([2025: 9, 2026: 9], "2026-06-01"), "no way in before there is a page")
        XCTAssertEqual(entry([2025: 40, 2026: 12], "2026-01-20"), .init(year: 2025, sessions: 40, isRunning: false, isSeason: true), "January looks back")
        XCTAssertEqual(entry([2026: 12], "2026-01-20"), .init(year: 2026, sessions: 12, isRunning: true, isSeason: true))
        XCTAssertEqual(entry([2025: 40, 2026: 4], "2026-02-20"), .init(year: 2025, sessions: 40, isRunning: false, isSeason: false))
        XCTAssertEqual(entry([2025: 40, 2026: 30], "2026-12-05"), .init(year: 2026, sessions: 30, isRunning: true, isSeason: true))
        XCTAssertEqual(YearInSport.opening(years: [], today: "2026-05-05"), 2026)
        XCTAssertEqual(YearInSport.opening(years: [2022], today: "2026-05-05"), 2022)
    }

    func testAYearWithTooLittleSaysHowMuchThereIs() async throws {
        let (store, reader) = try await open()
        try await store.upsertWorkouts(days(from: "2025-03-01", every: 4, count: 4).map { row($0) }, deviceId: "strap")
        let year = try await page(reader, 2025, now: "2025-08-01")
        XCTAssertTrue(year.chapters.isEmpty)
        XCTAssertEqual(year.sessions, 4)
        let entry = try await YearInSport.entry(reader: reader, dismissedDetectedSpans: [], now: ts("2025-08-01"), timeZone: zone)
        XCTAssertNil(entry)
    }
}
