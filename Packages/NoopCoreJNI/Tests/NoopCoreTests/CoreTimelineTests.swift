import Foundation
import StrandAnalytics
import StrandCore
import WhoopProtocol
import WhoopStore
import XCTest
@testable import NoopCore

/// Today's timeline, one rule for both phones: the lines `ForgeTimelineInput` words, what a tap on an entry stores, and
/// the list `coach.timeline` hands to Android.
final class CoreTimelineTests: CoachModelTestCase {
    /// Noon of a fixed day in the running time zone, clear of the 04:00 roll and of the evening.
    private var noon: Date { Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 12))! }

    override func invokeTest() {
        let defaults = UserDefaults.standard
        let keys = [ForgeTimelineChoices.hiddenKey, ForgeTimelineChoices.ratingsKey, ForgeNotices.lessOftenKey]
        let saved = keys.map { ($0, defaults.object(forKey: $0)) }
        for key in keys { defaults.removeObject(forKey: key) }
        defer { for (key, value) in saved { defaults.set(value, forKey: key) } }
        super.invokeTest()
    }

    // MARK: Lines

    func testOnlyWalksNobodyStartedShareAnEntry() {
        XCTAssertTrue(ForgeTimeline.bundlesAsWalk(sport: "Walking", source: "apple"))
        XCTAssertFalse(ForgeTimeline.bundlesAsWalk(sport: "Walking", source: "manual"))
        XCTAssertFalse(ForgeTimeline.bundlesAsWalk(sport: "Running", source: "apple"))
    }

    func testADaysDrinksFoodAndJournalStandInOneLineEach() {
        let last = noon.addingTimeInterval(-600)
        let logs = ForgeTimeline.dayLogs(days: ["2026-11-09", "2026-11-08"],
                                         drinks: ["2026-11-09": (1_200, last), "2026-11-08": (800, nil)],
                                         foodKcal: ["2026-11-09": 1_900, "2026-11-08": 2_100], mealDays: ["2026-11-09"],
                                         journal: ["2026-11-08": 3, "2026-11-01": 2])
        XCTAssertEqual(logs.map(\.kind), [.drink, .drink, .food, .journal])
        XCTAssertEqual(logs.map(\.timed), [true, false, false, false])
        XCTAssertEqual(logs.first?.date, last)
        XCTAssertEqual(logs.last?.value, 3)
        XCTAssertEqual(logs.last?.date, ForgeTimeline.untimedMoment(ofDay: "2026-11-08"))
    }

    func testTheDaysCloseWaitsForTheEveningAndNamesTheBedtimeOnlyWhileDebtGrows() {
        let evening = Calendar.current.date(bySettingHour: 20, minute: 30, second: 0, of: noon)!
        let bed = Calendar.current.date(bySettingHour: 22, minute: 30, second: 0, of: noon)!
        XCTAssertNil(ForgeTimeline.dayEnd(now: noon, bedtime: bed, sleepDebtGrows: true, sessions: 1, tomorrow: nil))
        let end = ForgeTimeline.dayEnd(now: evening, bedtime: bed, sleepDebtGrows: false, sessions: 1, tomorrow: ("Running", 40))
        XCTAssertEqual(end?.date, evening)
        XCTAssertNil(end?.bedtime)
        XCTAssertNotNil(end?.tomorrow)
        XCTAssertEqual(ForgeTimeline.dayEnd(now: evening, bedtime: bed, sleepDebtGrows: true, sessions: 0, tomorrow: nil)?.bedtime, bed)
    }

    func testASmallDifferenceToTheUsualEffortSaysSo() {
        XCTAssertEqual(ForgeTimeline.versusUsual(strain: 41, usual: 40, scale: .hundred), String(localized: "as usual"))
        XCTAssertTrue(ForgeTimeline.versusUsual(strain: 52, usual: 40, scale: .hundred).contains("12"))
        XCTAssertNotEqual(ForgeTimeline.versusUsual(strain: 52, usual: 40, scale: .hundred),
                          ForgeTimeline.versusUsual(strain: 28, usual: 40, scale: .hundred))
    }

    // MARK: Choices

    func testASecondThumbsDownForAKindAsksOnceAndTheSameTapTakesItBack() {
        var raw = ""
        var rated = ForgeTimelineChoices.rated("a", origin: .evening, -1, in: raw, lessOften: [])
        XCTAssertFalse(rated.asksLessOften)
        raw = rated.raw
        rated = ForgeTimelineChoices.rated("b", origin: .evening, -1, in: raw, lessOften: [])
        XCTAssertTrue(rated.asksLessOften)
        XCTAssertFalse(ForgeTimelineChoices.rated("b", origin: .evening, -1, in: raw,
                                                  lessOften: [ForgeCoachNotes.Kind.evening.rawValue]).asksLessOften)
        XCTAssertEqual(ForgeTimelineChoices.rating("a", in: rated.raw), -1)
        rated = ForgeTimelineChoices.rated("a", origin: .evening, -1, in: rated.raw, lessOften: [])
        XCTAssertEqual(ForgeTimelineChoices.rating("a", in: rated.raw), 0)
    }

    // MARK: The list

    @MainActor
    func testTheListHoldsWhatTheHostReadAndWhatTheCoreReadsItself() async throws {
        let (reader, coach) = try await makeCoreCoach()
        let now = noon
        func at(_ hours: Double) -> Double { now.addingTimeInterval(hours * 3600).timeIntervalSince1970 }
        try await reader.store.insert(Streams(hr: [HRSample(ts: Int(at(-1)), bpm: 60)]), deviceId: "models")
        let stored = try await reader.store.saveFoodLogEntries([
            FoodLogEntry(id: "oats", loggedAt: Int(at(-3)), day: LogicalDay.key(now), foodId: nil, name: "Oats", grams: nil, per100g: nil,
                         totals: ["energy_kcal": 420], origin: .quick, createdAt: Int(at(-3)), updatedAt: Int(at(-3)))])
        XCTAssertTrue(stored)
        let note = ChatMessage(role: .assistant, text: "Sleep first. Your night was short.", date: now.addingTimeInterval(-60), origin: .evening)
        coach.appendMessage(note)
        coach.appendMessage(ChatMessage(role: .user, text: "Why?", date: now.addingTimeInterval(-50)))
        coach.appendMessage(ChatMessage(role: .assistant, text: "Because. Of. Three things.", date: now.addingTimeInterval(-40)))

        let run = at(-2)
        func workout(_ start: Double, effort: Double) -> [String: Any] {
            ["start": start, "end": start + 1_800, "sport": "Running", "source": "manual", "effort": effort]
        }
        let earlier: [[String: Any]] = (1...3).map { workout(run - Double($0) * 10 * 86_400, effort: 40) }
        let workouts: [[String: Any]] = [workout(run, effort: 52)] + earlier
        let args: [String: Any] = [
            "workouts": workouts,
            "nights": [["start": at(-13), "end": at(-5), "asleep": 440.0]],
            "weights": [["day": LogicalDay.key(now), "kg": 80.5]],
            "coachOn": true, "ownCharge": 25.0, "charge": 25.0, "effortScale": "hundred",
        ]
        let out = await CoreTimeline.run(args, reader: reader, coach: coach, now: now)
        XCTAssertTrue(out.hasHeartRate)
        XCTAssertTrue(out.lowCharge)
        XCTAssertNotNil(out.morningLine)
        XCTAssertEqual(out.days.map(\.id), [out.today])
        let entries = out.days.flatMap { $0.blocks.flatMap(\.entries) }
        XCTAssertEqual(entries.map(\.kind), ["coach", "workout", "meal", "wake", "weight"])
        let coachEntry = try XCTUnwrap(entries.first)
        XCTAssertEqual(coachEntry.noteKind, "evening")
        XCTAssertEqual(coachEntry.followUps.map(\.answer), ["Because. Of."])
        let session = try XCTUnwrap(entries.first { $0.kind == "workout" }?.sourceId)
        XCTAssertEqual(session, "\(Int(run))|Running")
        XCTAssertTrue(out.usual[session]?.contains("12") ?? false, "\(out.usual)")
        XCTAssertFalse(try XCTUnwrap(entries.last).timed)

        // The day's water stands at the last single drink the host keeps; without one it has no time of its own.
        let day = LogicalDay.key(now)
        _ = try await reader.store.upsertMetricSeries([MetricPoint(day: day, key: "hydration", value: 1_200)], deviceId: "hydration")
        var watered = args
        let cases: [(times: [String: Double], timed: Bool)] = [([day: at(-0.5)], true), ([:], false)]
        for (drinkTimes, timed) in cases {
            watered["drinkTimes"] = drinkTimes
            let drink = await CoreTimeline.run(watered, reader: reader, coach: coach, now: now).days
                .flatMap { $0.blocks.flatMap(\.entries) }.first { $0.kind == "drink" }
            XCTAssertEqual(drink?.timed, timed)
            if timed { XCTAssertEqual(drink?.date, at(-0.5)) }
        }
        _ = try await reader.store.upsertMetricSeries([MetricPoint(day: day, key: "hydration", value: 0)], deviceId: "hydration")

        // The note the page speaks elsewhere and the entry the wearer hid stay away; without the coach no note stands here.
        var other = args
        other["adviceId"] = note.id.uuidString
        _ = await CoreTimeline.act("coach.timeline.hide", args: ["id": try XCTUnwrap(entries.last).id], coach: coach, now: now)
        var kinds = await CoreTimeline.run(other, reader: reader, coach: coach, now: now).days.flatMap { $0.blocks.flatMap(\.entries) }.map(\.kind)
        XCTAssertEqual(kinds, ["workout", "meal", "wake"])
        other = args
        other["coachOn"] = false
        kinds = await CoreTimeline.run(other, reader: reader, coach: coach, now: now).days.flatMap { $0.blocks.flatMap(\.entries) }.map(\.kind)
        XCTAssertFalse(kinds.contains("coach"))
    }

    @MainActor
    func testNoNoteIsWrittenWithoutACoachThatMayAnswer() async throws {
        let (_, coach) = try await makeCoreCoach()
        let run = await CoreTimeline.act("coach.notes.run", args: ["bedtime": noon.timeIntervalSince1970], coach: coach, now: noon)
        XCTAssertEqual(run, #"{"wrote":false}"#)
        let speaks = await CoreTimeline.act("coach.notes.speaks", args: ["start": 1, "mayNotify": true], coach: coach, now: noon)
        XCTAssertEqual(speaks, #"{"speaks":false}"#)
        let answer = await CoreTimeline.act("coach.note.answer", args: ["id": UUID().uuidString, "question": "Why?"], coach: coach, now: noon)
        XCTAssertEqual(answer, #"{"able":false}"#)
    }
}
