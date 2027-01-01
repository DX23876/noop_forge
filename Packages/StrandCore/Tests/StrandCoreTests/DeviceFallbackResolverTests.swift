import XCTest
import WhoopStore
@testable import StrandCore

/// After a device change the charts carry on: a day the strap holds nothing for shows the earlier
/// device's own score, labelled by its source; a strap day is never filled from another device.
final class DeviceFallbackResolverTests: XCTestCase {
    private func row(_ day: String, recovery: Double?) -> DailyMetric {
        DailyMetric(day: day, totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                    disturbances: nil, restingHr: 55, avgHrv: nil, recovery: recovery, strain: nil,
                    exerciseCount: nil)
    }

    func testWatchFillsOnlyDaysWithoutAnyStrapRow() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertDailyMetrics([row("2026-12-01", recovery: 70), row("2026-12-03", recovery: nil)],
                                           deviceId: "my-whoop-noop")
        try await store.upsertDailyMetrics([row("2026-12-01", recovery: 50), row("2026-12-02", recovery: 60),
                                            row("2026-12-03", recovery: 55)],
                                           deviceId: WatchParallelScoring.computedId)
        let res = await MetricResolver.resolve(store: store, key: "recovery", preferredSource: "my-whoop",
                                               actualWhoopSource: "my-whoop", from: "2026-12-01", to: "2026-12-03",
                                               suppressedSleepWakeDays: [])
        let byDay = Dictionary(uniqueKeysWithValues: res.points.map { ($0.day, $0) })
        XCTAssertEqual(byDay["2026-12-01"]?.value, 70)
        XCTAssertEqual(byDay["2026-12-01"]?.source, "my-whoop-noop")
        XCTAssertEqual(byDay["2026-12-02"]?.value, 60)
        XCTAssertEqual(byDay["2026-12-02"]?.source, WatchParallelScoring.computedId)
        XCTAssertNil(byDay["2026-12-03"], "a strap day without a Charge stays empty, never the watch's")
        if case .name(let label) = ScoreProvenance.label(sourceId: WatchParallelScoring.computedId, brand: nil) {
            XCTAssertEqual(label, "Apple Watch")
        } else { XCTFail("the watch's rows are labelled Apple Watch") }
    }

    /// A strap that counts steps itself keeps them in the daily rows only. The Steps page asks for the whole history and
    /// found none of them, since the day after the last possible day sorts before every real one (#213).
    func testTheWholeHistoryHoldsTheStrapsOwnSteps() async throws {
        XCTAssertEqual(MetricResolver.dayAfter("2026-12-31"), "2027-01-01")
        XCTAssertEqual(MetricResolver.dayAfter("9999-12-31"), "9999-12-31")
        let store = try await WhoopStore.inMemory()
        try await store.upsertDailyMetrics(["2026-12-31": 3_235, "2027-01-01": 379].map { day, steps in
            DailyMetric(day: day, totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                        disturbances: nil, restingHr: nil, avgHrv: nil, recovery: nil, strain: nil,
                        exerciseCount: nil, steps: steps)
        }, deviceId: "my-whoop-noop")
        for (from, to) in [("2026-12-31", "2027-01-01"), ("0000-01-01", "9999-12-31")] {
            let steps = await MetricResolver.resolvedSteps(store: store, actualWhoopSource: "my-whoop", from: from, to: to,
                                                           source: .automatic)
            XCTAssertEqual(steps.points.map(\.value), [3_235, 379], "\(from) to \(to)")
        }
    }

    func testNoWatchRowsLeavesTheResolutionAsBefore() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertDailyMetrics([row("2026-12-01", recovery: 70)], deviceId: "my-whoop-noop")
        let res = await MetricResolver.resolve(store: store, key: "recovery", preferredSource: "my-whoop",
                                               actualWhoopSource: "my-whoop", from: "2026-12-01", to: "2026-12-02",
                                               suppressedSleepWakeDays: [])
        XCTAssertEqual(res.points.map(\.value), [70])
        XCTAssertFalse(res.candidates.contains { $0.source == WatchParallelScoring.computedId })
    }
}
