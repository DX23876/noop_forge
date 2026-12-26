import XCTest
import StrandCore
@testable import NoopCore

final class CoreFinishSetupTests: XCTestCase {
    func testThePageAndItsActionsForAndroid() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CoreFinishSetupTests"))
        defaults.removePersistentDomain(forName: "CoreFinishSetupTests")
        func page() throws -> [String: Any] {
            let json = CoreFinishSetup.run("setup.finish", ["offered": ["backup", "alarm", "nonsense"], "done": ["alarm"]], defaults)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(XCTUnwrap(json).utf8)) as? [String: Any])
        }
        // Not started: an app that was set up before.
        XCTAssertEqual((try page()["rows"] as? [Any])?.count, 0)
        XCTAssertEqual(try page()["progress"] as? String, "")
        _ = CoreFinishSetup.run("setup.finishStart", [:], defaults)
        XCTAssertEqual(try page()["progress"] as? String, "1 of 2 done")
        let rows = try XCTUnwrap(try page()["rows"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["target"] as? String }, ["backupSync", "alarms"])
        XCTAssertEqual(rows.map { $0["asks"] as? Bool }, [true, false])
        _ = CoreFinishSetup.run("setup.finishDecline", ["id": "backup"], defaults)
        XCTAssertEqual(try page()["progress"] as? String, "")
        _ = CoreFinishSetup.run("setup.finishUndo", ["id": "backup"], defaults)
        XCTAssertEqual(try page()["progress"] as? String, "1 of 2 done")
    }

    func testEveryPointLeadsToATarget() {
        XCTAssertEqual(Set(FinishSetup.Item.allCases.map(FinishSetupList.target)).count, FinishSetup.Item.allCases.count)
    }

    func testAMovedNoteIsTakenOnce() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CoreMovedTests"))
        defaults.removePersistentDomain(forName: "CoreMovedTests")
        _ = CoreFinishSetup.run("moved.begin", ["usedBefore": true], defaults)
        XCTAssertNotEqual(CoreFinishSetup.run("moved.take", ["place": "health"], defaults), #"{"text":""}"#)
        XCTAssertEqual(CoreFinishSetup.run("moved.take", ["place": "health"], defaults), #"{"text":""}"#)
    }
}
