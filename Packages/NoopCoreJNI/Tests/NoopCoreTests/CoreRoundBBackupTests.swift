import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// What the wearer enters through `sober.*`, `medications.*`, `quests` and the cycle question survives a backup and a
/// restore on Android and reads the same through the same operations.
@MainActor
final class CoreRoundBBackupTests: XCTestCase {
    func testTheOperationsAnswerTheSameAfterARestore() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("core-round-b-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let now: [String: Any] = ["now": 1_790_000_000, "timeZone": "Europe/Berlin"]
        func reader(_ store: WhoopStore) -> StoreReader {
            StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"])
        }
        func answers(_ store: WhoopStore) async throws -> [String] {
            let sober = await CoreSober.run("sober.state", now, store: store, reader: reader(store))
            let medications = await CoreMedications.run("medications.state", now, store: store, reader: StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: []))
            let question = await CoreCycle.run("cycle.fertileReminder", now.merging(["enabled": true]) { $1 }, store: store)
            let medals = try await store.medals().map(\.id)
            let quests = try await store.quests(weekStart: "2026-09-14").map(\.kind)
            let no = await CoreOffers.run("offers.read", ["offer": "runWalk"], store: store)
            let weather = await CorePastWeather.run("weather.past.read", now, store: store)
            return [sober, medications, question ?? "", no, weather] + medals + quests
        }

        let sourcePath = dir.appendingPathComponent("source.sqlite").path, targetPath = dir.appendingPathComponent("target.sqlite").path
        let source = try await WhoopStore(path: sourcePath)
        let started = await CoreSober.run("sober.start", now.merging(["kind": "custom", "customName": "Chips", "noticeConfirmed": true]) { $1 }, store: source,
                                          reader: reader(source))
        XCTAssertTrue(started.contains("Chips"), started)
        let saved = await CoreMedications.run("medications.takeOver", now.merging(["name": "Ibu", "times": [480], "behaviourId": "pain_relief"]) { $1 }, store: source, reader: StoreReader(store: source, activeDeviceId: "my-whoop", registeredWhoopIds: []))
        XCTAssertTrue(saved.contains("Ibu"), saved)
        _ = await CoreCycle.run("cycle.confirmFertileReminder", now.merging(["confirmed": true, "enabled": true]) { $1 }, store: source)
        try await source.saveMedals([MedalRow(id: "goal.x", groupName: "goals", earnedDay: "2026-09-15", evidenceId: "x", awardedTs: 1)])
        try await source.saveQuest(QuestRow(weekStart: "2026-09-14", kind: "strengthSets", usual: 20, target: 21, choice: "accepted", decidedTs: 1))
        _ = await CoreOffers.run("offers.answer", now.merging(["offer": "runWalk", "answer": "no"]) { $1 }, store: source)
        _ = await CorePastWeather.run("weather.past.set", now.merging(["on": false]) { $1 }, store: source)
        let before = try await answers(source)
        XCTAssertTrue(before[4].contains("\"consent\":false"), before[4])
        XCTAssertTrue(before[3].contains("no"), before[3])
        XCTAssertTrue(before[1].contains("\"inJournal\":[\"pain_relief\"]"), before[1])
        XCTAssertTrue(before[2].contains("allowed"), before[2])
        XCTAssertEqual(before.count, 7)

        let backup = dir.appendingPathComponent("noop.noopbak").path
        let exported = await CoreBackup.export(store: source, dbPath: sourcePath, to: backup, scratch: dir.path, appVersion: "1", appBuild: "1")
        XCTAssertEqual(exported, .done)
        _ = try await WhoopStore(path: targetPath)
        XCTAssertEqual(CoreBackup.restore(from: backup, toDatabaseAt: targetPath, scratch: dir.path), .imported)
        let after = try await answers(try await WhoopStore(path: targetPath))
        XCTAssertEqual(after, before)
    }
}
