import StrandImport
import WhoopStore
import XCTest
@testable import NoopCore
@testable import StrandCore

/// A workout file through the core, as Android's Data Sources page and its Training tab hand it over.
final class WorkoutFileImportTests: XCTestCase {
    private func add(_ text: String, _ name: String, to store: WhoopStore) async throws -> [String: Any] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        let answer = await CoreImport.run(kind: "activity", path: url.path, deviceId: "", store: store)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
    }

    func testAWorkoutIsStoredAndCounted() async throws {
        let store = try await WhoopStore.inMemory()
        let answer = try await add("""
            <gpx><trk><type>running</type><trkseg><trkpt lat="48.0" lon="11.5"><time>2026-06-01T10:00:00Z</time></trkpt>\
            <trkpt lat="48.001" lon="11.5"><time>2026-06-01T10:01:00Z</time></trkpt></trkseg></trk></gpx>
            """, "run.gpx", to: store)
        XCTAssertNil(answer["error"])
        XCTAssertEqual(answer["recordCount"] as? Int, 1)
        let stored = try await store.workouts(deviceId: ActivityFileImporter.sourceId, from: 0, to: .max, limit: 5)
        XCTAssertEqual(stored.map(\.sport), ["Running"])
    }

    func testAFileWithoutAWorkoutSaysSo() async throws {
        let store = try await WhoopStore.inMemory()
        let answer = try await add("<gpx></gpx>", "empty.gpx", to: store)
        XCTAssertEqual(answer["error"] as? String, "nothingUsable")
        XCTAssertFalse((answer["message"] as? String ?? "").isEmpty)
    }
}
