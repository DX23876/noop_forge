import StrandAnalytics
import WhoopStore
import XCTest
@testable import StrandCore

final class LoadBookTests: XCTestCase {
    private func weeks(_ amounts: [Int], from: String = "2026-09-07", counts: [Bool]? = nil) -> [LoadBook.Week] {
        amounts.enumerated().map { i, amount in
            LoadBook.Week(start: WeeklyDigestEngine.addDays(from, 7 * i), amount: amount, counts: counts?[i] ?? true)
        }
    }

    func testTheFirstStepStartsFromWhatIsUsual() {
        let step = LoadBook.advanced(nil, lane: .cardio, weeks: weeks([40, 40, 40, 40]))
        XCTAssertEqual(step?.step.value, 70)
        XCTAssertEqual(LoadBook.advanced(nil, lane: .strength, weeks: weeks([0, 0]))?.step.value, 1)
        XCTAssertNil(LoadBook.advanced(nil, lane: .cardio, weeks: []), "no complete week, no step")
    }

    func testAWeekMovesTheStepOnceAndABreakLeavesItAlone() {
        let start = LoadBook.advanced(nil, lane: .cardio, weeks: weeks([40, 40, 40, 40]))
        let later = weeks([40, 40, 40, 40, 80, 75])
        let up = LoadBook.advanced(start, lane: .cardio, weeks: later)
        XCTAssertEqual(up?.step.value, 100, "two reached weeks")
        XCTAssertEqual(LoadBook.advanced(up, lane: .cardio, weeks: later), up, "the same weeks again change nothing")
        let ill = LoadBook.advanced(start, lane: .cardio, weeks: weeks([40, 40, 40, 40, 0, 0, 0], counts: [true, true, true, true, false, false, false]))
        XCTAssertEqual(ill?.step, start?.step)
    }

    func testAnswersAndTheSwitchAreKeptAndAnUnreadableFieldLosesNothingElse() async throws {
        let store = try await WhoopStore.inMemory()
        let empty = await LoadBook.read(store)
        XCTAssertEqual(empty, LoadBook())
        try await LoadBook.change(store, now: 1) { $0.answer(.wornOut, on: "2026-12-20"); $0.unrated = true }
        try await LoadBook.change(store, now: 2) { $0.answer(nil, on: "2026-12-28") }
        let book = await LoadBook.read(store)
        XCTAssertTrue(book.unrated)
        XCTAssertEqual(book.feeling(on: "2026-12-26"), .wornOut)
        XCTAssertNil(book.feeling(on: "2026-12-27"), "an answer speaks for a week")
        XCTAssertNotNil(book.answer(on: "2026-12-30"), "a skipped question is not asked again at once")
        XCTAssertNil(book.feeling(on: "2026-12-30"))
        let odd = try JSONDecoder().decode(LoadBook.self, from: Data(#"{"unrated":true,"cardio":"?","new":1}"#.utf8))
        XCTAssertTrue(odd.unrated)
    }
}
