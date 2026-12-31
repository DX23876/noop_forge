import XCTest
@testable import WhoopStore
@testable import NoopCore

/// `storage.problem` and its neighbours: what Android shows and does while the store does not open.
final class CoreStoreRescueTests: XCTestCase {
    private var dir: URL!
    private var path: String { dir.appendingPathComponent("noop-core.sqlite").path }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("store-rescue-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        StoreOpenStatus.forget(path: path)
        try? FileManager.default.removeItem(at: dir)
    }

    private func ask(_ op: String, _ extra: [String: Any] = [:]) async throws -> [String: Any] {
        var args: [String: Any] = ["path": path]
        args.merge(extra) { _, new in new }
        let body = String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self)
        let answer = await CoreCall.run(op, body)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
    }

    func testAHealthyStoreShowsNothing() async throws {
        let before = try await ask("storage.problem")
        XCTAssertNil(before["page"])
        XCTAssertEqual(before["opened"] as? Bool, false)
        _ = try await WhoopStore(path: path)
        let after = try await ask("storage.problem")
        XCTAssertNil(after["page"])
        XCTAssertNil(after["result"])
        XCTAssertEqual(after["opened"] as? Bool, true)
    }

    func testABrokenFileIsShownCopiedAndRebuiltOnlyOnTheSecondWord() async throws {
        let rubbish = Data(repeating: 0x41, count: 40_000)
        try rubbish.write(to: URL(fileURLWithPath: path))
        do { _ = try await WhoopStore(path: path); XCTFail("opened") } catch {}

        let shown = try await ask("storage.problem")
        let page = try XCTUnwrap(shown["page"] as? [String: Any])
        let steps = try XCTUnwrap(page["actions"] as? [[String: Any]]).compactMap { $0["step"] as? String }
        XCTAssertEqual(steps, ["retry", "copy", "restore", "report", "rebuild"])
        XCTAssertFalse((shown["question"] as? String ?? "").isEmpty)

        let zip = dir.appendingPathComponent("copy.zip")
        let copied = try await ask("storage.copy", ["dest": zip.path])
        XCTAssertEqual(copied["ok"] as? Bool, true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: zip.path))
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), rubbish)

        let first = try await ask("storage.rebuild")
        XCTAssertEqual(first["error"] as? String, "nothingReadable")
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), rubbish)

        let second = try await ask("storage.rebuild", ["allowEmpty": true])
        XCTAssertEqual(second["ok"] as? Bool, true)
        _ = try await WhoopStore(path: path)
        let result = try await ask("storage.problem")
        XCTAssertNotNil(result["result"])
        _ = try await ask("storage.rebuildSeen")
        let later = try await ask("storage.problem")
        XCTAssertNil(later["result"])
    }

    func testAKeptFileIsListedCopiedAndDeleted() async throws {
        _ = try await WhoopStore(path: path)
        let none = try await ask("storage.kept")
        XCTAssertEqual((none["files"] as? [Any])?.count, 0)

        let name = "noop-core.sqlite.kept-1790000000"
        try Data(repeating: 0x41, count: 4_000).write(to: dir.appendingPathComponent(name))
        let listed = try await ask("storage.kept")
        let file = try XCTUnwrap((listed["files"] as? [[String: Any]])?.first)
        XCTAssertEqual(file["name"] as? String, name)
        XCTAssertEqual((file["bytes"] as? NSNumber)?.int64Value, 4_000)
        XCTAssertEqual((file["at"] as? NSNumber)?.int64Value, 1_790_000_000_000)

        let zip = dir.appendingPathComponent("kept.zip")
        let copied = try await ask("storage.keptCopy", ["name": name, "dest": zip.path])
        XCTAssertEqual(copied["ok"] as? Bool, true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: zip.path))

        let refused = try await ask("storage.keptDelete", ["name": "noop-core.sqlite"])
        XCTAssertNotNil(refused["error"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        let deleted = try await ask("storage.keptDelete", ["name": name])
        XCTAssertEqual(deleted["ok"] as? Bool, true)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path))
    }

    func testEveryKindHasItsWordsAndOnlyABrokenFileOffersARebuild() {
        for kind in StoreOpenProblem.Kind.allCases {
            let problem = StoreOpenProblem(kind: kind)
            let page = StoreProblemPage(problem)
            XCTAssertFalse(page.title.isEmpty)
            XCTAssertEqual(page.lines.count, 2)
            XCTAssertEqual(page.actions.first?.step, .retry)
            XCTAssertEqual(page.actions.contains { $0.step == .rebuild }, problem.canRebuild)
        }
    }

    func testTheDemoNamesReachTheirPages() {
        for name in ["damaged", "newer", "migration", "full", "unreadable", "foreign", "result", "empty"] {
            XCTAssertNotNil(StoreProblemDemo(name: name), name)
        }
        XCTAssertNil(StoreProblemDemo(name: "nonsense"))
    }

    func testARestoreFindsTheFileThatDidNotOpen() throws {
        try Data(repeating: 0x41, count: 40_000).write(to: URL(fileURLWithPath: path))
        guard ShadowSession.storeAndPath == nil else { throw XCTSkip("a session already runs in this process") }
        XCTAssertNotEqual(ShadowSession.start(path: path, deviceId: ""), 0)
        XCTAssertEqual(ShadowSession.storePath, path)
    }
}
