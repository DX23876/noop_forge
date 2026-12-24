import XCTest
@testable import StrandCore

final class LumenTileFactsTests: XCTestCase {
    private func days(_ n: Int, ending last: Int = 20) -> [String] {
        (0..<n).map { String(format: "2026-12-%02d", last - n + 1 + $0) }
    }

    func testTheUsualIsTheUpperMedianOfTheDaysBeforeWithSteps() {
        let d = days(6)
        let s = LumenTileFacts.steps(days: d, values: [0, 4000, 8000, 6000, 2000, 5000], today: "2026-12-20")
        XCTAssertEqual(s.today, 5000)
        // 2000, 4000, 6000, 8000 → index 2.
        XCTAssertEqual(s.usual, 6000)
    }

    func testOnlyTheFourteenDaysBeforeCount() {
        let d = days(16)
        let values = [99_000.0, 99_000] + Array(repeating: 1000.0, count: 13) + [3000]
        XCTAssertEqual(LumenTileFacts.steps(days: d, values: values, today: "2026-12-20").usual, 1000)
    }

    func testFewerThanThreeDaysGiveNoUsual() {
        let s = LumenTileFacts.steps(days: days(3), values: [3000, 0, 4000], today: "2026-12-20")
        XCTAssertEqual(s.today, 4000)
        XCTAssertNil(s.usual)
    }

    func testAFinishedDayIsNotToday() {
        let s = LumenTileFacts.steps(days: days(5, ending: 19), values: [1, 2, 3, 4, 5], today: "2026-12-20")
        XCTAssertEqual(s, LumenTileFacts.Steps(today: nil, usual: nil))
    }

    func testWeightChangeAgainstTheLastWeighInThirtyToFortyFiveDaysAgo() {
        let change = LumenTileFacts.weightChange(days: ["2026-10-01", "2026-11-01", "2026-11-10", "2026-12-20"],
                                                 values: [90, 85, 84, 82.5], monthAgo: "2026-11-20", floor: "2026-11-05")
        XCTAssertEqual(change, -1.5)
    }

    func testNoWeighInInTheSpanGivesNoChange() {
        XCTAssertNil(LumenTileFacts.weightChange(days: ["2026-10-01", "2026-12-20"], values: [90, 82],
                                                 monthAgo: "2026-11-20", floor: "2026-11-05"))
        XCTAssertNil(LumenTileFacts.weightChange(days: ["2026-11-10"], values: [90],
                                                 monthAgo: "2026-11-20", floor: "2026-11-05"))
    }
}
