import XCTest
import StrandCore
import WhoopStore

final class DayPlanTests: XCTestCase {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!
    // 2026-12-28 is a Monday (weekday 2).
    private func ts(_ day: String, _ hour: Int, _ minute: Int = 0) -> Int { WallClock.moment(day: day, minute: hour * 60 + minute, timeZone: berlin)! }

    func testOncePlansFallOnTheirDayAndASeriesOnItsWeekdays() {
        let once = DayPlanRow(id: "a", title: "Dentist", startDay: "2026-12-29", minute: 600, createdTs: 1)
        let series = DayPlanRow(id: "b", title: "Stretch", startDay: "2026-12-28", endDay: "2027-01-04", minute: 420, durationMin: 15, weekdays: [2, 4], createdTs: 2)
        let all = DayPlan.occurrences(from: "2026-12-27", to: "2027-01-12", plans: [once, series], ticks: [], timeZone: berlin)
        XCTAssertEqual(all.map(\.id), ["b|2026-12-28", "a|2026-12-29", "b|2026-12-30", "b|2027-01-04"])
        XCTAssertEqual(all.map(\.repeats), [true, false, true, true])
        XCTAssertEqual(all[1].at, ts("2026-12-29", 10))
    }

    func testTheTimeStaysOnTheClockWhereTheClockChanges() {
        // Berlin goes from +1 to +2 on 2027-03-28.
        let p = DayPlanRow(id: "a", title: "Walk", startDay: "2027-03-27", minute: 480, weekdays: Array(1...7), createdTs: 1)
        let all = DayPlan.occurrences(from: "2027-03-27", to: "2027-03-28", plans: [p], ticks: [], timeZone: berlin)
        XCTAssertEqual(all[1].at - all[0].at, 23 * 3_600)
    }

    func testReminders() {
        func at(_ id: String, _ day: String, _ hour: Int, before: Int?, done: Bool = false) -> DayPlan.Occurrence {
            DayPlan.occurrences(from: day, to: day, plans: [DayPlanRow(id: id, title: id, startDay: day, minute: hour * 60, remindBefore: before, createdTs: 1)],
                                ticks: done ? [DayPlanTick(planId: id, day: day, state: "done", ts: 1)] : [], timeZone: berlin)[0]
        }
        let day = "2026-12-29", now = ts(day, 12)
        let all = [at("late", day, 14, before: 0), at("soon", day, 13, before: 30), at("silent", day, 15, before: nil), at("done", day, 16, before: 0, done: true),
                   at("missed", day, 11, before: 0), at("old", day, 9, before: 0)]
        // One missed within the hour still comes, one from this morning does not.
        XCTAssertEqual(DayPlan.reminders(all, after: 0, now: now).map(\.planId), ["missed", "soon", "late"])
        // What was said already is not said again.
        XCTAssertEqual(DayPlan.reminders(all, after: now, now: now).map(\.planId), ["soon", "late"])
    }

    func testWhatCannotBeSaved() {
        func refusal(_ e: DayPlan.Entry) -> DayPlan.Refusal? { if case .failure(let r) = DayPlan.save(e, now: 1) { return r }; return nil }
        XCTAssertEqual(refusal(.init(title: "  ", day: "2026-12-29", minute: 600)), .titleMissing)
        XCTAssertEqual(refusal(.init(title: "a", day: "2026-12-29", minute: 1_440)), .time)
        XCTAssertEqual(refusal(.init(title: "a", day: "2026-12-29", minute: 1, durationMin: 0)), .time)
        XCTAssertEqual(refusal(.init(title: "a", day: "tomorrow", minute: 1)), .dates)
        XCTAssertEqual(refusal(.init(title: "a", day: "2026-12-29", minute: 1, weekdays: [1], endDay: "2026-12-28")), .dates)
        XCTAssertNil(refusal(.init(title: "a", day: "2026-12-29", minute: 1, endDay: "2026-12-28")), "a last day means nothing for a plan that comes once")
    }

    func testASeriesChangedFromADayOnKeepsItsPast() async throws {
        let store = try await WhoopStore.inMemory()
        let daily = Array(1...7)
        let first = try await DayPlan.save(.init(title: "Stretch", day: "2026-12-20", minute: 420, weekdays: daily), store: store, now: 1)
        for day in ["2026-12-21", "2026-12-29"] { try await DayPlan.setDone(true, planId: first.id, day: day, store: store, now: 2) }
        let new = try await DayPlan.save(.init(title: "Yoga", day: "2026-12-29", minute: 480, weekdays: daily), id: first.id, from: "2026-12-29", store: store, now: 3)
        XCTAssertNotEqual(new.id, first.id)
        let all = try await DayPlan.occurrences(from: "2026-12-21", to: "2026-12-30", store: store, timeZone: berlin)
        XCTAssertEqual(all.count, 10, "one a day, none twice")
        XCTAssertEqual(all.filter { $0.title == "Yoga" }.map(\.day), ["2026-12-29", "2026-12-30"])
        XCTAssertEqual(all.filter(\.done).map(\.day), ["2026-12-21", "2026-12-29"], "what was ticked off stays ticked off")
    }

    func testASeriesMovedToAnEarlierDayHasNoDayTwice() async throws {
        let store = try await WhoopStore.inMemory(), daily = Array(1...7)
        let first = try await DayPlan.save(.init(title: "Stretch", day: "2026-12-14", minute: 420, weekdays: daily), store: store, now: 1)
        _ = try await DayPlan.save(.init(title: "Yoga", day: "2026-12-21", minute: 480, weekdays: daily), id: first.id, from: "2026-12-24", store: store, now: 2)
        let all = try await DayPlan.occurrences(from: "2026-12-20", to: "2026-12-26", store: store, timeZone: berlin)
        XCTAssertEqual(all.map(\.day).count, Set(all.map(\.day)).count, "one a day")
        XCTAssertEqual(all.filter { $0.title == "Yoga" }.map(\.day), ["2026-12-24", "2026-12-25", "2026-12-26"])
    }

    func testAPlanWithoutASingleDayIsRefused() async throws {
        let store = try await WhoopStore.inMemory()
        // 2026-12-29 is a Tuesday; no Monday follows before the Friday.
        var refused = false
        do { _ = try await DayPlan.save(.init(title: "Run", day: "2026-12-29", minute: 420, weekdays: [monday], endDay: "2027-01-01"), store: store, now: 1) } catch { refused = true }
        XCTAssertTrue(refused)
    }
    private var monday: Int { WallClock.weekday("2026-12-28")! }

    func testRemoving() async throws {
        let store = try await WhoopStore.inMemory()
        let p = try await DayPlan.save(.init(title: "Stretch", day: "2026-12-20", minute: 420, weekdays: Array(1...7)), store: store, now: 1)
        try await DayPlan.setDone(true, planId: p.id, day: "2026-12-21", store: store, now: 2)
        try await DayPlan.remove(planId: p.id, day: "2026-12-22", onlyThisDay: true, store: store, now: 3)
        try await DayPlan.remove(planId: p.id, day: "2026-12-24", onlyThisDay: false, store: store, now: 4)
        let left = try await DayPlan.occurrences(from: "2026-12-20", to: "2026-12-31", store: store, timeZone: berlin)
        XCTAssertEqual(left.map(\.day), ["2026-12-20", "2026-12-21", "2026-12-23"])
        XCTAssertTrue(left[1].done)
        try await DayPlan.remove(planId: p.id, day: "2026-12-20", onlyThisDay: false, store: store, now: 5)
        let gone = try await store.dayPlan(id: p.id), ticks = try await store.dayPlanTicks(from: "2026-01-01", to: "2027-12-31")
        XCTAssertNil(gone)
        XCTAssertTrue(ticks.isEmpty)
        do {
            try await DayPlan.remove(planId: "x", day: "2026-12-20", onlyThisDay: false, store: store, now: 6)
            XCTFail("a plan that is gone cannot be removed")
        } catch { XCTAssertEqual(error as? DayPlan.Refusal, .notFound) }
    }

    func testASeriesStandsOnceInWhatComesNext() async throws {
        let store = try await WhoopStore.inMemory()
        try await DayPlan.save(.init(title: "Stretch", day: "2026-12-20", minute: 420, weekdays: Array(1...7)), store: store, now: 1)
        try await DayPlan.save(.init(title: "Dentist", day: "2027-01-05", minute: 600), store: store, now: 2)
        try await DayPlan.save(.init(title: "Far away", day: "2027-02-05", minute: 600), store: store, now: 3)
        let next = try await DayPlan.upcoming(after: "2026-12-29", store: store, timeZone: berlin)
        XCTAssertEqual(next.map { "\($0.title) \($0.day)" }, ["Stretch 2026-12-30", "Dentist 2027-01-05"])
    }
}
