import XCTest
@testable import NoopCore
import StrandCore
import WhoopStore

final class CoreStrapHelpTests: XCTestCase {
    func testTheSteps() async throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "coreStrapHelp")); d.removePersistentDomain(forName: "coreStrapHelp")
        let store = try await WhoopStore.inMemory(), reader = StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"])
        let now = Date(timeIntervalSince1970: 1_797_768_000)
        func call(_ op: String, _ extra: [String: Any]) async throws -> [String: Any]? {
            let args = ["hasStrap": true, "strapIsActive": true, "pairs": true, "host": "android"].merging(extra) { $1 }
            let text = await CoreStrap.help(op, args, reader: reader, now: now, defaults: d)
            return text == "null" ? nil : try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        }
        let off = try await call("strap.help", ["radio": "off"])
        let step = try XCTUnwrap((off?["steps"] as? [[String: Any]])?.first)
        XCTAssertEqual(off?["text"] as? String, "Bluetooth is off"); XCTAssertEqual(step["title"] as? String, "Turn on Bluetooth"); XCTAssertEqual(step["action"] as? String, "bluetooth")
        let held = try await call("strap.help", ["radio": "ready", "pairingRefused": true])
        XCTAssertEqual(held?["reason"] as? String, "heldElsewhere"); XCTAssertEqual(held?["next"] as? String, "closeOtherApps")
        let ticked = try await call("strap.helpTick", ["radio": "ready", "pairingRefused": true, "step": "closeOtherApps"])
        XCTAssertEqual(ticked?["next"] as? String, "forgetOnPhone")
        let bad = try await call("strap.helpTick", ["pairingRefused": true, "step": "x"]); XCTAssertEqual(bad?["error"] as? String, "args")
        let none = try await call("strap.help", ["hasStrap": false]); XCTAssertNil(none)
    }
}
