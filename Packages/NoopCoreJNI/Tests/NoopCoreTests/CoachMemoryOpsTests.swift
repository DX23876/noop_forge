import Foundation
import XCTest
import WhoopStore
import StrandCore
@testable import NoopCore

/// The remembered facts (`coach.memory.*`) and the semantic memory (`coach.semantic.*`) are two op families: a shared
/// prefix once sent Android's Add, Edit and Delete to the semantic router, which answered "unknown" (review 2026-12-12).
@MainActor
final class CoachMemoryOpsTests: XCTestCase {
    func testTheFactOpsReachTheRememberedFacts() async throws {
        CoreCoach.resetForTesting()
        defer { CoachMemory.shared.clearAll(); CoreCoach.resetForTesting() }
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        CoachMemory.shared.clearAll()

        let added = await CoreCoach.run("coach.memory.add", args: ["text": "Knee surgery in 2024", "category": "health"],
                                        reader: reader)
        let facts = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(added.utf8)) as? [String: Any])["facts"]
            as? [[String: Any]]
        XCTAssertEqual(facts?.compactMap { $0["text"] as? String }, ["Knee surgery in 2024"])

        let cleared = await CoreCoach.run("coach.memory.clear", args: [:], reader: reader)
        XCTAssertTrue(cleared.contains(#""facts":[]"#), cleared)
    }

    /// A pinned fact moves under "Frames every reply", is counted in the reach line and named in the last warning.
    func testAPinnedFactFramesEveryReply() async throws {
        CoreCoach.resetForTesting()
        defer { CoachMemory.shared.clearAll(); CoreCoach.resetForTesting() }
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        CoachMemory.shared.clearAll()

        let empty = try object(await CoreCoach.run("coach.memory", args: [:], reader: reader))
        XCTAssertNil(empty["reach"] as? String, "an empty memory reaches nobody")

        let added = try object(await CoreCoach.run("coach.memory.add",
                                                   args: ["text": "Left knee: no deep squats", "category": "health"], reader: reader))
        let fact = try XCTUnwrap((added["facts"] as? [[String: Any]])?.first)
        let id = try XCTUnwrap(fact["id"] as? String)
        XCTAssertEqual(added["saved"] as? Bool, true)
        XCTAssertFalse((fact["details"] as? [String] ?? []).isEmpty, "every fact says where it came from")

        let unpinned = try object(await CoreCoach.run("coach.memory.unpin", args: ["id": id], reader: reader))
        let pinned = try object(await CoreCoach.run("coach.memory.pin", args: ["id": id], reader: reader))
        XCTAssertEqual((pinned["facts"] as? [[String: Any]])?.first?["pinned"] as? Bool, true)
        XCTAssertEqual((unpinned["facts"] as? [[String: Any]])?.first?["pinned"] as? Bool, false)
        XCTAssertNotEqual(pinned["reach"] as? String, unpinned["reach"] as? String)
        XCTAssertNotEqual(pinned["forgetWarning"] as? String, unpinned["forgetWarning"] as? String)
    }

    /// The starter questions come from the same list as the iPhone's: the fixed ones while nothing is known.
    func testTheStarterQuestionsAreTheSharedOnes() async throws {
        CoreCoach.resetForTesting()
        defer { CoreCoach.resetForTesting() }
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let answer = try object(await CoreCoach.run("coach.prompts", args: [:], reader: reader))
        let prompts = try XCTUnwrap(answer["suggestions"] as? [String])
        XCTAssertFalse(prompts.isEmpty)
        XCTAssertLessThanOrEqual(prompts.count, CoachPrompts.maxSuggestions)
    }

    private func object(_ json: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], json)
    }

    func testTheSemanticOpsAnswerStatus() async throws {
        CoreCoach.resetForTesting()
        defer { CoreCoach.resetForTesting() }
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let status = await CoreCoach.run("coach.semantic.status", args: [:], reader: reader)
        XCTAssertTrue(status.contains(#""enabled""#), status)
        XCTAssertTrue(status.contains(#""testLines":["#), "the engine's own numbers for the Test Centre: \(status)")
    }
}
