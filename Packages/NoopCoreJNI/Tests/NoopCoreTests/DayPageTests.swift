import XCTest
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore
@testable import NoopCore

final class DayPageTests: XCTestCase {
    private let base = 1_800_000_000
    private func at(_ minutes: Int) -> Int { base + minutes * 60 }
    private let units = WaterUnits(stored: "metric")

    private func entries(_ input: DayPage.Input, now: Int = 600) -> [DayPage.Entry] {
        DayPage.entries(input, from: at(0), to: at(1_440), now: at(now), units: units)
    }

    func testDrinksCloseTogetherAreOneRowAndLaterOnesTheirOwn() {
        var input = DayPage.Input()
        input.drinks = [.init(id: "c", at: at(200), ml: 300), .init(id: "a", at: at(60), ml: 250), .init(id: "b", at: at(80), ml: 250)]
        let out = entries(input)
        XCTAssertEqual(out.map(\.refs), [["a", "b"], ["c"]])
        XCTAssertEqual(out.map(\.start), [at(60), at(200)])
    }

    func testPlannedThingsStandOnlyWhileTheyAreAhead() {
        var input = DayPage.Input()
        input.planned = [.init(id: "gone", at: at(500), sport: "Running", minutes: 40), .init(id: "next", at: at(700), sport: "Running", minutes: 40)]
        input.bedtime = at(1_300)
        let out = entries(input)
        XCTAssertEqual(out.map(\.id), ["planned-next", "bedtime"])
        XCTAssertTrue(out.allSatisfy(\.ahead))
        XCTAssertEqual(out[0].end, at(740))
    }

    func testEntriesAreInOrderAndThoseOfOtherDaysStayOut() {
        var input = DayPage.Input()
        input.nights = [.init(start: at(0), end: at(420), minutes: 400)]
        input.workouts = [.init(id: "w", start: at(480), end: at(520), sport: "Running", name: "Run", detail: nil, effort: "40"),
                          .init(id: "old", start: at(-300), end: at(-240), sport: "Running", name: "Run", detail: nil, effort: nil)]
        input.weights = [.init(id: "k", at: at(430), text: "80 kg")]
        input.caffeine = [.init(id: "x", at: at(440), mg: 80, imported: true)]
        input.moments = [.init(ts: at(1_500), note: nil, pulse: nil)]
        let out = entries(input)
        XCTAssertEqual(out.map(\.kind), [.night, .weight, .caffeine, .workout])
        XCTAssertEqual(out[2].refs, [], "an imported coffee cannot be changed here")
    }

    func testOwnPlansStayOnTheLineWhenTheirTimeHasPassedAndSayWhetherTheyAreDone() {
        func plan(_ id: String, _ minutes: Int, done: Bool, repeats: Bool = false) -> DayPlan.Occurrence {
            DayPlan.Occurrence(planId: id, title: id, day: "2026-12-29", minute: 0, at: at(minutes), durationMin: 30, done: done, repeats: repeats, remindAt: nil)
        }
        var input = DayPage.Input()
        input.plans = [plan("missed", 300, done: false), plan("done", 400, done: true), plan("next", 900, done: false, repeats: true)]
        let today = entries(input)
        XCTAssertEqual(today.map(\.id), ["plan-missed|2026-12-29", "plan-done|2026-12-29", "plan-next|2026-12-29"])
        XCTAssertEqual(today.map(\.done), [false, true, false])
        XCTAssertEqual(today.map(\.refs), [["missed", "2026-12-29"], ["done", "2026-12-29"], ["next", "2026-12-29"]])
        XCTAssertEqual(today.map { $0.detail != nil }, [false, false, true], "Android reads from it whether the plan repeats")
        // Once the day is over only what was done is part of it.
        XCTAssertEqual(entries(input, now: 1_500).map(\.id), ["plan-done|2026-12-29"])
    }
}
