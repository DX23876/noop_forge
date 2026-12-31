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

    /// A WHOOP 4.0's byte counts from 77 to 100 only; the rest are unknown or status codes, 0 is no window.
    func testACandidateIsAPercentageFrom77() {
        XCTAssertEqual(StrapOxygen.candidatePercent(96), 96)
        XCTAssertEqual(StrapOxygen.candidatePercent(77), 77)
        XCTAssertEqual(StrapOxygen.candidatePercent(100), 100)
        for code in [nil, 0, 0x10, 0x20, 70, 72, 76, 101, 0x80, 0xA0] { XCTAssertNil(StrapOxygen.candidatePercent(code)) }
    }

    func testTheLastCandidateIsFoundThroughPages() async throws {
        let store = try await WhoopStore.inMemory()
        func aux(_ ts: Int, _ value: Int) -> V18AuxSample { V18AuxSample(ts: ts, recordIndex: ts, auxByte82: value) }
        let none = try await StrapOxygen.latestCandidate(store: store, deviceId: "strap")
        XCTAssertNil(none)
        let codes = (0..<9).map { aux(2_000 + $0, 0x20) }
        _ = try await store.insert(Streams(v18Aux: [aux(1_000, 95), aux(1_100, 97), aux(1_200, 72)] + codes), deviceId: "strap")
        let last = try await StrapOxygen.latestCandidate(store: store, deviceId: "strap", page: 4, pages: 5)
        XCTAssertEqual(last, 1_100)
        let tooFar = try await StrapOxygen.latestCandidate(store: store, deviceId: "strap", page: 4, pages: 2)
        XCTAssertNil(tooFar)
        let points = try await StrapOxygen.candidates(store: store, deviceId: "strap", from: 0, to: 3_000)
        XCTAssertEqual(points.map(\.percent), [95, 97])
    }

    func testOnlyAWhoop4sOwnFigureIsUnconfirmed() {
        XCTAssertTrue(StrapOxygen.isUnconfirmed(.strapOxygen, activeIsWhoop4: true))
        XCTAssertFalse(StrapOxygen.isUnconfirmed(.strapOxygen, activeIsWhoop4: false))
        XCTAssertFalse(StrapOxygen.isUnconfirmed(.imported, activeIsWhoop4: true))
    }
}
