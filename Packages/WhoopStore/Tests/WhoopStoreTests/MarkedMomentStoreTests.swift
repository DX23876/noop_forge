import XCTest
import WhoopProtocol
@testable import WhoopStore

/// Marked moments live in the `event` table under an owner of their own: added once per second, their note written
/// beside them, gone one by one, and untouched when a strap's data is deleted.
final class MarkedMomentStoreTests: XCTestCase {
    func testAMomentIsAddedOnceAndKeepsItsNote() async throws {
        let store = try await WhoopStore.inMemory()
        let first = try await store.addMarkedMoments(at: [1_000, 2_000, 1_000])
        XCTAssertEqual(first, 2)
        let noted = try await store.setMarkedMomentNote(ts: 1_000, note: "coffee \"two\"\u{1F600}")
        XCTAssertTrue(noted)
        let again = try await store.addMarkedMoments(at: [1_000, 2_000])
        XCTAssertEqual(again, 0, "the old list handed over twice adds nothing")
        let all = try await store.markedMoments(from: 0, to: 5_000)
        XCTAssertEqual(all, [MarkedMoment(ts: 2_000), MarkedMoment(ts: 1_000, note: "coffee \"two\"\u{1F600}")])
        let window = try await store.markedMoments(from: 1_500, to: 5_000)
        XCTAssertEqual(window.map(\.ts), [2_000])
        _ = try await store.setMarkedMomentNote(ts: 1_000, note: nil)
        let cleared = try await store.markedMoments(from: 1_000, to: 1_000)
        XCTAssertEqual(cleared, [MarkedMoment(ts: 1_000)])
    }

    func testDeletingSaysWhetherThereWasOne() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.addMarkedMoments(at: [1_000])
        let gone = try await store.deleteMarkedMoment(ts: 1_000)
        let twice = try await store.deleteMarkedMoment(ts: 1_000)
        let note = try await store.setMarkedMomentNote(ts: 1_000, note: "late")
        XCTAssertTrue(gone)
        XCTAssertFalse(twice)
        XCTAssertFalse(note, "a note brings no deleted moment back")
        _ = try await store.addMarkedMoments(at: [3_000, 4_000])
        try await store.deleteAllMarkedMoments()
        let none = try await store.markedMoments(from: 0, to: 5_000)
        XCTAssertEqual(none, [])
    }

    func testAStrapsOwnEventsAndItsDeletionLeaveTheMomentsAlone() async throws {
        let store = try await WhoopStore.inMemory()
        _ = try await store.addMarkedMoments(at: [1_000])
        try await store.recordEvent(deviceId: "my-whoop", ts: 1_000, kind: "DOUBLE_TAP(14)", payloadJSON: "{}")
        try await store.deleteAllData(deviceId: "my-whoop")
        let left = try await store.markedMoments(from: 0, to: 5_000)
        XCTAssertEqual(left, [MarkedMoment(ts: 1_000)])
        let strap = try await store.events(deviceId: "my-whoop", from: 0, to: 5_000, limit: 10)
        XCTAssertEqual(strap.count, 0)
    }
}
