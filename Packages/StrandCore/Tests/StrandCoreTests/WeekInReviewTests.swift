import XCTest
import StrandAnalytics
import WhoopStore
@testable import StrandCore

final class WeekInReviewTests: XCTestCase {
    private func night(_ day: String) -> DailyMetric {
        DailyMetric(day: day, totalSleepMin: 400, efficiency: 0.88, deepMin: 70, remMin: 90, lightMin: 240, disturbances: 4,
                    restingHr: 55, avgHrv: 70, recovery: 60, strain: 40, exerciseCount: 1)
    }

    /// The photo round of 2026-12-27: the weekly report said Sleep 93 and down, Trends 87 and up, because Trends left the
    /// imported figure of a night out.
    func testTheWeeksRestIsTheOneTheOtherPagesShow() throws {
        let days = (14...27).map { night("2026-12-\($0)") }
        let imported = Dictionary(uniqueKeysWithValues: days.enumerated().map { ($1.day, $0 < 7 ? 95.0 : 93.0) })
        let digest = WeekInReview.digest(days: days, importedRest: imported, restTraits: .empty, anchorDay: "2026-12-27")
        let rest = try XCTUnwrap(digest.summary(.rest))
        XCTAssertEqual(rest.thisWeek.mean, 93, accuracy: 0.001)
        XCTAssertEqual(rest.wowDelta, -2, accuracy: 0.001)
    }

    func testANightWithoutAnImportKeepsItsOwnScore() throws {
        let day = night("2026-12-27")
        let digest = WeekInReview.digest(days: [day], importedRest: [:], restTraits: .empty, anchorDay: day.day)
        let own = try XCTUnwrap(TodaySnapshot.restValue(day: day.day, days: [day], importedPct: nil, restTraits: .empty))
        XCTAssertEqual(try XCTUnwrap(digest.summary(.rest)).thisWeek.mean, own, accuracy: 0.001)
    }

    func testAnArrowComesFromTheAmountBesideIt() {
        XCTAssertEqual(WeekInReview.change(93.2, from: 92.9), .init(amount: 0, direction: 0))
        XCTAssertEqual(WeekInReview.change(41.6, from: 42.4), .init(amount: 1, direction: -1))
        XCTAssertEqual(WeekInReview.change(13.36, from: 13.24, decimals: 1), .init(amount: 0.1, direction: 1))
    }
}
