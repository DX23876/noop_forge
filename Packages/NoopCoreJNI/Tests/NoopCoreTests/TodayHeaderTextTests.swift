import StrandAnalytics
import StrandCore
import WhoopStore
import XCTest
@testable import NoopCore

/// The sentence and the usual ranges of Today's header: every case is a whole sentence, a missing value is never claimed.
final class TodayHeaderTextTests: XCTestCase {
    private let today = "2026-12-27"

    private func days(_ count: Int, asleep: Double? = 440, charge: (Int) -> Double? = { 55 + Double($0 % 7) },
                      effort: Double? = 40) -> [DailyMetric] {
        // Oldest first, as the store hands them over.
        (0..<count).reversed().map { i in
            let day = JournalDayProgress.shift(today, by: -1 - i)!
            return DailyMetric(day: day, totalSleepMin: asleep, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                               disturbances: nil, restingHr: nil, avgHrv: nil, recovery: charge(i),
                               strain: effort.map { $0 + Double(i % 5) }, exerciseCount: nil)
        }
    }

    private func read(_ asleep: Int?, _ wake: String?, charge: Double? = nil, days: [DailyMetric]) -> TodayHeaderText.Reading {
        TodayHeaderText.read(asleepMinutes: asleep, wakeDay: wake, charge: charge, days: days, rest: [], today: today)
    }

    func testTheNightAgainstTheUsualOne() {
        let past = days(14)
        XCTAssertEqual(read(449, today, days: past).sentences, ["You slept 7 h 29 min, 9 min longer than usual."])
        XCTAssertEqual(read(400, today, days: past).sentences, ["You slept 6 h 40 min, 40 min less than usual."])
        XCTAssertEqual(read(440, today, days: past).sentences, ["You slept 7 h 20 min, as long as usual."])
    }

    func testWhatIsMissingIsNotClaimed() {
        XCTAssertEqual(read(nil, nil, days: days(14)).sentences, ["No night yet."])
        XCTAssertEqual(read(0, today, days: []).sentences, ["No night yet."])
        // Too few nights for a usual one of one's own.
        XCTAssertEqual(read(440, today, days: []).sentences, ["You slept 7 h 20 min last night."])
        // An older night is not last night.
        XCTAssertEqual(read(440, "2026-12-25", days: days(14)).sentences, ["You slept 7 h 20 min on your last measured night."])
        let empty = read(nil, nil, days: [])
        XCTAssertNil(empty.charge); XCTAssertNil(empty.effort); XCTAssertNil(empty.rest)
    }

    func testTodaysOwnChargeAgainstTheUsualRange() {
        let past = days(20)
        XCTAssertEqual(read(440, today, charge: 95, days: past).sentences.last, "Your Charge is higher than usual.")
        XCTAssertEqual(read(440, today, charge: 12, days: past).sentences.last, "Your Charge is lower than usual.")
        XCTAssertEqual(read(440, today, charge: 58, days: past).sentences.last, "Your Charge is as usual.")
        // A carried Charge comes in as nil, and with too few days there is no range to judge against.
        XCTAssertEqual(read(440, today, days: past).sentences.count, 1)
        XCTAssertEqual(read(440, today, charge: 95, days: days(3)).sentences.count, 1)
    }

    func testTheRangesStayOnTheScale() throws {
        let r = read(440, today, days: days(20, charge: { $0.isMultiple(of: 2) ? 2 : 99 }))
        let charge = try XCTUnwrap(r.charge)
        XCTAssertGreaterThanOrEqual(charge.low, 0)
        XCTAssertLessThanOrEqual(charge.high, 100)
        // Effort still grows today; its range is that of whole days and is there all the same.
        XCTAssertNotNil(r.effort)
        XCTAssertNil(r.rest)
    }

    func testTheOpAnswersWithoutAStore() throws {
        let json = try JSONEncoder().encode(read(449, today, charge: 95, days: days(14)))
        let back = try JSONDecoder().decode(TodayHeaderText.Reading.self, from: json)
        XCTAssertEqual(back.sentences.count, 2)
    }
}
