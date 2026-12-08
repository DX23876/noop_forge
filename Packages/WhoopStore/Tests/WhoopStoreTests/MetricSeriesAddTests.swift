import XCTest
import GRDB
@testable import WhoopStore

/// `addToMetricSeries`: an additive cell (the day's hand-logged water) grows in ONE statement, so writers
/// that arrive together cannot read the same old total and each write it back plus their own amount.
final class MetricSeriesAddTests: XCTestCase {
    private let day = "2026-12-06"

    private func value(_ store: WhoopStore, key: String = "hydration", deviceId: String = "hydration") async throws -> Double? {
        try await store.metricSeries(deviceId: deviceId, key: key, from: day, to: day).first?.value
    }

    func testAddCreatesTheCellThenAccumulates() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.addToMetricSeries(250, day: day, key: "hydration", deviceId: "hydration")
        let first = try await value(store)
        XCTAssertEqual(first, 250)
        try await store.addToMetricSeries(500, day: day, key: "hydration", deviceId: "hydration")
        let second = try await value(store)
        XCTAssertEqual(second, 750)
    }

    func testAddLeavesOtherCellsAlone() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertMetricSeries([MetricPoint(day: day, key: "hydrationImported", value: 900)],
                                           deviceId: "hydration")
        try await store.addToMetricSeries(250, day: day, key: "hydration", deviceId: "hydration")
        let imported = try await value(store, key: "hydrationImported")
        let otherDevice = try await value(store, deviceId: "devA")
        XCTAssertEqual(imported, 900, "the imported row is replaced by syncs, never added to")
        XCTAssertNil(otherDevice)
    }

    /// The lost drink: two watch entries arriving together both read 1000 and both wrote 1250. Every add
    /// must survive however the writers interleave.
    func testConcurrentAddsAllCount() async throws {
        let store = try await WhoopStore.inMemory()
        try await store.upsertMetricSeries([MetricPoint(day: day, key: "hydration", value: 1000)],
                                           deviceId: "hydration")
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<20 {
                group.addTask {
                    try await store.addToMetricSeries(250, day: self.day, key: "hydration", deviceId: "hydration")
                }
            }
            try await group.waitForAll()
        }
        let total = try await value(store)
        XCTAssertEqual(total, 1000 + 20 * 250)
    }
}
