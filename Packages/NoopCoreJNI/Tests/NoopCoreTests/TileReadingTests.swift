import XCTest
@testable import NoopCore

/// What a tile stands on: the figure, its day and the words when there is none.
final class TileReadingTests: XCTestCase {
    private let today = "2026-06-13"

    private func reading(_ key: String, _ days: [(String, Double)]) -> TileReading {
        .of(key: key, points: days.map { (day: $0.0, value: $0.1) }, todayKey: today)
    }

    func testTodaysValueNeedsNoWords() {
        let r = reading("spo2", [("2026-06-12", 96), (today, 94)])
        XCTAssertEqual([r.state == .today, r.value == 94, r.day == today], [true, true, true])
        XCTAssertNil(r.line(key: "spo2", todayKey: today))
    }

    /// The small hours: a row keyed after the logical day is as current as one of the day itself.
    func testARowOfTheNewDayIsToday() {
        XCTAssertEqual(reading("steps", [("2026-06-14", 12)]).state, .today)
    }

    func testANightOfThreeDaysAgoStandsWithItsDate() {
        let r = reading("hrv", [("2026-06-10", 55)])
        XCTAssertEqual(r.state, .earlier)
        XCTAssertEqual(r.value, 55)
        XCTAssertNotNil(r.line(key: "hrv", todayKey: today))
    }

    func testANightOfAMonthAgoIsOnlyItsDate() {
        let r = reading("hrv", [("2026-05-10", 55)])
        XCTAssertEqual(r.state, .stale)
        XCTAssertNil(r.value)
        XCTAssertEqual(r.lastValue, 55)
        XCTAssertNotNil(r.line(key: "hrv", todayKey: today))
    }

    /// Yesterday's steps are not today's.
    func testYesterdaysTotalIsNotShownAsTodays() {
        for key in ["steps", "active_kcal", "energy_kcal", "strain", "calories_in"] {
            let r = reading(key, [("2026-06-12", 7385)])
            XCTAssertEqual(r.state, .nothingToday, key)
            XCTAssertNil(r.value, key)
        }
    }

    func testAWeighInOfThreeMonthsAgoStillStands() {
        XCTAssertEqual(reading("weight", [("2026-03-10", 80)]).value, 80)
    }

    func testEveryEmptyTileSaysWhy() {
        for key in TileMeasures.keys + ["energy_kcal", "fitness_age"] {
            XCTAssertFalse(reading(key, []).line(key: key, todayKey: today)?.isEmpty ?? true, key)
        }
    }

    /// The Sleep page shows the night itself, so the tile's newest day does too.
    func testTheNewestNightTakesItsLengthFromTheNight() {
        let days = [(day: "2026-06-12", value: 400.0), (day: today, value: 455.0)]
        let series = TileHistory.withLatestNight(days, wakeDay: today, asleepMinutes: 421)
        XCTAssertEqual(series.map(\.day), ["2026-06-12", today])
        XCTAssertEqual(series.map(\.value), [400, 421])
    }
}
