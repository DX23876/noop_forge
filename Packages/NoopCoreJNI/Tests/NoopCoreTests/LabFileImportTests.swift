import XCTest
import WhoopStore
@testable import NoopCore
@testable import StrandCore

/// A file of lab values through the core, as Android hands it over. All data is made up.
final class LabFileImportTests: XCTestCase {
    private func add(_ text: String, to store: WhoopStore) async throws -> [String: Any] {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lab-\(UUID().uuidString).csv")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        try Data(text.utf8).write(to: url)
        let answer = await CoreImport.run(kind: "markers", path: url.path, deviceId: "my-whoop", store: store)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
    }

    private func readings(_ key: String, _ store: WhoopStore) async throws -> [LabMarkerRow] {
        try await store.labMarkers(deviceId: "my-whoop", markerKey: key)
    }

    /// One cell that can only be read one way settles the file: 62,500 beside 62,5 is 62.5, and 03/04 beside 15/04 is the third of April.
    func testOneClearCellSettlesNumbersAndDates() async throws {
        let store = try await WhoopStore.inMemory()
        let key = "creatinine"
        let file = "date;marker;value;unit\n03/04/2026;Creatinine;62,500;umol/L\n15/04/2026;Creatinine;62,5;umol/L\n"
        let answer = try await add(file, to: store)
        XCTAssertEqual(answer["recordCount"] as? Int, 2)
        XCTAssertEqual(answer["earliest"] as? String, "2026-04-03")
        XCTAssertEqual((answer["counts"] as? [String: Any])?["labMarker"] as? Int, 2)
        let rows = try await readings(key, store)
        XCTAssertEqual(Set(rows.map(\.day)), ["2026-04-03", "2026-04-15"])
        XCTAssertEqual(rows.compactMap(\.value), [62.5, 62.5])
        // The same file again replaces its readings.
        _ = try await add(file, to: store)
        let again = try await readings(key, store)
        XCTAssertEqual(again.count, 2)
    }

    func testAFileWithoutReadingsSaysSo() async throws {
        let store = try await WhoopStore.inMemory()
        let answer = try await add("this is not\na csv at all", to: store)
        XCTAssertEqual(answer["error"] as? String, "nothingUsable")
        XCTAssertFalse((answer["message"] as? String ?? "").isEmpty)
    }

    /// A reading keeps its moment wherever the phone is, and a day that does not exist has none.
    func testNoonOfADay() {
        XCTAssertEqual(LabMarkerFile.noonEpoch("2026-01-10"), 1_768_046_400)
        XCTAssertEqual(LabMarkerFile.noonEpoch("2026-02-31"), 0)
        XCTAssertEqual(LabMarkerFile.noonEpoch(""), 0)
    }
}
