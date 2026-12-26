import XCTest
@testable import WhoopStore

final class MedalStoreTests: XCTestCase {
    func testMedalsAreReplacedRemovedAndMarkedOnce() async throws {
        let store = try await WhoopStore.inMemory()
        var a = MedalRow(id: "a", groupName: "records", earnedDay: "2026-01-02", evidenceId: "w1", awardedTs: 10)
        let b = MedalRow(id: "b", groupName: "weeks", earnedDay: "2026-02-02", evidenceId: "w2", awardedTs: 10, seenTs: 11)
        try await store.saveMedals([a, b])
        try await store.markMedalsSeen(["a", "b", "none"], at: 20)
        a.seenTs = 20
        var rows = try await store.medals()
        XCTAssertEqual(rows, [b, a], "newest first, and one already shown keeps its time")
        a.evidenceId = "w3"
        try await store.saveMedals([a], removing: ["b"])
        rows = try await store.medals()
        XCTAssertEqual(rows, [a])
    }

    func testAQuestBelongsToItsWeek() async throws {
        let store = try await WhoopStore.inMemory()
        var q = QuestRow(weekStart: "2026-01-05", kind: "distance", subject: "Running", usual: 20, target: 21, choice: "accepted", decidedTs: 1)
        try await store.saveQuest(q)
        q.choice = "dismissed"
        try await store.saveQuest(q)
        let mine = try await store.quests(weekStart: "2026-01-05"), other = try await store.quests(weekStart: "2026-01-12")
        XCTAssertEqual(mine, [q])
        XCTAssertEqual(other, [])
        try await store.deleteQuest(weekStart: "2026-01-05", kind: "distance")
        let gone = try await store.quests(weekStart: "2026-01-05")
        XCTAssertEqual(gone, [])
    }
}
