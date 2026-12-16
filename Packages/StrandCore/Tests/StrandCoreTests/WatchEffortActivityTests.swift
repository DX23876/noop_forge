import XCTest
import StrandAnalytics
import WhoopStore
@testable import StrandCore

final class WatchEffortActivityTests: XCTestCase {
    override func tearDown() { SparseHeartRateFill.setEnabled(false) }

    func testOnlyAWatchDayWithTheLabSwitchOnReadsMovement() async throws {
        let store = try await WhoopStore.inMemory()
        let start = 1_795_219_200
        _ = try await store.upsertHealthEnergyBuckets([
            HealthEnergyBucketRow(deviceId: MetricResolver.appleHealthSource, sourceId: "watch",
                                  sourceKind: .appleWatch, bucketStart: start, activeKcal: 12, basalKcal: nil,
                                  averageHr: nil, steps: 300, distanceM: nil, strideM: nil, workout: false,
                                  coverageSeconds: 300, sampleCount: 3, quality: 1),
            HealthEnergyBucketRow(deviceId: MetricResolver.appleHealthSource, sourceId: "iphone",
                                  sourceKind: .iPhone, bucketStart: start, activeKcal: nil, basalKcal: nil,
                                  averageHr: nil, steps: 280, distanceM: nil, strideM: nil, workout: false,
                                  coverageSeconds: 300, sampleCount: 3, quality: 1),
        ])
        let off = await WatchEffortActivity.read(store: store, owner: HealthPlatformDevice.appleWatch,
                                                 from: start, to: start + 3_600)
        XCTAssertNil(off, "the Lab switch is off by default")
        SparseHeartRateFill.setEnabled(true)
        let strap = await WatchEffortActivity.read(store: store, owner: "my-whoop", from: start, to: start + 3_600)
        XCTAssertNil(strap, "a strap day is never filled")
        let watch = await WatchEffortActivity.read(store: store, owner: HealthPlatformDevice.appleWatch,
                                                   from: start, to: start + 3_600)
        XCTAssertEqual(watch, [.init(start: start, seconds: 300, activeKcal: 12, steps: 300)], "the phone's steps stay out")
    }
}
