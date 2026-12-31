import XCTest
@testable import StrandCore
import StrandTraining
import WhoopStore

/// The record day, the ladders and the quick counter over a real store.
final class RecordsBookTests: XCTestCase {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!
    /// 2027-01-15 12:00 in Berlin.
    private let noon = 1_800_010_800

    private func workout(_ id: String, _ reps: [Int], at ts: Int, kg: Double? = nil, minutes: Int = 30, rir: Double? = nil) -> NativeWorkout {
        let sets = reps.enumerated().map { n, r in
            NativeWorkoutSet(index: n, weightKg: kg, reps: r, effort: rir.flatMap { TrainingEffortRating(scale: .rir, value: $0) }, isCompleted: true)
        }
        return NativeWorkout(id: UUID(), title: "w", startedAt: ts, endedAt: ts + minutes * 60, plannedDay: WallClock.reading(ts, timeZone: berlin).day,
                             routineIds: [], exercises: [NativeWorkoutExercise(exerciseId: id, sets: sets)], tracker: nil)
    }

    func testTheFixedMomentIsWhatTheTestsSay() {
        let r = WallClock.reading(noon, timeZone: berlin)
        XCTAssertEqual(r.day, "2027-01-15"); XCTAssertEqual(r.minute, 12 * 60)
    }

    func testASecondTapWithTheSameTokenIsTheSameTap() async throws {
        let store = try await WhoopStore.inMemory()
        let first = try await RepCounterBook.log(.pushUps, reps: 20, token: "a", store: store, now: noon, timeZone: berlin)
        let again = try await RepCounterBook.log(.pushUps, reps: 20, token: "a", store: store, now: noon + 1, timeZone: berlin)
        XCTAssertTrue(first); XCTAssertFalse(again)
        let wrong = try await RepCounterBook.log(.pushUps, reps: 0, token: "b", store: store, now: noon, timeZone: berlin)
        XCTAssertFalse(wrong)
        let board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        XCTAssertEqual(board.rows.first?.move, .pushUps); XCTAssertEqual(board.rows.first?.total, 20); XCTAssertEqual(board.lastTapId, "a")
        try await store.deleteQuickSet(id: "a")
        let after = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        XCTAssertEqual(after.rows.first?.total, 0); XCTAssertNil(after.lastTapId)
    }

    func testTheUndoTakesTheLastOfTwoTapsInOneSecond() async throws {
        let store = try await WhoopStore.inMemory()
        for (token, reps) in [("m", 10), ("z", 20), ("a", 5)] {
            _ = try await RepCounterBook.log(.pushUps, reps: reps, token: token, store: store, now: noon, timeZone: berlin)
        }
        var board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        XCTAssertEqual(board.lastTapId, "a"); XCTAssertEqual(board.lastTapReps, 5)
        let newest = try await store.lastQuickSet(day: "2027-01-15")
        XCTAssertEqual(newest?.id, "a", "the store names the same one")
        try await store.deleteQuickSet(id: "a")
        board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        XCTAssertEqual(board.lastTapId, "z")
        // An older moment that arrives late is not the last tap.
        _ = try await RepCounterBook.log(.squats, reps: 8, token: "late", store: store, now: noon - 60, timeZone: berlin)
        board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        XCTAssertEqual(board.lastTapId, "z")
    }

    func testTheDayTurnsAtFour() async throws {
        XCTAssertEqual(RepCounterBook.day(noon + 15 * 3_600, timeZone: berlin), "2027-01-15", "three in the morning")
        XCTAssertEqual(RepCounterBook.day(noon + 16 * 3_600, timeZone: berlin), "2027-01-16")
        let turn = RepCounterBook.turn(after: noon, day: "2027-01-15", timeZone: berlin)
        XCTAssertEqual(turn, noon + 16 * 3_600)
        XCTAssertEqual(RepCounterBook.day(noon, timeZone: TimeZone(identifier: "Pacific/Auckland")!), "2027-01-15")
        XCTAssertEqual(RepCounterBook.day(noon, timeZone: TimeZone(identifier: "Pacific/Honolulu")!), "2027-01-14")
    }

    func testAWorkoutAddsToTheDayAndHidesItsOwnTaps() async throws {
        let sets = LoggedReps.flatten(native: [workout("exdb:0662", [15, 12], at: noon)], imported: [], exercises: [])
        let logged = RepCounterBook.workouts(sets, timeZone: berlin)
        let taps = [RepCounter.Tap(id: "1", move: .pushUps, day: "2027-01-15", ts: noon + 60, reps: 15),
                    RepCounter.Tap(id: "2", move: .pushUps, day: "2027-01-15", ts: noon + 5 * 3_600, reps: 20)]
        let b = RepCounterBook.board(taps: taps, workouts: logged, settings: RepCounterSettings(targets: ["pushUps": 40]), today: "2027-01-15", now: noon, timeZone: berlin)
        let row = try XCTUnwrap(b.rows.first)
        XCTAssertEqual(row.total, 47); XCTAssertEqual(row.fromWorkouts, 27); XCTAssertTrue(row.met); XCTAssertEqual(row.streak, 1); XCTAssertEqual(row.week.count, 7)
    }

    func testTargetsAreKeptAndTakenAway() async throws {
        let store = try await WhoopStore.inMemory()
        try await RepCounterBook.change(move: .squats, amount: 25, target: 100, first: true, store: store, now: noon)
        var board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        XCTAssertEqual(board.rows.first?.move, .squats); XCTAssertEqual(board.rows.first?.target, 100); XCTAssertEqual(board.rows.first?.amount, 25)
        try await RepCounterBook.change(move: .squats, target: 0, store: store, now: noon)
        board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        XCTAssertNil(board.rows.first?.target)
    }

    func testARunOfDaysIsCountedPastTheFourWeeksOfTheBoard() async throws {
        let store = try await WhoopStore.inMemory()
        try await RepCounterBook.change(move: .pushUps, target: 20, store: store, now: noon)
        // Yesterday and the 149 days before it; today is still open.
        for n in 1...150 {
            _ = try await RepCounterBook.log(.pushUps, reps: 20, token: "\(n)", store: store, now: noon - n * 86_400, timeZone: berlin)
        }
        var board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        var row = try XCTUnwrap(board.rows.first)
        XCTAssertEqual(row.streak, 150); XCTAssertEqual(row.week, [20, 20, 20, 20, 20, 20, 0])
        _ = try await RepCounterBook.log(.pushUps, reps: 20, token: "today", store: store, now: noon, timeZone: berlin)
        board = await RepCounterBook.board(store, now: noon, timeZone: berlin)
        row = try XCTUnwrap(board.rows.first)
        XCTAssertEqual(row.streak, 151)
    }

    func testAMovementOfANewerVersionInFrontKeepsTheTargets() async throws {
        let store = try await WhoopStore.inMemory()
        let json = #"{"move":"burpees","amounts":{"burpees":7,"squats":25},"targets":{"burpees":50,"squats":100}}"#
        try await store.upsertRaceRecord(.repCounter, RaceRecord(id: RepCounterBook.settingsId, json: json, updatedAt: noon))
        try await RepCounterBook.change(move: .pushUps, amount: 15, store: store, now: noon)
        let kept = await RepCounterBook.settings(store)
        XCTAssertEqual(kept.targets, ["burpees": 50, "squats": 100])
        XCTAssertEqual(kept.amounts, ["burpees": 7, "squats": 25, "pushUps": 15])
    }

    func testTapsBecomeSetsOnlyInTheirWindow() async throws {
        let store = try await WhoopStore.inMemory()
        for (id, at) in [("a", 0), ("b", 86_400)] {
            _ = try await RepCounterBook.log(.pushUps, reps: 20, token: id, store: store, now: noon + at, timeZone: berlin)
        }
        let credits = await RepCounterBook.credits(store, from: noon + 3_600, to: noon + 2 * 86_400, timeZone: berlin)
        XCTAssertEqual(credits.map(\.ts), [noon + 86_400])
    }

    func testWarmupsAndOpenSetsAreNotRead() {
        var w = workout("noop:push-up", [10, 11, 12], at: noon, rir: 2)
        w.exercises[0].sets[0].phase = .warmup
        w.exercises[0].sets[1].isCompleted = false
        let sets = LoggedReps.flatten(native: [w], imported: [], exercises: [])
        XCTAssertEqual(sets.map(\.reps), [12]); XCTAssertEqual(sets.first?.left, 2)
    }

    func testALadderReadsTheLog() {
        let sets = LoggedReps.flatten(native: [workout("exdb:0688", [8, 8, 8], at: noon - 3 * 86_400), workout("exdb:0688", [9, 8, 8], at: noon)], imported: [], exercises: [])
        let all = SkillLadderBook.read(sets, timeZone: berlin)
        XCTAssertEqual(all.map(\.ladder), SkillLadder.allCases)
        XCTAssertEqual(all.first?.current, 1)
    }

    func testACallIsKeptAsMadeAndSettled() async throws {
        let store = try await WhoopStore.inMemory()
        let call = RecordCall(day: "2027-01-15", goal: .lift(exerciseId: "noop:barbell-bench-press", weightKg: 80, reps: 7), best: 6, bestDay: "2027-01-01",
                              chance: .good, why: [.recentSet, .rested], evidenceDay: "2027-01-10", madeAt: noon)
        try await RecordDayBook.keep(call, store: store, now: noon)
        var other = call
        other.best = 1
        try await RecordDayBook.keep(other, store: store, now: noon + 1)
        var kept = await RecordDayBook.calls(store)
        XCTAssertEqual(kept, [call], "never changed afterwards")
        kept = await RecordDayBook.settle(kept, store: store, today: "2027-01-16", timeZone: berlin, now: noon)
        XCTAssertNil(kept.first?.outcome, "a session may still arrive")
        try await store.completeNativeWorkout(workout("noop:barbell-bench-press", [7], at: noon, kg: 80))
        kept = await RecordDayBook.settle(kept, store: store, today: "2027-01-16", timeZone: berlin, now: noon)
        XCTAssertEqual(kept.first?.outcome, .reached); XCTAssertEqual(kept.first?.result, 7)
        let stored = await RecordDayBook.calls(store)
        XCTAssertEqual(stored, kept)
    }

    func testNotTodayTappedWhileTheDayIsSettledStays() async throws {
        let store = try await WhoopStore.inMemory()
        let call = RecordCall(day: "2027-01-15", goal: .run(meters: 5_000, under: 1_500), best: 1_507, bestDay: nil, chance: .even, why: [.recentRun], madeAt: noon)
        try await RecordDayBook.keep(call, store: store, now: noon)
        let read = await RecordDayBook.calls(store)
        // Tapped after the calls were read and before their outcome is written.
        try await RecordDayBook.decline(day: call.day, store: store, now: noon)
        let out = await RecordDayBook.settle(read, store: store, today: "2027-01-18", timeZone: berlin, now: noon)
        XCTAssertEqual(out.first?.outcome, .notTried); XCTAssertEqual(out.first?.declined, true)
        let stored = await RecordDayBook.calls(store)
        XCTAssertEqual(stored, out)
        // A call that is gone does not come back.
        try await store.deleteRaceRecords(.recordCall)
        _ = await RecordDayBook.settle(read, store: store, today: "2027-01-18", timeZone: berlin, now: noon)
        let gone = await RecordDayBook.calls(store)
        XCTAssertEqual(gone, [])
    }

    func testAnUntriedCallIsSettledQuietly() async throws {
        let store = try await WhoopStore.inMemory()
        let call = RecordCall(day: "2027-01-15", goal: .run(meters: 5_000, under: 1_500), best: 1_507, bestDay: nil, chance: .even, why: [.recentRun], madeAt: noon)
        try await RecordDayBook.keep(call, store: store, now: noon)
        let out = await RecordDayBook.settle([call], store: store, today: "2027-01-18", timeZone: berlin, now: noon)
        XCTAssertEqual(out.first?.outcome, .notTried)
        XCTAssertNil(RecordDayText.outcome(out[0], value: ""), "nothing is said about it")
    }

    func testTheWords() {
        XCTAssertEqual(RecordDayText.goal(.run(meters: 5_000, under: 1_500), distance: "5 km", weight: "").english, "5 km under 25:00")
        XCTAssertEqual(RecordDayText.goal(.lift(exerciseId: "x", weightKg: 80, reps: 7), distance: "", weight: "176 lb").english, "7 × 176 lb")
        for id in ["exdb:3211", "exdb:1759"] {
            for tag in ["en"] + ExerciseTitles.tableCodes {
                let name = SkillLadderText.step(id, english: id == "exdb:1759" ? "Single Leg Squat (Pistol) Male" : "Kneeling Push-Up (Male)", languageTag: tag)
                XCTAssertFalse(name.isEmpty); XCTAssertFalse(["Male", "男", "Männer", "hombre", "homme", "uomo", "homem", "муж", "mężczyzna"].contains { name.contains($0) }, "\(tag) \(name)")
            }
        }
        let all = RecordDay.Quiet.allCases.map { RecordDayText.quiet($0).id }
        XCTAssertEqual(Set(all).count, all.count)
    }
}
