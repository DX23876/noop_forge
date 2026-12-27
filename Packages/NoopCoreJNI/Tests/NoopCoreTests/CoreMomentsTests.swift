import StrandCore
import WhoopStore
import XCTest
@testable import NoopCore

/// The `moments.*` operations as Android calls them.
final class CoreMomentsTests: XCTestCase {
    func testAMomentIsAddedNotedListedAndDeleted() async throws {
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        func call(_ op: String, _ args: [String: Any]) async -> String { await CoreMoments.run(op, args, reader: reader) }
        let added = await call("moments.add", ["seconds": [1_766_000_000.4, 1_766_000_100]])
        XCTAssertEqual(added, #"{"ok":true}"#)
        let noted = await call("moments.setNote", ["ts": 1_766_000_000, "note": "stairs"])
        XCTAssertEqual(noted, #"{"ok":true}"#)
        let list = await call("moments.list", ["from": 0, "to": 1_766_000_200])
        let lines = try JSONDecoder().decode([MarkedMoments.Line].self, from: Data(list.utf8))
        XCTAssertEqual(lines, [.init(ts: 1_766_000_100, note: nil, pulse: nil), .init(ts: 1_766_000_000, note: "stairs", pulse: nil)])
        let deleted = await call("moments.delete", ["ts": 1_766_000_100])
        XCTAssertEqual(deleted, #"{"ok":true}"#)
        let twice = await call("moments.delete", ["ts": 1_766_000_100])
        XCTAssertEqual(twice, #"{"ok":false}"#)
        let nothing = await call("moments.delete", [:])
        XCTAssertEqual(nothing, #"{"error":"args"}"#)
    }
}
