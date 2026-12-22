import Foundation
import StrandCore
import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore

/// The race page and its setup as Android calls them (`studio.race.*`).
@MainActor
final class CoreRaceTests: XCTestCase {

    private func reader() async throws -> StoreReader {
        StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "race-\(UUID().uuidString)", registeredWhoopIds: [])
    }

    private func run(_ op: String, _ args: [String: Any], _ reader: StoreReader) async throws -> [String: Any] {
        var all = args
        all["age"] = 40
        let text = await CoreStudio.run(op, all, reader: reader)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    private func plan(_ family: PlannedDay.Family = .running, race: RaceSetup? = nil) -> StudioPlan {
        let today = StoreReader.localDayKey(Date())
        let goal = StudioGoal(id: "r", kind: .race, dueDay: StudioDay.add(today, 30), family: family, distanceM: 10_000, race: race)
        return StudioPlan(id: "p", title: "", goals: StudioGoalStack([goal]), availability: StudioAvailability(days: []),
                          setup: StudioSetup(), startDay: today, phases: [], createdAt: 1, updatedAt: 1)
    }

    private func wire(_ plan: StudioPlan) throws -> Any { try XCTUnwrap(CoreStudio.encode(plan)) }

    private func cards(_ out: [String: Any]) throws -> [String] {
        let page = try XCTUnwrap(out["page"] as? [String: Any])
        return try XCTUnwrap(page["cards"] as? [[String: Any]]).compactMap { $0["kind"] as? String }
    }

    func testWithoutASpeedThePageSaysWhatIsMissing() async throws {
        let out = try await run("studio.race.page", ["plan": try wire(plan())], try await reader())
        XCTAssertEqual(try cards(out).first, "missing")
    }

    func testAnAnsweredSetupIsStoredAndGivesTheWholePage() async throws {
        let reader = try await reader()
        let open = try await run("studio.race.open", ["plan": try wire(plan()), "goalId": "r", "step": 2], reader)
        let id = try XCTUnwrap(open["id"] as? String)
        _ = try await run("studio.race.set", ["id": id, "field": "known", "value": "true"], reader)
        let form = try await run("studio.race.set", ["id": id, "field": "knownMinutes", "value": "50"], reader)
        let preview = try XCTUnwrap((form["form"] as? [String: Any])?["preview"] as? [String: Any])
        XCTAssertNotEqual(preview["value"] as? String, "–")
        let saved = try await run("studio.race.save", ["id": id], reader)
        let stored = try XCTUnwrap(CoreStudio.decode(StudioPlan.self, saved["plan"]))
        XCTAssertEqual(stored.goals.goals.first?.race?.known?.seconds, 3_000)
        let page = try await run("studio.race.page", ["plan": try wire(stored)], reader)
        let kinds = try cards(page)
        XCTAssertEqual(Array(kinds.prefix(3)), ["time", "weather", "course"])
        for k in ["pacing", "food", "radar", "sheet", "week", "day", "recovery", "shoes"] { XCTAssertTrue(kinds.contains(k), k) }
    }

    func testWeatherIsOnlyDueAfterAYes() async throws {
        let reader = try await reader()
        var race = RaceSetup()
        race.setPlace(lat: 48.1371, lon: 11.5754)
        _ = try await reader.store.saveStudioPlan(plan(race: race), status: .active)
        _ = try await run("studio.load", [:], reader)
        let before = try await run("studio.race.weatherDue", [:], reader)
        XCTAssertEqual((before["jobs"] as? [Any])?.count, 0)
        _ = try await run("studio.race.weatherConsent", ["on": true], reader)
        let after = try await run("studio.race.weatherDue", [:], reader)
        let urls = try XCTUnwrap((after["jobs"] as? [[String: Any]])?.first?["urls"] as? [String])
        XCTAssertTrue(urls.allSatisfy { $0.contains("open-meteo.com") && !$0.contains("48.13") }, "the place is rounded")
    }

    func testABuilderRaceKeepsItsAnswersWithoutAStoredPlan() async throws {
        let reader = try await reader()
        let page = try await run("studio.builder.open", [:], reader)
        let builder = try XCTUnwrap(page["id"] as? String)
        CoreStudioBuilder.builders[builder]?.goals.goals = plan().goals.goals
        let open = try await run("studio.race.open", ["builder": builder, "goalId": "r"], reader)
        let id = try XCTUnwrap(open["id"] as? String)
        _ = try await run("studio.race.set", ["id": id, "field": "distance", "value": "21097.5"], reader)
        let back = try await run("studio.race.save", ["id": id], reader)
        XCTAssertNotNil(back["preview"] as? [String: Any])
        XCTAssertEqual(CoreStudioBuilder.builders[builder]?.goals.goals.first?.distanceM, 21_097.5)
    }

    func testShoesAreAddedAndPutAway() async throws {
        let reader = try await reader()
        let added = try await run("studio.race.shoesSet", ["field": "add", "value": ""], reader)
        let id = try XCTUnwrap(added["open"] as? String)
        let named = try await run("studio.race.shoesSet", ["field": "name.\(id)", "value": "Blue ones", "open": id], reader)
        XCTAssertTrue("\(named)".contains("Blue ones"))
        _ = try await run("studio.race.shoesSet", ["field": "retire.\(id)", "value": "", "open": id], reader)
        let shoes = await RaceLibrary.shoes(reader.store)
        XCTAssertEqual(shoes.map(\.retired), [true])
    }
}
