import XCTest
import StrandCore
@testable import WhoopStore
@testable import NoopCore

/// Android's notifications ask the ledger by voice (op `conversation.voice`): the verdict, the channel of the stage and
/// the morning arbitration the Kotlin `ConversationGate` reads.
final class NotificationVoicesCoreTests: XCTestCase {
    private func object(_ json: String?) throws -> [String: Any] {
        let data = try XCTUnwrap(json?.data(using: .utf8))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testAVoiceAsksRecordsAndCarriesItsChannel() async throws {
        let store = try await WhoopStore.inMemory()
        let today = "2026-12-17"
        let first = try object(await CoreConversation.run(
            "conversation.voice", args: ["voice": "morningAdvice", "id": "morningAdvice-\(today)", "today": today,
                                         "now": 100], store: store))
        XCTAssertEqual(first["speak"] as? Bool, true)
        XCTAssertEqual(first["channel"] as? String, "forge_voice_normal")
        XCTAssertEqual(first["sound"] as? Bool, true)
        // The morning is taken: the check-in yields.
        let second = try object(await CoreConversation.run(
            "conversation.voice", args: ["voice": "coach-checkin", "id": "coach-checkin.\(today)", "today": today,
                                         "now": 200], store: store))
        XCTAssertEqual(second["speak"] as? Bool, false)
        XCTAssertEqual(second["silence"] as? String, "momentTaken")
        // Information stays quiet.
        let sync = try object(await CoreConversation.run(
            "conversation.voice", args: ["voice": "sync-reminder", "id": "sync.1", "mode": "peek", "today": today],
            store: store))
        XCTAssertEqual(sync["channel"] as? String, "forge_voice_quiet")
        XCTAssertEqual(sync["sound"] as? Bool, false)
        // A message speaks for its topic with its own priority: an urgent one passes even "quiet".
        _ = await CoreConversation.run("conversation.setPreference", args: ["key": "level", "value": "quiet"], store: store)
        let critical = try object(await CoreConversation.run(
            "conversation.voice", args: ["message": "battery-critical", "id": "m1", "today": today], store: store))
        XCTAssertEqual(critical["speak"] as? Bool, true)
        XCTAssertEqual(critical["importance"] as? Int, 4)
        let low = try object(await CoreConversation.run(
            "conversation.voice", args: ["message": "battery-low", "id": "m2", "today": today], store: store))
        XCTAssertEqual(low["speak"] as? Bool, false)
        let unknown = try object(await CoreConversation.run("conversation.voice", args: ["voice": "nope", "id": "x"],
                                                            store: store))
        XCTAssertEqual(unknown["speak"] as? Bool, false)
    }

    func testTheMorningOwnerAndTheChannels() async throws {
        let store = try await WhoopStore.inMemory()
        let owner = try object(await CoreConversation.run(
            "conversation.morningOwner", args: ["voice": "coach-checkin", "enabled": ["morning-letter", "coach-checkin"]],
            store: store))
        XCTAssertEqual(owner["owner"] as? String, "morning-letter")
        let channelsRaw = await CoreConversation.run("conversation.channels", args: [:], store: store)
        let json = try XCTUnwrap(channelsRaw)
        let rows = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["id"] as? String }, ["forge_voice_quiet", "forge_voice_normal", "forge_voice_urgent"])
        XCTAssertEqual(rows.map { $0["importance"] as? Int }, [2, 3, 4])
        let answersRaw = await CoreConversation.run("conversation.ratingAnswers", args: [:], store: store)
        let answersJSON = try XCTUnwrap(answersRaw)
        let answers = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(answersJSON.utf8)) as? [[String: Any]])
        XCTAssertEqual(answers.map { $0["rpe"] as? Int }, [2, 3, 5, 7, 10])
        XCTAssertEqual(answers.first?["key"] as? String, "easy")
    }
}
