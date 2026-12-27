import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// Someone types a weigh-in now and then and steps on a scale whose app writes to the phone's health store. The Health tab
/// read the typed ones alone and showed an older weight than Today and the Weight page (2026-12-27); all three read this.
final class WeightReadingTests: XCTestCase {
    func testTheTilesNewestWeighInIsTheWeightPagesWhicheverSourceHoldsIt() async throws {
        let store = try await WhoopStore.inMemory()
        func weigh(_ day: String, _ kg: Double, _ source: String) async throws {
            _ = try await store.upsertMetricSeries([MetricPoint(day: day, key: WhoopStore.bodyWeightMetricKey, value: kg)], deviceId: source)
        }
        try await weigh("2026-12-23", 82.4, WhoopStore.noopWeightSourceId)
        try await weigh("2026-12-23", 82.9, MetricResolver.appleHealthSource)
        try await weigh("2026-12-25", 82.0, MetricResolver.appleHealthSource)
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let tile = await reader.tileHistory(key: "weight", from: "2025-12-26", to: "2026-12-26", dailyRows: [],
                                            suppressedSleepWakeDays: [])
        let page = await WeightSeries.series(reader: reader, from: "2025-12-26", to: "2026-12-26")
        XCTAssertEqual(tile.days, ["2026-12-23", "2026-12-25"])
        XCTAssertEqual(tile.values, [82.4, 82.0], "the typed weigh-in wins its day, the scale's newer one stands last")
        XCTAssertEqual(tile.values, page.map(\.value))
    }
}
