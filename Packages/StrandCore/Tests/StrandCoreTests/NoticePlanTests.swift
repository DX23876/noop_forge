import XCTest
import StrandAnalytics
@testable import StrandCore

/// Who gets one of the phone's places for planned notifications, and when the app's own suggestions come.
final class NoticePlanTests: XCTestCase {
    /// 2026-12-30 12:00 UTC, a Wednesday.
    private let noon = 1_798_632_000

    private func calendar(_ zone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    private func at(_ id: String, _ hours: Int) -> NoticePlan.Wish {
        NoticePlan.Wish(id: id, when: .at(noon + hours * 3_600))
    }

    /// Everything switched on at once: the counts the schedulers can reach.
    private var everything: [NoticePlan.Wish] {
        var wishes: [NoticePlan.Wish] = (1...7).map {
            NoticePlan.Wish(id: "smart-alarm-wake-backup-d\($0)", when: .weekly(weekday: $0, hour: 6, minute: 30))
        }
        wishes += (0..<30).map { at("medication-\($0)", 8 * ($0 + 1)) }
        wishes += (0..<12).map { at("dayplan-\($0)", 6 * ($0 + 1)) }
        wishes += (0..<14).map { at("journal-daily-\($0)", 24 * $0 + 9) }
        wishes += (0..<14).map { at("body-weigh-in-daily-\($0)", 24 * $0 + 19) }
        wishes += (1...7).map {
            NoticePlan.Wish(id: "wind-down-nudge-wd\($0)", when: .weekly(weekday: $0, hour: 22, minute: 0))
        }
        wishes += [at("goals.notify.weekStart", 1), at("noop.syncReminder", 3), at("sleep-debt", 5)]
        return wishes
    }

    // MARK: Places

    func testBelowTheLimitEveryWishHasItsPlace() {
        let wishes = [at("journal-daily-0", 9), at("medication-0", 30), at("goals.notify.review", 1)]
        let outcome = NoticePlan.plan(wishes, now: noon, calendar: calendar())
        XCTAssertEqual(outcome.register, ["medication-0", "journal-daily-0", "goals.notify.review"])
        XCTAssertEqual(outcome.wait, [])
        XCTAssertEqual(outcome.gone, [])
    }

    func testOverTheLimitTheAlarmAndTheMedicinesKeepEveryPlace() {
        let wishes = everything
        XCTAssertGreaterThan(wishes.count, NoticePlan.systemLimit)
        let outcome = NoticePlan.plan(wishes, now: noon, calendar: calendar())
        XCTAssertEqual(outcome.register.count, NoticePlan.places)
        XCTAssertLessThan(NoticePlan.places, NoticePlan.systemLimit)
        XCTAssertEqual(outcome.register.count + outcome.wait.count, wishes.count)
        for wish in wishes where wish.kind == .alarm || wish.kind == .medication {
            XCTAssertTrue(outcome.register.contains(wish.id), wish.id)
        }
        // The app's own suggestions are the first to wait, though they would be the nearest.
        XCTAssertTrue(outcome.wait.contains("goals.notify.weekStart"))
        // Of what the wearer set, the near ones are in and the far ones wait.
        XCTAssertTrue(outcome.register.contains("dayplan-0"))
        XCTAssertTrue(outcome.register.contains("journal-daily-0"))
        XCTAssertTrue(outcome.wait.contains("journal-daily-13"))
    }

    func testAFarOneComesInOnceTheNearOnesHaveCome() {
        let wishes = (0..<5).map { at("journal-daily-\($0)", 24 * $0 + 1) }
        let first = NoticePlan.plan(wishes, now: noon, calendar: calendar(), places: 3)
        XCTAssertEqual(first.wait, ["journal-daily-3", "journal-daily-4"])
        // Two days on, two have come.
        let later = NoticePlan.plan(wishes, now: noon + 26 * 3_600, calendar: calendar(), places: 3)
        XCTAssertEqual(later.gone, ["journal-daily-0", "journal-daily-1"])
        XCTAssertEqual(later.register, ["journal-daily-2", "journal-daily-3", "journal-daily-4"])
    }

    func testAChangedWishTakesItsNewPlace() {
        var wishes = [at("dayplan-0", 2), at("dayplan-1", 4), at("dayplan-2", 6)]
        XCTAssertEqual(NoticePlan.plan(wishes, now: noon, calendar: calendar(), places: 2).wait, ["dayplan-2"])
        wishes[2] = at("dayplan-2", 1)
        let changed = NoticePlan.plan(wishes, now: noon, calendar: calendar(), places: 2)
        XCTAssertEqual(changed.register, ["dayplan-2", "dayplan-0"])
        XCTAssertEqual(changed.wait, ["dayplan-1"])
    }

    // MARK: Times

    func testATimeOnTheClockStaysThatTimeAfterAFlight() {
        let evening = NoticePlan.When.wall(year: 2_026, month: 12, day: 30, hour: 21, minute: 0)
        XCTAssertEqual(evening.next(after: noon, calendar: calendar()), noon + 9 * 3_600)
        // New York is five hours behind: nine in the evening comes five hours later.
        XCTAssertEqual(evening.next(after: noon, calendar: calendar("America/New_York")), noon + 14 * 3_600)
        XCTAssertEqual(NoticePlan.When.at(noon + 60).next(after: noon, calendar: calendar("America/New_York")), noon + 60)
    }

    func testAFlightChangesWhichOneIsNearer() {
        let wishes = [NoticePlan.Wish(id: "dayplan-0", when: .wall(year: 2_026, month: 12, day: 30, hour: 14, minute: 0)),
                      NoticePlan.Wish(id: "plan-reminder-a", when: .at(noon + 4 * 3_600))]
        XCTAssertEqual(NoticePlan.plan(wishes, now: noon, calendar: calendar(), places: 1).register, ["dayplan-0"])
        XCTAssertEqual(NoticePlan.plan(wishes, now: noon, calendar: calendar("America/New_York"), places: 1).register,
                       ["plan-reminder-a"])
    }

    func testARepeatingOneKeepsItsClockTimeOverTheClockChange() {
        // 2026-03-28 12:00 UTC, the day before the clocks go forward in Berlin.
        let before = 1_774_699_200
        let daily = NoticePlan.When.daily(hour: 8, minute: 0)
        let berlin = calendar("Europe/Berlin")
        // 08:00 on the 29th is 06:00 UTC in summer time.
        XCTAssertEqual(daily.next(after: before, calendar: berlin), before + 18 * 3_600)
        let thursday = NoticePlan.When.weekly(weekday: 5, hour: 12, minute: 0)
        XCTAssertEqual(thursday.next(after: noon, calendar: calendar()), noon + 24 * 3_600)
    }

    // MARK: What the wearer is told

    func testOnlyWhatTheWearerSetAndWhatComesWithinADayIsTold() {
        let waiting = [at("journal-daily-0", 23), at("dayplan-3", 25), at("goals.notify.review", 1)]
        XCTAssertEqual(NoticePlan.toTell(waiting: waiting, now: noon, calendar: calendar()), [.journal])
    }

    // MARK: Suggestions

    private func night(_ zone: String = "UTC") -> (Int) -> Int? {
        let settings = QuietHours.Settings(enabled: true, times: .custom, startMinute: 22 * 60, endMinute: 7 * 60)
        let clock = self.calendar(zone)
        return { QuietHours.alertQuietEnd(at: $0, settings: settings, sleep: .standard, calendar: clock) }
    }

    func testSuggestionsKeepTheirDistanceAndAskingAgainChangesNothing() {
        let first = NoticePlan.place("goals.notify.review", at: noon + 60, now: noon, placed: [:]) { _ in nil }
        XCTAssertEqual(first.at, noon + 60)
        let second = NoticePlan.place("sleep-debt", at: noon + 120, now: noon, placed: first.placed) { _ in nil }
        XCTAssertEqual(second.at, noon + 60 + NoticePlan.suggestionGap)
        let third = NoticePlan.place("week-recap", at: noon, now: noon, placed: second.placed) { _ in nil }
        XCTAssertEqual(third.at, noon + 60 + 2 * NoticePlan.suggestionGap)
        let again = NoticePlan.place("sleep-debt", at: noon + 120, now: noon, placed: third.placed) { _ in nil }
        XCTAssertEqual(again.at, second.at)
        XCTAssertEqual(again.placed, third.placed)
    }

    func testASuggestionWaitsForTheEndOfTheQuietHoursOverMidnight() {
        let evening = noon + 11 * 3_600, small = noon + 14 * 3_600, morning = noon + 19 * 3_600
        XCTAssertEqual(NoticePlan.place("sleep-debt", at: evening, now: noon, placed: [:], quietEnd: night()).at, morning)
        XCTAssertEqual(NoticePlan.place("sleep-debt", at: small, now: noon, placed: [:], quietEnd: night()).at, morning)
        // Two held by the same night come one after the other.
        let second = NoticePlan.place("week-recap", at: small, now: noon, placed: ["sleep-debt": morning], quietEnd: night())
        XCTAssertEqual(second.at, morning + NoticePlan.suggestionGap)
        // Moved by its distance into the night, it waits for the morning as well.
        let late = noon + 10 * 3_600 - 300
        XCTAssertEqual(NoticePlan.place("week-recap", at: late, now: noon, placed: ["sleep-debt": late], quietEnd: night()).at,
                       morning)
    }

    func testNothingTheWearerSetAndNothingUrgentIsMoved() {
        let evening = noon + 11 * 3_600
        for id in ["medication-0", "dayplan-1", "journal-daily-3", "wind-down-nudge", "coach-checkin", "food-evening",
                   "studio-remind:x", "training-rest-x", "smart-alarm-wake-backup", "battery-critical", "illness",
                   "goal-snoozed-1", "coach-checkin-snoozed", "cycle-fertile-eve"] {
            let placing = NoticePlan.place(id, at: evening, now: noon, placed: ["sleep-debt": evening], quietEnd: night())
            XCTAssertEqual(placing.at, evening, id)
            XCTAssertEqual(placing.placed, ["sleep-debt": evening], id)
        }
    }

    func testAMomentIsSaidAtOnceAndTheOthersStepAside() {
        let stress = NoticePlan.place("stress-check-in", at: noon, now: noon, placed: ["sleep-debt": noon - 60]) { _ in nil }
        XCTAssertEqual(stress.at, noon)
        let next = NoticePlan.place("strain-target", at: noon, now: noon, placed: stress.placed) { _ in nil }
        XCTAssertEqual(next.at, noon + NoticePlan.suggestionGap)
        // The week's plan keeps its time, also beside another; what comes after steps aside for it.
        let week = NoticePlan.place("goals.notify.review", at: noon + 600, now: noon, placed: ["sleep-debt": noon]) { _ in nil }
        XCTAssertEqual(week.at, noon + 600)
        let after = NoticePlan.place("strain-target", at: noon, now: noon, placed: ["goals.notify.review": noon + 600]) { _ in nil }
        XCTAssertEqual(after.at, noon + 600 + NoticePlan.suggestionGap)
    }

    func testTimesLongPastAreForgotten() {
        let placing = NoticePlan.place("sleep-debt", at: noon, now: noon, placed: ["week-recap": noon - 7_200]) { _ in nil }
        XCTAssertEqual(placing.placed, ["sleep-debt": noon])
    }
}
