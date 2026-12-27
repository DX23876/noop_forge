import XCTest
import StrandAnalytics
import WhoopStore
import GRDB
@testable import StrandCore

final class MedalsTests: XCTestCase {
    private typealias Facts = TrainingFacts

    private func ts(_ day: String) -> Int { WallClock.moment(day: day, minute: 600, timeZone: TimeZone(identifier: "UTC")!)! }
    private func run(_ day: String, km: Double? = nil, minutes: Double = 30, sport: String = "Running", id: String? = nil) -> Facts.Session {
        .init(id: id ?? "s\(day)", day: day, startTs: ts(day), sport: sport, kind: .endurance, minutes: minutes, distanceKm: km)
    }
    private func lift(_ day: String, kg: Double?, reps: Int = 5, sets: Int = 3, key: String = "bench") -> Facts.Lift {
        .init(workoutId: "w\(day)", day: day, startTs: ts(day), exerciseKey: key, title: "Bench press", weightKg: kg, reps: reps, sets: sets)
    }
    private func sync(_ facts: Facts, _ rows: [MedalRow] = [], today: String = "2026-03-31", quiet: Bool = false) -> Medals.Change {
        Medals.reconcile(facts, awarded: rows, today: today, now: 99, quiet: quiet)
    }
    private func apply(_ change: Medals.Change, to rows: [MedalRow]) -> [MedalRow] {
        let written = Set(change.write.map(\.id)).union(change.remove)
        return rows.filter { !written.contains($0.id) } + change.write
    }

    func testARecordNeedsThreeEarlierSessionsAndCountsItsRises() throws {
        // Mondays, so no week of training is among the medals.
        let days = ["2026-01-05", "2026-01-12", "2026-01-19", "2026-01-26", "2026-02-02", "2026-02-09"]
        let kg = [60.0, 70, 65, 70, 72.5, 75]
        let facts = Facts(lifts: zip(days, kg).map { lift($0, kg: $1) })
        XCTAssertTrue(sync(Facts(lifts: Array(facts.lifts.prefix(4)))).medals.isEmpty, "the first sessions find the level, an equal weight is no record")
        let medal = try XCTUnwrap(sync(facts).medals.first)
        XCTAssertEqual(sync(facts).medals.count, 1)
        XCTAssertEqual(medal.id, "record.weight.bench")
        XCTAssertEqual(medal.group, .records)
        XCTAssertEqual(medal.earnedDay, "2026-02-02")
        XCTAssertEqual([medal.value, medal.before], [75, 72.5])
        XCTAssertEqual(medal.times, 2)
        XCTAssertEqual(medal.reps, 5)
        XCTAssertEqual(medal.latestDay, "2026-02-09")
    }

    func testRoundingBetweenPoundsAndKilogramsIsNoRecord() {
        func medals(_ last: Double) -> Int {
            sync(Facts(lifts: zip(["2026-01-05", "2026-01-12", "2026-01-19", "2026-01-26"], [45.359237, 40, 45.359237, last]).map { lift($0, kg: $1) })).medals.count
        }
        XCTAssertEqual(medals(45.36), 0); XCTAssertEqual(medals(45.4), 1)
    }

    func testADistanceRecordIgnoresTheErrorOfTheWatch() {
        func medals(_ last: Double) -> [Medals.Medal] {
            sync(Facts(sessions: zip(["2026-01-05", "2026-01-12", "2026-01-19", "2026-01-26"], [5, 10, 8, last]).map { run($0, km: $1) })).medals
        }
        XCTAssertTrue(medals(10.05).isEmpty)
        XCTAssertEqual(medals(10.5).map(\.id), ["record.distance.running"])
    }

    func testWeeksCountInTotalAndABreakCostsNothing() throws {
        // Two days in each of four weeks, months apart, and a week with one day only.
        let mondays = ["2025-03-03", "2025-06-02", "2025-06-09", "2026-01-05"]
        let sessions = mondays.flatMap { [run($0), run(WallClock.shift($0, by: 3))] } + [run("2026-02-02")]
        let change = sync(Facts(sessions: sessions))
        XCTAssertEqual(change.medals.map(\.id), ["weeks.training.4", "weeks.training.1"])
        XCTAssertEqual(change.medals.map(\.earnedDay), ["2026-01-08", "2025-03-06"], "dated to the day that completed the week")
        XCTAssertEqual(Medals.ahead(Facts(sessions: sessions)).first, .init(id: "weeks.training.10", group: .weeks, kind: .trainingWeeks, have: 4, need: 10))
        // A session of a few minutes does not make a day of training.
        XCTAssertTrue(sync(Facts(sessions: [run("2026-01-05"), run("2026-01-06", minutes: 4)])).medals.isEmpty)
        // Sets logged without a session among the workouts count for both series.
        XCTAssertEqual(Set(sync(Facts(lifts: [lift("2026-01-05", kg: nil), lift("2026-01-07", kg: nil)])).medals.map(\.id)),
                       ["weeks.training.1", "weeks.strength.1"])
    }

    func testAMedalIsAwardedOnceKeepsItsDateAndGoesWithItsWorkout() throws {
        let days = ["2026-03-02", "2026-03-09", "2026-03-16", "2026-03-23", "2026-03-30"]
        let facts = Facts(lifts: zip(days, [60.0, 60, 60, 65, 70]).map { lift($0, kg: $1) }, goals: [.init(id: "g", title: "10 km", day: "2026-03-29")])
        let first = sync(facts)
        XCTAssertEqual(first.medals.filter(\.isNew).map(\.id), ["goal.g"], "the record is older than a week")
        var rows = apply(first, to: [])
        XCTAssertEqual(sync(facts, rows).write, [], "nothing changes on a second look")

        // Older training imported later could date it earlier; the awarded date stays.
        let older = Facts(lifts: ["2025-01-06", "2025-01-13", "2025-01-20"].map { lift($0, kg: 40) } + facts.lifts, goals: facts.goals)
        XCTAssertEqual(sync(older, rows).medals.first { $0.kind == .weight }?.earnedDay, "2026-03-23")

        // The workout that earned it is deleted; a later one still stands for it, silently.
        let without = Facts(lifts: facts.lifts.filter { $0.day != "2026-03-23" }, goals: facts.goals)
        let moved = sync(without, rows)
        XCTAssertEqual(moved.medals.first { $0.kind == .weight }?.earnedDay, "2026-03-30")
        XCTAssertEqual(moved.medals.first { $0.kind == .weight }?.isNew, false)
        rows = apply(moved, to: rows)

        // Both are gone: so is the medal. The goal was removed as well.
        let none = sync(Facts(lifts: Array(facts.lifts.prefix(3))), rows)
        XCTAssertTrue(none.medals.isEmpty)
        XCTAssertEqual(Set(none.remove), ["record.weight.bench", "goal.g"])
    }

    func testNothingIsCelebratedWhileTheSafetyLayerSaysSo() {
        let facts = Facts(goals: [.init(id: "g", title: "x", day: "2026-03-31")])
        let quiet = sync(facts, quiet: true)
        XCTAssertEqual(quiet.medals.map(\.isNew), [false])
        XCTAssertEqual(sync(facts, apply(quiet, to: [])).medals.map(\.isNew), [false], "nor later")
        // One that was waiting is not shown either.
        XCTAssertEqual(sync(facts, apply(sync(facts), to: []), quiet: true).medals.map(\.isNew), [false])
    }

    func testRecordsTogetherHaveTheirOwnMedals() {
        let lifts = (0..<8).map { lift(WallClock.shift("2026-01-05", by: 7 * $0), kg: 50 + Double($0)) }
        let medals = sync(Facts(lifts: lifts)).medals
        XCTAssertEqual(medals.first { $0.kind == .recordCount }?.id, "records.5")
        XCTAssertEqual(medals.first { $0.kind == .recordCount }?.earnedDay, "2026-02-23")
    }

    func testSyncReadsTheStoreAndADeletedWorkoutTakesItsMedalBack() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let zone = TimeZone(identifier: "Europe/Berlin")!
        let now = ts("2026-02-03")
        let rows = zip(["2026-01-05", "2026-01-12", "2026-01-19", "2026-01-26", "2026-02-02"], [5.0, 5, 5, 5, 8]).map { day, km in
            WorkoutRow(startTs: ts(day), endTs: ts(day) + 1800, sport: "Running", source: "manual", durationS: 1800, energyKcal: nil,
                       avgHr: nil, maxHr: nil, strain: nil, distanceM: km * 1000, zonesJSON: nil, notes: nil, steps: nil)
        }
        try await store.upsertWorkouts(rows, deviceId: "my-whoop")
        func read() async throws -> [Medals.Medal] {
            try await Medals.sync(reader: reader, goals: [], dismissedDetectedSpans: [], now: now, timeZone: zone, quiet: false).medals
        }
        let medals = try await read()
        XCTAssertEqual(medals.map(\.id), ["record.distance.running"])
        XCTAssertEqual(medals.first?.isNew, true)
        XCTAssertEqual(medals.first?.value, 8)
        try await store.registryWriter.write { db in
            try db.execute(sql: "DELETE FROM workout WHERE startTs = ?", arguments: [rows[4].startTs])
        }
        let after = try await read(), left = try await store.medals()
        XCTAssertTrue(after.isEmpty)
        XCTAssertTrue(left.isEmpty)
    }

    func testWordsNeverPressOrThreaten() {
        var all = Medals.Kind.allCases.flatMap { [MedalText.title($0, count: 1), MedalText.title($0, count: 5), MedalText.line($0)] }
        all += Medals.Group.allCases.map(MedalText.group) + Quests.Kind.allCases.map(MedalText.title)
        all += Quests.Rest.allCases.map(MedalText.rest) + [MedalText.scope]
        for phrase in all {
            let text = phrase.english.lowercased()
            for word in ["streak", "lose", "lost", "miss", "must", "fail", "coin", "—", "–"] {
                XCTAssertFalse(text.contains(word), "\(phrase.id): \(text)")
            }
        }
        XCTAssertEqual(Set(all.map(\.id)).count, Set(all.map(\.key)).count)
    }
}

final class QuestsTests: XCTestCase {
    // 2026-03-30 is a Monday.
    private let monday = "2026-03-30"
    private let open = Quests.Advice(stance: .steady, noProgression: false, comeback: false)

    private func ts(_ day: String) -> Int { WallClock.moment(day: day, minute: 600, timeZone: TimeZone(identifier: "UTC")!)! }
    private func session(_ day: String, minutes: Double, km: Double? = nil) -> TrainingFacts.Session {
        .init(id: "s\(day)", day: day, startTs: ts(day), sport: "Running", kind: .endurance, minutes: minutes, distanceKm: km)
    }
    /// One session a week, the oldest of the four weeks first.
    private func weeks(_ minutes: [Double], km: [Double]? = nil) -> TrainingFacts {
        TrainingFacts(sessions: minutes.enumerated().filter { $0.element > 0 }.map { i, m in
            session(WallClock.shift(monday, by: -7 * (minutes.count - i)), minutes: m, km: km?[i])
        })
    }
    private func board(_ facts: TrainingFacts, _ advice: Quests.Advice? = nil, chosen: [QuestRow] = [], today: String? = nil) -> Quests.Board {
        Quests.board(facts, advice: advice ?? open, chosen: chosen, today: today ?? monday, firstWeekday: 2)
    }

    func testTheTargetIsAlwaysAboveTheUsualAndNeverMoreThanATenth() {
        for kind in Quests.Kind.allCases {
            var offered = 0
            for tenth in 1...6000 {
                let usual = Double(tenth) / 10
                guard let target = Quests.target(usual: usual, kind: kind) else { continue }
                offered += 1
                XCTAssertGreaterThan(target, usual, "\(kind) \(usual)")
                XCTAssertLessThanOrEqual(target, usual * 1.1 + 0.051, "\(kind) \(usual)")
            }
            XCTAssertGreaterThan(offered, 4000, "\(kind)")
        }
        XCTAssertEqual(Quests.target(usual: 100, kind: .trainingMinutes), 105)
        XCTAssertEqual(Quests.target(usual: 20, kind: .distance), 21)
        XCTAssertEqual(Quests.target(usual: 20, kind: .strengthSets), 21)
        XCTAssertNil(Quests.target(usual: 5, kind: .strengthSets), "one more set would be a fifth")
    }

    func testOffersComeFromTheUsualWeek() {
        let b = board(weeks([100, 120, 100, 100], km: [20, 20, 30, 20]))
        XCTAssertNil(b.rest)
        XCTAssertEqual(b.weekStart, monday)
        XCTAssertEqual(b.weekEnd, "2026-04-05")
        XCTAssertEqual(b.quests, [
            .init(kind: .trainingMinutes, subject: nil, usual: 100, target: 105, unit: "min", have: 0, state: .offered),
            .init(kind: .distance, subject: "Running", usual: 20, target: 21, unit: "km", have: 0, state: .offered)])
        XCTAssertEqual(board(weeks([0, 0, 100, 100])).rest, .learning)
        XCTAssertEqual(board(weeks([100, 100, 100, 50])).rest, .belowUsual)
        XCTAssertEqual(board(weeks([100, 100, 100, 100]), today: "2026-04-02").rest, .lateInWeek)
        XCTAssertNil(board(weeks([100, 100, 100, 100]), today: "2026-04-01").rest)
    }

    func testTheAdviceOfTheAppComesFirst() {
        let facts = weeks([100, 100, 100, 100])
        for (advice, rest) in [(Quests.Advice(stance: .rest, noProgression: false, comeback: false), Quests.Rest.advice),
                               (.init(stance: .easy, noProgression: false, comeback: false), .advice),
                               (.init(stance: .push, noProgression: false, comeback: true), .comeback),
                               (.init(stance: .push, noProgression: true, comeback: true), .noProgression)] {
            let b = board(facts, advice)
            XCTAssertEqual(b.rest, rest)
            XCTAssertTrue(b.quests.isEmpty)
        }
        XCTAssertFalse(board(facts, .init(stance: nil, noProgression: false, comeback: false)).quests.isEmpty, "no advice yet holds nothing back")
    }

    func testAnAcceptedOneKeepsItsNumbersAndADismissedOneStaysAway() throws {
        var facts = weeks([100, 100, 100, 100])
        let accepted = try Quests.choose(.accepted, kind: .trainingMinutes, board: board(facts), now: 5).get()
        facts.sessions.append(session(monday, minutes: 60))
        // More history arrives and the usual changes; the accepted target does not.
        facts.sessions.append(session("2026-03-24", minutes: 80))
        var b = board(facts, .init(stance: .rest, noProgression: false, comeback: false), chosen: [accepted], today: "2026-04-03")
        XCTAssertEqual(b.quests, [.init(kind: .trainingMinutes, subject: nil, usual: 100, target: 105, unit: "min", have: 60, state: .accepted)])
        XCTAssertEqual(b.rest, .advice)
        facts.sessions.append(session("2026-04-04", minutes: 45))
        b = board(facts, chosen: [accepted], today: "2026-04-04")
        XCTAssertEqual(b.quests.first?.state, .done)
        // The next week starts without it.
        XCTAssertFalse(board(facts, chosen: [accepted], today: "2026-04-06").quests.contains { $0.state != .offered })

        let dismissed = try Quests.choose(.dismissed, kind: .trainingMinutes, board: b, now: 6).get()
        XCTAssertTrue(board(facts, chosen: [dismissed], today: "2026-03-31").quests.isEmpty)
        XCTAssertEqual(Quests.choose(.accepted, kind: .strengthSets, board: b, now: 6), .failure(.notOffered))
        XCTAssertEqual(Quests.choose(.accepted, kind: .trainingMinutes, board: b, now: 6), .failure(.notOffered))
    }

    func testMyGoalsShowsOneCardOnTheFirstDaysAndNoneAfterAnAnswer() throws {
        let facts = weeks([100, 120, 100, 100], km: [20, 20, 30, 20])
        func card(_ facts: TrainingFacts, _ advice: Quests.Advice? = nil, chosen: [QuestRow] = [], today: String? = nil) -> Quests.Card? {
            Quests.card(board(facts, advice, chosen: chosen, today: today))
        }
        guard case .offer(let offer)? = card(facts) else { return XCTFail("two are possible, one is shown") }
        XCTAssertEqual(offer.kind, .trainingMinutes)
        XCTAssertNil(card(facts, today: "2026-04-02"), "nothing new late in the week, and no word about it")

        let resting = Quests.Advice(stance: .rest, noProgression: false, comeback: false)
        XCTAssertEqual(card(facts, resting), .rest(.advice))
        XCTAssertNil(card(facts, resting, today: "2026-04-03"))
        XCTAssertEqual(card(weeks([0, 0, 100, 100])), .learning(have: 2, need: 3))
        XCTAssertNil(card(TrainingFacts(), resting), "nobody without training is told to rest")

        let left = try Quests.choose(.dismissed, kind: .trainingMinutes, board: board(facts), now: 1).get()
        XCTAssertNil(card(facts, chosen: [left]), "the next one does not step in for the one that was left")

        let taken = try Quests.choose(.accepted, kind: .trainingMinutes, board: board(facts), now: 1).get()
        var more = facts
        more.sessions.append(session(monday, minutes: 60))
        guard case .taken(let quests, let rest)? = card(more, resting, chosen: [taken], today: "2026-04-05") else { return XCTFail("stays to the end of its week") }
        XCTAssertEqual(quests.map(\.state), [.accepted])
        XCTAssertEqual(rest, .advice)
        more.sessions.append(session("2026-04-01", minutes: 50))
        guard case .taken(let done, let none)? = card(more, resting, chosen: [taken], today: "2026-04-02") else { return XCTFail() }
        XCTAssertEqual(done.map(\.state), [.done])
        XCTAssertNil(none, "what is done needs no advice")
        XCTAssertNil(card(facts, resting, chosen: [taken], today: "2026-04-09"), "a week that ended without it ends without a word")
    }
}
