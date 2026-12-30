import Foundation
import XCTest
import StrandCore
import WhoopStore
import StrandTraining
@testable import NoopCore

/// The Android goal operations (parity plan 1.2): a goal added through the core is measured from the store by the
/// shared loader and engine, and the detail page's actions change it in the persisted image.
@MainActor
final class CoreGoalsTests: XCTestCase {
    private let settings = CoreGoals.Settings(profileSex: "male", lastSync: nil, agelessEnabled: false,
                                              dismissedWorkoutSpans: [])

    /// Every day of one fixed week, since a goal added late in the week has a smaller target: one workout then
    /// reaches it, and the answer carries a today line that it does not have earlier.
    func testAddedWeeklyGoalCountsTheStoredWorkoutsOfThisWeek() async throws {
        let calendar = Calendar.current
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12)))
        var answers: [CoreGoals.Output] = []
        for day in 0..<7 {
            answers.append(try await answerWithOneWorkout(now: XCTUnwrap(calendar.date(byAdding: .day, value: day, to: noon))))
        }

        // The answer Kotlin parses (`CoreGoalsTest`): the ids change per run, so the pin compares the shape, every key
        // at every level. It is one early day's answer with the today line of a later one, so the file names every key
        // of the week; NOOP_UPDATE_TRAINING_FIXTURES=1 rewrites it.
        var early = try XCTUnwrap(answers.first { $0.todayLine == nil })
        early.todayLine = try XCTUnwrap(answers.compactMap(\.todayLine).first)
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let file = root.appendingPathComponent("android/app/src/test/resources/goals/snapshot.json")
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if ProcessInfo.processInfo.environment["NOOP_UPDATE_TRAINING_FIXTURES"] == "1" {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(early).write(to: file)
        }
        // Every key an answer carries must be one the pinned file carries, at every level. What the day of the week
        // decides may be absent: an optional value left out, or a list that is empty that day (suggested days,
        // spotlight rows).
        func fits(_ value: Any, _ pinned: Any, _ path: String) -> [String] {
            if let object = value as? [String: Any] {
                guard let other = pinned as? [String: Any] else { return [path] }
                return object.flatMap { key, child in
                    other[key].map { fits(child, $0, path + "/" + key) } ?? [path + "/" + key]
                }
            }
            if let array = value as? [Any] {
                guard let other = pinned as? [Any] else { return [path] }
                guard let first = array.first, let pinnedFirst = other.first else { return [] }
                return fits(first, pinnedFirst, path + "[0]")
            }
            return []
        }
        let pinned = try JSONSerialization.jsonObject(with: Data(contentsOf: file))
        for (day, answer) in answers.enumerated() {
            XCTAssertEqual(fits(try JSONSerialization.jsonObject(with: encoder.encode(answer)), pinned, ""), [], "day \(day)")
        }
    }

    /// A weekly goal of three workouts added at `now`, with one workout just before it.
    private func answerWithOneWorkout(now: Date) async throws -> CoreGoals.Output {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let start = Int(now.timeIntervalSince1970) - 60
        _ = try await store.upsertWorkouts([WorkoutRow(startTs: start - 3_600, endTs: start, sport: "Running",
            source: "my-whoop", durationS: 3_600, energyKcal: nil, avgHr: 140, maxHr: 170, strain: 10,
            distanceM: 8_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")

        let added = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 3,
                                                  threshold: nil, now: now)
        XCTAssertTrue(added.ok)
        let duplicate = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 4,
                                                      threshold: nil, now: now)
        XCTAssertEqual(duplicate.error, "duplicate")

        let output = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        let goal = try XCTUnwrap(output.period.first)
        XCTAssertEqual(output.period.count, 1)
        XCTAssertEqual(goal.metric, "workouts")
        XCTAssertEqual(goal.contexts, ["training"])
        XCTAssertEqual(goal.periodTarget, 3, accuracy: 3)
        XCTAssertEqual(goal.current, 1)
        XCTAssertEqual(goal.counted.count, 1)
        // Today's goals card draws it from here on both phones: three pieces, one done, both ends named.
        XCTAssertEqual(goal.shape?.kind, .track)
        XCTAssertEqual(goal.shape?.start, "0")
        XCTAssertNotNil(goal.shape?.end)
        XCTAssertNotNil(goal.shape?.figure)
        // Motivation is on by default: the badge ladder with its words, and none earned from one run.
        let motivation = try XCTUnwrap(output.motivation)
        XCTAssertFalse(motivation.badges.isEmpty)
        XCTAssertTrue(motivation.badges.allSatisfy { !$0.title.isEmpty && !$0.familyTitle.isEmpty })
        XCTAssertTrue(output.motivationEnabled)
        let off = await CoreGoals.changeMotivation(store: store, seen: [], enabled: false)
        XCTAssertTrue(off.ok)
        let without = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        XCTAssertNil(without.motivation)
        XCTAssertFalse(without.motivationEnabled)
        return output
    }

    func testATypedTargetTakesCommaAndPointAndRefusesTheRest() {
        XCTAssertEqual(GoalFormat.typed("137", .trainingMinutes), 137)
        XCTAssertEqual(GoalFormat.typed("42,25", .distance), 42.3)
        XCTAssertEqual(GoalFormat.typed(" 7.5", .sleepAverage), 7.5)
        XCTAssertEqual(GoalFormat.typed("1,500", .trainingMinutes), 1_500)
        XCTAssertEqual(GoalFormat.typed("1.500", .trainingMinutes), 1_500)
        XCTAssertEqual(GoalFormat.typed("١٥٠", .trainingMinutes), 150)
        for text in ["", "0", "-3", "abc", "1.2.3"] { XCTAssertNil(GoalFormat.typed(text, .trainingMinutes), text) }
    }

    /// "How much?" shows the last finished weeks, three rising levels and the sports, and narrows all of it to the sport chosen.
    func testTheAmountPageReadsTheWeeksTheLevelsAndTheSports() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12)))
        let rows = (1...6).flatMap { week in
            [("Running", 0, 30.0 + Double(week) * 5), ("Cycling", 1, 60.0)].map { sport, day, minutes -> WorkoutRow in
                let start = Int(now.timeIntervalSince1970) - (week * 7 - day) * 86_400
                return WorkoutRow(startTs: start, endTs: start + Int(minutes) * 60, sport: sport, source: "manual", durationS: minutes * 60,
                                  energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
            }
        }
        try await store.upsertWorkouts(rows, deviceId: "my-whoop")
        func read(_ sports: [String]) async throws -> CoreGoals.Amount {
            let read = try await CoreGoals.amount(reader: reader, settings: CoreGoalEnergy.settings([:]), metric: "trainingMinutes", period: "week",
                                                  threshold: nil, sports: sports, now: now)
            return try XCTUnwrap(read)
        }
        let all = try await read([])
        XCTAssertEqual(all.sports.map(\.id), ["Cycling", "Running"])
        XCTAssertEqual(all.history.suffix(6).reduce(0, +), 6 * 60 + 285, accuracy: 0.01)
        let levels = try [XCTUnwrap(all.easy), XCTUnwrap(all.recommended), XCTUnwrap(all.ambitious)]
        XCTAssertEqual(levels, levels.sorted())
        let runs = try await read(["Running"])
        XCTAssertEqual(runs.history.suffix(6).reduce(0, +), 285, accuracy: 0.01)
        XCTAssertEqual(runs.sports.map(\.id), ["Cycling", "Running"], "the others stay there to choose")
        let unknown = try await CoreGoals.amount(reader: reader, settings: CoreGoalEnergy.settings([:]), metric: "x", period: "week", threshold: nil,
                                                 sports: [], now: now)
        XCTAssertNil(unknown)
    }

    /// The "New goal" page offers what the store can measure: one tap adds it, and it then stands at the end as a goal already set.
    func testSuggestionsAreOfferedOnceAndSinkWhenTheyAreGoals() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12)))
        let rows = (0..<12).map { index -> WorkoutRow in
            let start = Int(now.timeIntervalSince1970) - 86_400 * (index * 3 + 1)
            return WorkoutRow(startTs: start, endTs: start + 3_600, sport: "Running", source: "my-whoop", durationS: 3_600,
                              energyKcal: nil, avgHr: 140, maxHr: 170, strain: 10, distanceM: 8_000, zonesJSON: nil, notes: nil, steps: nil)
        }
        _ = try await store.upsertWorkouts(rows, deviceId: "my-whoop")

        let before = try await CoreGoals.setup(reader: reader, settings: settings, now: now)
        let week = before.suggestions.filter { $0.period == "week" }
        XCTAssertEqual(week.first?.metric, "workouts")
        XCTAssertEqual(Set(week.map(\.metric)).count, week.count)
        XCTAssertTrue(week.allSatisfy { !$0.exists && !$0.title.isEmpty && !$0.line.isEmpty })
        XCTAssertFalse(before.suggestions.filter { $0.period == "month" }.isEmpty)
        XCTAssertNil(before.limitLine)

        let first = try XCTUnwrap(week.first)
        let added = await CoreGoals.addPeriodGoal(store: store, metric: first.metric, period: "week", target: first.target,
                                                  threshold: first.threshold, now: now)
        XCTAssertTrue(added.ok)
        let after = try await CoreGoals.setup(reader: reader, settings: settings, now: now)
        let last = try XCTUnwrap(after.suggestions.filter { $0.period == "week" }.last)
        XCTAssertEqual(last.metric, "workouts")
        XCTAssertTrue(last.exists)
        XCTAssertTrue(after.suggestions.filter { $0.period == "month" && $0.metric == "workouts" }.allSatisfy { !$0.exists })
    }

    /// The order Today shows: one place up or down, and nothing past either end.
    func testAWeeklyGoalMovesOnePlaceAndStopsAtTheEnds() async throws {
        let store = try await WhoopStore.inMemory()
        for metric in ["workouts", "stepDays", "restDays"] {
            _ = await CoreGoals.addPeriodGoal(store: store, metric: metric, period: "week", target: 3, threshold: nil)
        }
        func order() async throws -> [String] {
            try await CoreGoalState.read(store: store) { $0.periods.goals.map(\.metric.rawValue) }
        }
        func move(_ metric: String, _ action: String) async throws {
            let id = try await CoreGoalState.read(store: store) { c in c.periods.goals.first { $0.metric.rawValue == metric }?.id.uuidString }
            let done = await CoreGoals.changePeriodGoal(store: store, id: try XCTUnwrap(id), action: action, target: nil, reason: nil)
            XCTAssertTrue(done.ok)
        }
        let start = try await order()
        try await move(start[2], "moveUp")
        let up = try await order()
        XCTAssertEqual(up, [start[0], start[2], start[1]])
        try await move(start[0], "moveUp")
        try await move(start[1], "moveDown")
        let ends = try await order()
        XCTAssertEqual(ends, up)
        try await move(start[2], "moveDown")
        let back = try await order()
        XCTAssertEqual(back, start)
    }

    /// A long-term weekly rate asks once for a weekly goal that steps up with it; ending it asks what becomes of that goal.
    func testALongTermRateOffersAWeeklyGoalAndItsEndAsksOnce() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12)))
        let parent = CoachGoal(kind: .consistency, title: "Four a week", baseline: 2, target: 4,
                               targetDate: now.addingTimeInterval(60 * 86_400), createdAt: now,
                               templateId: GoalTemplateID.trainingWeekly.rawValue)
        try await CoreGoalState.change(store: store) { $0.goals.goals.append(parent) }

        // The same weekly goal set by hand: a yes could add nothing, so nothing is asked.
        _ = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 3, threshold: nil, now: now)
        let own = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        XCTAssertEqual(own.offers.count, 0)
        _ = await CoreGoals.changePeriodGoal(store: store, id: try XCTUnwrap(own.period.first).id, action: "remove", target: nil, reason: nil)

        let asked = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        XCTAssertEqual(asked.offers.map(\.kind), ["link"])
        let yes = await CoreGoals.answerOffer(store: store, kind: "link", goalId: parent.id.uuidString, yes: true, now: now)
        XCTAssertTrue(yes.ok)
        let linked = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        XCTAssertEqual(linked.offers.count, 0)
        XCTAssertEqual(linked.period.map(\.metric), ["workouts"])

        let child = try XCTUnwrap(linked.period.first).id
        let childId = try XCTUnwrap(UUID(uuidString: child))
        try await CoreGoalState.change(store: store) { _ in PeriodGoalStore.pendingChainQuestions = [childId] }
        let chained = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        XCTAssertEqual(chained.offers.map(\.kind), ["chain"])
        let end = await CoreGoals.answerOffer(store: store, kind: "chain", goalId: child, yes: false, now: now)
        XCTAssertTrue(end.ok)
        let done = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        XCTAssertEqual(done.offers.count, 0)
        XCTAssertEqual(done.period.count, 0)
    }

    func testASavedWorkoutNamesTheGoalItCountedToward() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3_600)
        let start = Int(now.timeIntervalSince1970) - 60
        _ = try await store.upsertWorkouts([WorkoutRow(startTs: start - 3_600, endTs: start, sport: "Running",
            source: "my-whoop", durationS: 3_600, energyKcal: nil, avgHr: 140, maxHr: 170, strain: 10,
            distanceM: 8_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
        _ = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 3,
                                          threshold: nil, now: now)
        let fusion = await TrainingSessionResolver.read(reader: reader, from: start - 86_400, to: start + 86_400,
                                                        dismissedDetectedSpans: [])
        let id = try XCTUnwrap(fusion.sessions.first?.id)

        let lines = try await CoreGoals.lines(reader: reader, settings: settings, workoutId: id,
                                              day: StoreReader.localDayKey(now), now: now)
        XCTAssertEqual(lines.workout.count, 1)
        XCTAssertTrue(lines.workout[0].hasPrefix("Counts toward Workouts: 1/"), lines.workout[0])
        // No weekly sleep goal, so the night says nothing.
        XCTAssertEqual(lines.night, [])
        let none = try await CoreGoals.lines(reader: reader, settings: settings, workoutId: "missing", day: nil, now: now)
        XCTAssertEqual(none.workout, [])
    }

    /// In its first week a goal counts from the day it was made. A run from the day before said "Counts toward
    /// Workouts: 0/2" on its page and stood in the goal's list of counted workouts.
    func testAWorkoutFromBeforeTheGoalWasMadeDoesNotCountTowardIt() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        // A Thursday, so the day before is in the same week wherever the week starts.
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 29, hour: 12)))
        let start = Int(now.timeIntervalSince1970) - 86_400
        _ = try await store.upsertWorkouts([WorkoutRow(startTs: start, endTs: start + 3_600, sport: "Running",
            source: "my-whoop", durationS: 3_600, energyKcal: nil, avgHr: 140, maxHr: 170, strain: 10,
            distanceM: 8_000, zonesJSON: nil, notes: nil, steps: nil)], deviceId: "my-whoop")
        _ = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 3,
                                          threshold: nil, now: now)
        let fusion = await TrainingSessionResolver.read(reader: reader, from: start - 86_400, to: start + 86_400,
                                                        dismissedDetectedSpans: [])
        let id = try XCTUnwrap(fusion.sessions.first?.id)

        let lines = try await CoreGoals.lines(reader: reader, settings: settings, workoutId: id, day: nil, now: now)
        XCTAssertEqual(lines.workout, [])
        let output = try await CoreGoals.snapshot(reader: reader, settings: settings, now: now)
        let goal = try XCTUnwrap(output.period.first)
        XCTAssertEqual(goal.current, 0)
        XCTAssertEqual(goal.counted.count, 0)
        XCTAssertEqual(goal.notCounted.count, 0)
    }

    func testTheOpenSessionPreviewsWhatItAddsToTheWorkingSetGoal() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3_600)
        _ = await CoreGoals.addPeriodGoal(store: store, metric: "workingSets", period: "week", target: 40,
                                          threshold: nil, now: now)
        let sets = [NativeWorkoutSet(index: 0, phase: .warmup, weightKg: 40, reps: 10, isCompleted: true),
                    NativeWorkoutSet(index: 1, weightKg: 80, reps: 5, isCompleted: true),
                    NativeWorkoutSet(index: 2, weightKg: 80, reps: 5, isCompleted: true),
                    NativeWorkoutSet(index: 3, weightKg: 80, reps: 5)]
        try await store.saveWorkoutDraft(WorkoutDraft(title: "Push", startedAt: Int(now.timeIntervalSince1970) - 1_800,
            plannedDay: StoreReader.localDayKey(now), exercises: [NativeWorkoutExercise(exerciseId: "bench", sets: sets)]))

        let lines = try await CoreGoals.lines(reader: reader, settings: settings, workoutId: nil, day: nil,
                                              draft: true, now: now)
        // Two completed work sets count; the warm-up and the open set do not.
        let line = try XCTUnwrap(lines.preview.first)
        XCTAssertTrue(line.text.hasPrefix("With this session: "), line.text)
        XCTAssertTrue(line.text.contains(" 2/"), line.text)
        XCTAssertFalse(line.reaches)
    }

    /// The goal's page: a workout left out by hand, the long-term goal it serves and rest days of its own, each with its way back.
    func testTheGoalsPageCorrectsLinksAndSetsRestDays() async throws {
        let store = try await WhoopStore.inMemory()
        _ = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 3, threshold: nil)
        let parent = CoachGoal(kind: .consistency, title: "Four a week", baseline: 2, target: 4,
                               targetDate: Date().addingTimeInterval(60 * 86_400), createdAt: Date())
        try await CoreGoalState.change(store: store) { $0.goals.goals.append(parent) }
        let found = try await CoreGoalState.read(store: store) { $0.periods.goals.first?.id }
        let id = try XCTUnwrap(found)
        func change(_ action: String, _ value: String?) async -> Bool {
            await CoreGoals.changePeriodGoal(store: store, id: id.uuidString, action: action, target: nil, reason: value).ok
        }
        func counts() async throws -> Bool? { try await CoreGoalState.read(store: store) { $0.corrections.override(goalId: id, workoutKey: "w1") } }
        func goal() async throws -> PeriodGoal? { try await CoreGoalState.read(store: store) { $0.periods.goals.first } }

        let left = await change("dontCount", "w1"), out = try await counts()
        XCTAssertTrue(left); XCTAssertEqual(out, false)
        let back = await change("autoCount", "w1"), auto = try await counts()
        XCTAssertTrue(back); XCTAssertNil(auto)

        let linked = await change("link", parent.id.uuidString), serving = try await goal()
        XCTAssertTrue(linked); XCTAssertEqual(serving?.parentGoalId, parent.id)
        let unknown = await change("link", UUID().uuidString)
        XCTAssertFalse(unknown, "a goal that is not there cannot be served")
        let loose = await change("link", nil), none = try await goal()
        XCTAssertTrue(loose); XCTAssertNil(none?.parentGoalId)

        let own = await change("restDays", "7,1,9"), resting = try await goal()
        XCTAssertTrue(own); XCTAssertEqual(resting?.restWeekdaysOverride, [1, 7])
        let usual = await change("restDays", nil), plain = try await goal()
        XCTAssertTrue(usual); XCTAssertNil(plain?.restWeekdaysOverride)
    }

    func testDetailActionsChangeThePersistedGoal() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        _ = await CoreGoals.addPeriodGoal(store: store, metric: "trainingMinutes", period: "month", target: 600,
                                          threshold: nil)
        var output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        let id = try XCTUnwrap(output.period.first?.id)

        let retarget = await CoreGoals.changePeriodGoal(store: store, id: id, action: "setTarget", target: 720,
                                                        reason: nil)
        let pause = await CoreGoals.changePeriodGoal(store: store, id: id, action: "pause", target: nil,
                                                     reason: "travel")
        XCTAssertTrue(retarget.ok)
        XCTAssertTrue(pause.ok)
        output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        XCTAssertEqual(output.period.first?.target, 720)
        XCTAssertEqual(output.period.first?.status, "paused")

        let removal = await CoreGoals.changePeriodGoal(store: store, id: id, action: "remove", target: nil,
                                                       reason: nil)
        XCTAssertTrue(removal.ok)
        output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        XCTAssertTrue(output.period.isEmpty)
        let resumeRemoved = await CoreGoals.changePeriodGoal(store: store, id: id, action: "resume", target: nil,
                                                             reason: nil)
        XCTAssertFalse(resumeRemoved.ok)
    }

    /// The plan's next step: taking it sets the target, either answer needs the period it answers.
    func testTheRampAnswerSetsTheTargetOnlyWhenTaken() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        _ = await CoreGoals.addPeriodGoal(store: store, metric: "workouts", period: "week", target: 3, threshold: nil)
        var output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        let goal = try XCTUnwrap(output.period.first)

        let missing = await CoreGoals.changePeriodGoal(store: store, id: goal.id, action: "stayRamp", target: nil,
                                                       reason: nil)
        XCTAssertFalse(missing.ok, "an answer without its period is refused")
        let stay = await CoreGoals.changePeriodGoal(store: store, id: goal.id, action: "stayRamp", target: nil,
                                                    reason: nil, periodStart: goal.periodStart)
        XCTAssertTrue(stay.ok)
        output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        XCTAssertEqual(output.period.first?.target, 3)

        let take = await CoreGoals.changePeriodGoal(store: store, id: goal.id, action: "takeRamp", target: 4,
                                                    reason: nil, periodStart: goal.periodStart)
        XCTAssertTrue(take.ok)
        output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        XCTAssertEqual(output.period.first?.target, 4)
        XCTAssertNil(output.period.first?.rampSuggestion)
        XCTAssertNil(output.period.first?.weekLine, "a workouts goal has no threshold line")
    }

    func testSetupOffersEveryMetricWithItsRanges() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let setup = try await CoreGoals.setup(reader: reader, settings: settings)
        XCTAssertEqual(setup.metrics.count, PeriodMetric.allCases.count)
        let workouts = try XCTUnwrap(setup.metrics.first { $0.metric == "workouts" })
        XCTAssertLessThanOrEqual(workouts.weekLow, workouts.weekDefault)
        XCTAssertGreaterThanOrEqual(workouts.weekHigh, workouts.weekDefault)
        XCTAssertEqual(setup.openCount, 0)
    }

    func testDailyStepGoalIsSavedShownTodayAndTurnedOff() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let saved = await CoreGoals.saveDaily(store: store, slot: "steps", value: 9_120, runs: "ongoing",
                                              endsOn: nil, weekdays: Array(1...7), showsAsRing: true)
        XCTAssertTrue(saved.ok)
        var output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        let steps = try XCTUnwrap(output.daily.first { $0.slot == "steps" })
        XCTAssertEqual(steps.value, 9_000, "a value off the wheel snaps to the nearest offered one")
        XCTAssertEqual(steps.runs, "ongoing")
        let today = try XCTUnwrap(output.today.first { $0.kind == "steps" })
        XCTAssertEqual(today.measuredTarget, 9_000)
        XCTAssertEqual(output.spotlight.dailyTotal, output.today.count)

        let off = await CoreGoals.turnOffDaily(store: store, slot: "steps")
        XCTAssertTrue(off.ok)
        output = try await CoreGoals.snapshot(reader: reader, settings: settings)
        XCTAssertNil(output.daily.first { $0.slot == "steps" }?.value)
        XCTAssertTrue(output.today.isEmpty)
    }
}
