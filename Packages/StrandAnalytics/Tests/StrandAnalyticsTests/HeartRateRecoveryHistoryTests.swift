import XCTest
@testable import StrandAnalytics

final class HeartRateRecoveryHistoryTests: XCTestCase {
    private func session(_ ts: Int, drop: Int?) -> HeartRateRecoveryHistory.Session {
        .init(startTs: ts, day: "2026-12-01", sport: "Running", endHR: 170, dropOneMinute: drop, dropTwoMinutes: nil)
    }

    func testDropsAreTheEndPulseMinusTheReadingsAfter() {
        let r = HeartRateRecovery.Result(endHR: 168, after1Minute: 140, after2Minutes: 120, after5Minutes: 100)
        let s = HeartRateRecoveryHistory.Session(startTs: 1, day: "2026-12-01", sport: "Running", result: r)
        XCTAssertEqual(s?.dropOneMinute, 28)
        XCTAssertEqual(s?.dropTwoMinutes, 48)
        XCTAssertNil(HeartRateRecoveryHistory.Session(startTs: 1, day: "d", sport: "s",
                                                      result: .init(endHR: 160, after1Minute: nil, after2Minutes: nil,
                                                                    after5Minutes: 90)))
    }

    func testRecentAndEarlierMediansRestOnTheirCounts() {
        // Newest ten drops are 30, the ten before 20; a session without a first-minute reading is skipped.
        let sessions = (0..<20).map { session(1000 - $0, drop: $0 < 10 ? 30 : 20) } + [session(2000, drop: nil)]
        let s = HeartRateRecoveryHistory.summarize(sessions)
        XCTAssertEqual(s.sessions.first?.startTs, 2000)
        XCTAssertEqual(s.recentDrop, 30); XCTAssertEqual(s.recentCount, 10)
        XCTAssertEqual(s.earlierDrop, 20); XCTAssertEqual(s.earlierCount, 10)
    }

    func testFewerThanThreeSessionsNameNoFigure() {
        let s = HeartRateRecoveryHistory.summarize([session(1, drop: 25), session(2, drop: 31)])
        XCTAssertNil(s.recentDrop)
        XCTAssertEqual(s.recentCount, 2)
        XCTAssertNil(s.earlierDrop)
        XCTAssertEqual(HeartRateRecoveryHistory.summarize([session(1, drop: 25), session(2, drop: 31), session(3, drop: 20),
                                                           session(4, drop: 40)]).recentDrop, 28)
    }
}
