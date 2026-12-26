import XCTest
import StrandCore
import WhoopProtocol
import WhoopStore
@testable import NoopCore

/// The energy battery, the meal plan and the body age with sliders through the operations Android calls.
@MainActor
final class CoreEverydayTests: XCTestCase {
    private func object(_ out: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
    }

    func testTheEnergyBatteryUsesTheAppsStressAndIsQuick() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        let calendar = Calendar.current
        let wake = Int(calendar.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 8))!.timeIntervalSince1970)
        func read(_ now: Int) async throws -> [String: Any] {
            try object(await CoreEnergyBattery.read(["now": now, "timeZone": calendar.timeZone.identifier, "maxHR": 190, "sex": "female"], reader: reader))
        }
        let none = try await read(wake)
        XCTAssertEqual(none["missing"] as? String, "night")
        XCTAssertEqual(none["title"] as? String, "Not enough data yet")
        try await store.upsertSleepSessions((0..<5).map {
            CachedSleepSession(startTs: wake - $0 * 86_400 - 8 * 3_600, endTs: wake - $0 * 86_400, efficiency: 0.95, restingHr: nil, avgHrv: nil,
                               stagesJSON: #"{"awake":24,"light":256,"deep":100,"rem":100}"#)
        }, deviceId: "my-whoop-noop")
        try await store.upsertDailyMetrics([DailyMetric(day: "2026-06-17", totalSleepMin: 456, efficiency: 0.95, deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil,
                                                        restingHr: 55, avgHrv: 60, recovery: 70, strain: nil, exerciseCount: nil)], deviceId: "my-whoop-noop")
        // A second by second day until one in the night: calm at 65, two tense hours at 95 in the afternoon.
        let end = wake + 17 * 3_600
        try await store.insert(Streams(hr: (wake..<end).map { HRSample(ts: $0, bpm: (8 * 3_600..<10 * 3_600).contains($0 - wake) ? 95 : 65) }), deviceId: "my-whoop")
        let start = Date(), evening = try await read(wake + 14 * 3_600), first = Date().timeIntervalSince(start)
        let portions = try XCTUnwrap(evening["portions"] as? [[String: Any]])
        let stress = try XCTUnwrap(portions.first { $0["cause"] as? String == "stress" }?["points"] as? Double)
        XCTAssertLessThan(stress, -3)
        let reading = try XCTUnwrap(evening["reading"] as? [String: Any]), now = try XCTUnwrap(reading["now"] as? Double), morning = try XCTUnwrap(reading["start"] as? Double)
        XCTAssertEqual(portions.compactMap { $0["shown"] as? Int }.reduce(0, +), Int(now.rounded()) - Int(morning.rounded()))
        XCTAssertNotNil(evening["bedtimeText"])
        // After midnight the tense afternoon of the day before is still in it.
        let night = try await read(end)
        let kept = try XCTUnwrap((night["portions"] as? [[String: Any]])?.first { $0["cause"] as? String == "stress" }?["points"] as? Double)
        XCTAssertEqual(kept, stress, accuracy: 0.01)
        print("energy battery read: \(first) s")
        XCTAssertLessThan(first, 5)
    }
}
