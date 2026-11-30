import XCTest
@testable import StrandTraining

/// Strength and running in one week (Q73).
final class HybridWeekTests: XCTestCase {
    func testHeavyLegsTheDayBeforeTheLongRunConflictAndMoveAway() {
        let week: [HybridWeek.Planned] = [
            .init(weekday: .monday, item: .strength(legsHeavy: false, minutes: 45)),
            .init(weekday: .wednesday, item: .run(key: true, minutes: 40)),
            .init(weekday: .saturday, item: .strength(legsHeavy: true, minutes: 50)),
            .init(weekday: .sunday, item: .run(key: true, minutes: 90)),
        ]
        let c = HybridWeek.conflicts(week)
        XCTAssertEqual(c.count, 1)
        XCTAssertEqual(c.first?.strengthDay, .saturday)
        XCTAssertEqual(c.first?.runDay, .sunday)
        // Thursday: Wednesday's key run is past, Sunday is three days away.
        XCTAssertEqual(c.first?.moveTo, .thursday)
    }

    func testTheWeekWrapsFromSundayToMonday() {
        let week: [HybridWeek.Planned] = [
            .init(weekday: .sunday, item: .strength(legsHeavy: true, minutes: 50)),
            .init(weekday: .monday, item: .run(key: true, minutes: 40)),
        ]
        XCTAssertEqual(HybridWeek.conflicts(week).first?.runDay, .monday)
    }

    func testEasyRunsAndUpperBodyDaysNeverConflict() {
        let week: [HybridWeek.Planned] = [
            .init(weekday: .monday, item: .strength(legsHeavy: false, minutes: 45)),
            .init(weekday: .tuesday, item: .run(key: true, minutes: 40)),
            .init(weekday: .thursday, item: .strength(legsHeavy: true, minutes: 45)),
            .init(weekday: .friday, item: .run(key: false, minutes: 30)),
        ]
        XCTAssertTrue(HybridWeek.conflicts(week).isEmpty)
    }

    func testOneBudgetAndTheTaper() {
        let week: [HybridWeek.Planned] = [.init(weekday: .monday, item: .strength(legsHeavy: false, minutes: 60)),
                                          .init(weekday: .tuesday, item: .run(key: false, minutes: 40))]
        XCTAssertTrue(HybridWeek.fits(week, budgetMinutes: 100))
        XCTAssertFalse(HybridWeek.fits(week, budgetMinutes: 90))
        XCTAssertEqual(HybridWeek.taperedSets(10, weeksToRace: 1), 7)
        XCTAssertEqual(HybridWeek.taperedSets(10, weeksToRace: 0), 5)
        XCTAssertEqual(HybridWeek.taperedSets(10, weeksToRace: 5), 10)
        XCTAssertEqual(HybridWeek.taperedSets(10, weeksToRace: nil), 10)
    }
}
