import XCTest
import StrandAnalytics
import WhoopStore
@testable import StrandCore

/// Vitality reads how regular the sleep times are (`SleepTimingConsistency`), not how alike the nights are in length:
/// its hazard figures are stated on that scale (DX23876/noop_forge#140).
final class VitalityRegularityTests: XCTestCase {
    private let days = (1...7).map { String(format: "2026-06-%02d", $0) }

    private func week(sleepMin: (Int) -> Double = { _ in 450 }) -> [DailyMetric] {
        days.enumerated().map { i, day in
            DailyMetric(day: day, totalSleepMin: sleepMin(i), efficiency: nil, deepMin: nil, remMin: nil, lightMin: nil,
                        disturbances: nil, restingHr: 58, avgHrv: 40, recovery: nil, strain: nil, exerciseCount: nil)
        }
    }

    private func vitality(_ timing: [String: Double], sleepMin: (Int) -> Double = { _ in 450 }) -> Double? {
        DailyAnalysis.vitalityRows(last7: week(sleepMin: sleepMin), age: 40, satKey: "2026-06-06", timing: timing)
            .first { $0.key == "vitality" }?.value
    }

    private func all(_ v: Double) -> [String: Double] { Dictionary(uniqueKeysWithValues: days.map { ($0, v) }) }

    func testRegularTimesScoreAboveIrregularOnesAtTheSameLength() throws {
        let regular = try XCTUnwrap(vitality(all(90))), usual = try XCTUnwrap(vitality(all(70)))
        let irregular = try XCTUnwrap(vitality(all(40)))
        XCTAssertGreaterThan(regular, usual)
        XCTAssertGreaterThan(usual, irregular)
    }

    func testTheFactorIsTheWeeksMeanOnAScaleOfOne() {
        let timing = ["2026-06-03": 60.0, "2026-06-04": 70, "2026-06-05": 80, "2026-05-20": 0]
        XCTAssertEqual(DailyAnalysis.vitalityInputs(last7: week(), age: 40, timing: timing).sleepConsistency ?? 0, 0.7,
                       accuracy: 1e-9)
    }

    /// Two readings are too few, and the length of the nights does not stand in: it is another scale, and a week that
    /// switched between the two would move the figure without anything having changed.
    func testTooFewScoredNightsLeaveTheFactorOut() {
        let two = ["2026-06-06": 90.0, "2026-06-07": 90]
        XCTAssertNil(DailyAnalysis.vitalityInputs(last7: week(), age: 40, timing: two).sleepConsistency)
        XCTAssertEqual(vitality(two), vitality([:]))
    }

    func testEveryNightOfTheRangeIsScoredFromTheStore() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertDevice(id: "s-noop", mac: nil, name: "NOOP")
        let midnight = 1_780_272_000   // 2026-06-01 00:00 UTC
        _ = try await store.upsertSleepSessions((-5..<7).map { d in
            CachedSleepSession(startTs: midnight + d * 86_400, endTs: midnight + d * 86_400 + 8 * 3_600, efficiency: 0.9,
                               restingHr: 50, avgHrv: 60, stagesJSON: nil)
        }, deviceId: "s-noop")
        let timing = try await DailyAnalysis.sleepTimingScores(store: store, computedId: "s-noop", from: "2026-06-01",
                                                               to: "2026-06-07", tzOffset: 0)
        XCTAssertEqual(Set(timing.keys), Set(days))
        for v in timing.values { XCTAssertEqual(v, 100, accuracy: 0.001) }
    }
}
