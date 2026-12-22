import XCTest
import StrandCore
import WhoopStore
@testable import NoopCore

/// Blood pressure from Health Connect on Android, over the wire `CoreBloodPressure.kt` uses.
final class CoreHealthRecordsTests: XCTestCase {
    private func call(_ op: String, _ args: [String: Any], _ reader: StoreReader) async throws -> [String: Any] {
        let out = await CoreCall.performRead(op, args, store: reader.store, reader: reader)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(XCTUnwrap(out).utf8)) as? [String: Any], "\(out ?? "nil")")
    }

    func testBloodPressureIsFiledShownReportedAndTakenOut() async throws {
        let reader = StoreReader(store: try await WhoopStore.inMemory(), activeDeviceId: "strap-2", registeredWhoopIds: [])
        let readings: [[String: Any]] = [
            ["id": "a", "takenAt": 1_796_000_000, "day": "2026-11-30", "systolic": 131.0, "diastolic": 84.0],
            ["id": "b", "takenAt": 1_796_100_000, "day": "2026-12-01", "systolic": 121.0, "diastolic": 78.0],
        ]
        let window: [String: Any] = ["readings": readings, "from": "0000-01-01", "to": "9999-12-31"]
        let first = try await call("labs.importBloodPressure", window, reader)
        XCTAssertEqual(first["changed"] as? Bool, true)
        let again = try await call("labs.importBloodPressure", window, reader)
        XCTAssertEqual(again["changed"] as? Bool, false)

        let course = try await call("read.bloodPressure", ["deviceId": "my-whoop"], reader)
        XCTAssertEqual((course["readings"] as? [[String: Any]])?.count, 2)
        XCTAssertEqual(course["ticks"] as? [Int], [60, 80, 100, 120, 140])
        let late = try await call("read.bloodPressure", ["deviceId": "my-whoop", "from": "2026-12-01"], reader)
        XCTAssertEqual((late["readings"] as? [[String: Any]])?.count, 1)

        let removed = try await call("labs.removeBloodPressure", [:], reader)
        XCTAssertEqual(removed["ok"] as? Bool, true)
        let gone = try await call("read.bloodPressure", ["deviceId": "my-whoop"], reader)
        XCTAssertEqual((gone["readings"] as? [[String: Any]])?.count, 0)
    }
}
