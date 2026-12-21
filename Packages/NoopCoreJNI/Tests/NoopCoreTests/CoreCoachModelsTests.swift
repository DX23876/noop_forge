import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

@MainActor
final class CoreCoachModelsTests: CoachModelTestCase {
    private func refresh(_ provider: String, reader: StoreReader) async throws -> [String: Any] {
        let json = await CoreCoach.run("coach.models", args: ["provider": provider, "action": "refresh", "key": ""],
                                       reader: reader)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func testUnknownProviderAndMissingKeyReturnErrors() async throws {
        let (reader, _) = try await makeCoreCoach()
        for provider in ["unknown", "openAI"] {
            let result = try await refresh(provider, reader: reader)
            XCTAssertNotNil(result["error"] as? String)
        }
    }

    func testDailyDiscoveryDoesNotChangeTheModelUntilFollowIsEnabled() async throws {
        let (reader, coach) = try await makeCoreCoach()
        defer { AIKeyStore.clear(owner: "openAI") }
        coach.provider = .openAI
        coach.resetCatalogue()
        coach.fetchModelsOverride = { _, _ in .gpt(["gpt-6.1-terra", "gpt-6.3-astra"]) }
        func apply(_ action: String, model: String) async -> String {
            await CoreCoach.run("coach.models", args: ["provider": "openAI", "action": action,
                "key": "fixture", "model": model, "value": true], reader: reader)
        }
        _ = await apply("daily", model: "gpt-6.1-terra")
        XCTAssertEqual(coach.model, "gpt-6.1-terra")
        XCTAssertEqual(coach.availableModels, ["gpt-6.3-astra", "gpt-6.1-terra"])
        _ = await apply("follow", model: "gpt-6.1-terra")
        XCTAssertEqual(coach.model, "gpt-6.3-astra")
        _ = await apply("select", model: "gpt-6.1-terra")
        XCTAssertFalse(coach.followRecommended)
        XCTAssertEqual(coach.model, "gpt-6.1-terra")
    }

    func testMigrationRemovesRetiredModelsFromTheStoredCatalogue() async throws {
        var cache = CoachCatalogue()
        cache.update(["gpt-4o", "gpt-6.3-astra"], recommended: "gpt-4o")
        cache.save("openAI")
        _ = try await makeCoreCoach()
        let saved = CoachCatalogue.load("openAI")
        XCTAssertEqual(saved.models, ["gpt-6.3-astra"])
        XCTAssertNil(saved.recommended)
    }

    func testRetiredSummaryRequiresASeparateChoiceUntilReplaced() async throws {
        let defaults = UserDefaults.standard
        defaults.set("openAI", forKey: "ai.provider")
        defaults.set("gpt-6.3-astra", forKey: "ai.model")
        defaults.set("gpt-4o-mini", forKey: "ai.memoryModel")
        let (_, coach) = try await makeCoreCoach()
        XCTAssertEqual(coach.model, "gpt-6.3-astra")
        XCTAssertTrue(coach.model(for: .summary).isEmpty)
        XCTAssertNil(defaults.string(forKey: "ai.memoryModel"))
        XCTAssertEqual(defaults.stringArray(forKey: "ai.openAI.rolesNeedingChoice"), ["summary"])
        coach.memoryModel = "gpt-6-luna"
        XCTAssertEqual(coach.model(for: .summary), "gpt-6-luna")
        XCTAssertEqual(defaults.stringArray(forKey: "ai.openAI.rolesNeedingChoice"), [])
    }

    func testAndroidReceivesTheSameExclusionsAsTheCorePicker() async throws {
        let (reader, coach) = try await makeCoreCoach()
        let response = await CoreCoach.run("coach.models", args: ["provider": "openAI", "action": "check",
            "key": "", "model": "gpt-5-mini"], reader: reader)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any])
        XCTAssertEqual(json["excludedModelPattern"] as? String, OpenAIClient.legacyModelPattern)
        XCTAssertEqual(json["selected"] as? String, "")
        coach.setCustomModel("GPT-5.4")
        XCTAssertTrue(coach.model.isEmpty)
        XCTAssertEqual(AIProvider.custom.restoredModel("gpt-4o"), "gpt-4o")
    }

    func testRetiredPinRequiresAChoiceEvenWhenFollowingWasEnabled() async throws {
        var cache = CoachCatalogue()
        cache.update(["gpt-6.3-astra"], recommended: "gpt-6.3-astra")
        cache.setDaily(true)
        cache.setFollow(true)
        cache.save("openAI")
        let defaults = UserDefaults.standard
        defaults.set("openAI", forKey: "ai.provider")
        defaults.set("gpt-5-mini", forKey: "ai.model")
        let (_, coach) = try await makeCoreCoach()
        XCTAssertTrue(coach.checkDaily)
        XCTAssertFalse(coach.followRecommended)
        XCTAssertTrue(AIKeyStore.save("fixture", owner: "openAI"))
        defer { AIKeyStore.clear(owner: "openAI") }
        coach.fetchModelsOverride = { _, _ in .gpt(["gpt-6.3-astra"]) }
        await coach.refreshModels()
        XCTAssertFalse(coach.followRecommended)
        XCTAssertTrue(coach.model.isEmpty)
        XCTAssertTrue(coach.availableModels.contains("gpt-6.3-astra"))
        await coach.testConnection()
        XCTAssertEqual(coach.connectionTest, .failed(AICoachError.noModel.localizedDescription))
    }

    func testDismissDoesNotReconfigureOrClearTheCredential() async throws {
        let (reader, coach) = try await makeCoreCoach()
        coach.provider = .openAI
        coach.setKey("fixture")
        defer { coach.clearKey() }
        coach.model = "pinned"
        _ = await CoreCoach.run("coach.models", args: ["provider": "openAI", "action": "dismiss",
                                                      "model": "stale", "key": ""], reader: reader)
        XCTAssertEqual(coach.model, "pinned")
        XCTAssertTrue(coach.hasKey)
    }

    func testSignInReplacesAnUnavailableModelAndKeepsAPinnedOne() async throws {
        let (_, coach) = try await makeCoreCoach()
        coach.provider = .chatGPT
        coach.setKey("fixture")
        defer { coach.clearKey() }
        coach.fetchModelsOverride = { _, _ in .gpt(["gpt-5", "gpt-6.3-astra", "gpt-6-luna"]) }
        coach.model = "unavailable"
        await coach.chatGPTSignedIn()
        XCTAssertEqual(coach.model, "gpt-6.3-astra")
        XCTAssertEqual(coach.model(for: .summary), "gpt-6-luna")
        coach.setCustomModel("gpt-5")
        await coach.chatGPTSignedIn()
        XCTAssertEqual(coach.model, "gpt-5")
    }

    func testKeylessCustomUsesFirstModelAndRetainsCatalogueOnEmptyRefresh() async throws {
        let (reader, coach) = try await makeCoreCoach()
        coach.provider = .custom
        coach.model = ""
        coach.fetchModelsOverride = { _, _ in ModelListing(ids: ["local"]) }
        let result = try await refresh("custom", reader: reader)
        XCTAssertEqual(result["selected"] as? String, "local")
        XCTAssertEqual(result["models"] as? [String], ["local"])
        coach.fetchModelsOverride = { _, _ in ModelListing(ids: []) }
        let empty = try await refresh("custom", reader: reader)
        XCTAssertNotNil(empty["error"] as? String)
        XCTAssertEqual(coach.catalogue.models, ["local"])
    }
}
