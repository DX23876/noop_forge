import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore
@testable import StrandCore

/// Part C of round B through the operations Android calls: one card after a workout, one line during it, "No, thanks", past weather,
/// medicines of the journal.
@MainActor
final class CoreGapsTests: XCTestCase {
    private var store: WhoopStore!
    private var reader: StoreReader { StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []) }
    private let now = 1_797_768_000
    override func setUp() async throws { store = try await WhoopStore.inMemory() }
    private func object(_ text: String) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text) }
    private func args(_ a: [String: Any]) -> [String: Any] { ["now": now, "timeZone": "UTC"].merging(a) { $1 } }

    func testNoThanksIsKept() async throws {
        func call(_ op: String, _ a: [String: Any]) async throws -> [String: Any] { try object(await CoreOffers.run(op, args(a), store: store)) }
        _ = try await call("offers.answer", ["offer": "runWalk", "answer": "no"])
        let a = try await call("offers.read", ["offer": "runWalk"]); XCTAssertEqual(a["answer"] as? String, "no")
        _ = try await call("offers.answer", ["offer": "runWalk", "answer": "open"])
        let b = try await call("offers.read", ["offer": "runWalk"]); XCTAssertNil(b["answer"] as? String)
        let bad = try await call("offers.answer", ["offer": "runWalk", "answer": "perhaps"]); XCTAssertEqual(bad["error"] as? String, "args")
    }
}
