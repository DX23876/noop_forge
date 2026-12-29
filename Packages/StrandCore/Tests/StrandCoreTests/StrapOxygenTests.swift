import XCTest
@testable import StrandCore
import WhoopProtocol
import WhoopStore

final class StrapOxygenTests: XCTestCase {
    func testOnlyPercentagesAreDrawnInOrder() async throws {
        let store = try await WhoopStore.inMemory()
        let before = try await StrapOxygen.ever(store: store, deviceId: "strap")
        XCTAssertFalse(before)
        func aux(_ ts: Int, _ value: Int) -> V18AuxSample { V18AuxSample(ts: ts, recordIndex: ts, auxByte82: value) }
        _ = try await store.insert(Streams(v18Aux: [aux(1_300, 97), aux(1_100, 95), aux(1_200, 12), aux(1_400, 100), aux(5_000, 96)]), deviceId: "strap")
        let points = try await StrapOxygen.points(store: store, deviceId: "strap", from: 1_000, to: 2_000)
        XCTAssertEqual(points, [.init(ts: 1_100, percent: 95), .init(ts: 1_300, percent: 97), .init(ts: 1_400, percent: 100)])
        let ever = try await StrapOxygen.ever(store: store, deviceId: "strap")
        XCTAssertTrue(ever)
        let other = try await StrapOxygen.points(store: store, deviceId: "other", from: 0, to: 9_000)
        XCTAssertEqual(other, [])
    }
}
