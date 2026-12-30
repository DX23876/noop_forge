import Foundation
import XCTest
@testable import NoopCore
import StrandCore
import WhoopProtocol
import WhoopStore

final class CoreActivityTests: XCTestCase {
    func testSuggestionsUseCanonicalRestingHeartRateAfterRePairing() async throws {
        let store = try await WhoopStore.inMemory()
        let device = "whoop-repaired"
        let calendar = Calendar.current
        let midnight = Int(calendar.startOfDay(for: Date()).timeIntervalSince1970)
        let start = midnight + 12 * 3_600
        let end = start + 30 * 60
        let now = end + 20 * 60
        let day = ActivitySuggestions.dayKey(start, calendar)
        let daily = DailyMetric(day: day, totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil,
                                lightMin: nil, disturbances: nil, restingHr: 55, avgHrv: nil, recovery: nil,
                                strain: nil, exerciseCount: nil, spo2Pct: nil, skinTempDevC: nil,
                                respRateBpm: nil, steps: nil, activeKcalEst: nil)
        _ = try await store.upsertDailyMetrics([daily], deviceId: MetricResolver.whoopSource + "-noop")
        let samples = (start ..< now).map { HRSample(ts: $0, bpm: $0 < end ? 165 : 65) }
        try await store.insert(Streams(hr: samples), deviceId: device)
        let reader = StoreReader(store: store, activeDeviceId: device, registeredWhoopIds: [device])

        let result = await CoreActivity.list(reader: reader, args: ["maxHR": 185], now: now)

        XCTAssertEqual(result.toAsk.map(\.track), ["heartRate"])
        XCTAssertEqual(result.toAsk.first?.start, start)
        XCTAssertEqual(result.toAsk.first?.end, end)
    }

    /// The curve of the logging sheet with what stands out on its day; the workout being edited is not offered to itself.
    func testTheLoggingSheetGetsTheCurveAndWhatStandsOut() async throws {
        let store = try await WhoopStore.inMemory(), device = "whoop"
        let midnight = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970) - 86_400
        let start = midnight + 12 * 3_600, end = start + 30 * 60
        try await store.insert(Streams(hr: (start - 1_200 ..< end + 1_200).map { HRSample(ts: $0, bpm: $0 >= start && $0 < end ? 165 : 65) }),
                               deviceId: device)
        let daily = DailyMetric(day: ActivitySuggestions.dayKey(start, .current), totalSleepMin: nil, efficiency: nil, deepMin: nil, remMin: nil,
                                lightMin: nil, disturbances: nil, restingHr: 55, avgHrv: nil, recovery: nil, strain: nil, exerciseCount: nil,
                                spo2Pct: nil, skinTempDevC: nil, respRateBpm: nil, steps: nil, activeKcalEst: nil)
        _ = try await store.upsertDailyMetrics([daily], deviceId: MetricResolver.whoopSource + "-noop")
        let reader = StoreReader(store: store, activeDeviceId: device, registeredWhoopIds: [device])
        func read(_ editing: Range<Int>?) async -> CoreActivity.Span {
            await CoreActivity.span(reader: reader, from: start - 1_200, to: end + 1_200, day: start, hrMax: 185, editing: editing, now: end + 86_400)
        }
        let fresh = await read(nil)
        XCTAssertEqual(fresh.buckets.count, 70, "one point a minute")
        XCTAssertEqual(fresh.buckets.map(\.bpm).max(), 165)
        XCTAssertEqual(fresh.spotted.count, 1)
        let edited = await read(start..<end)
        XCTAssertTrue(edited.spotted.isEmpty)
    }
}
