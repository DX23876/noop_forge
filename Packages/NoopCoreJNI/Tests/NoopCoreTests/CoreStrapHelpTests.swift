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
            return try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        }
        let off = try await call("strap.help", ["radio": "off"])
        let step = try XCTUnwrap((off?["steps"] as? [[String: Any]])?.first)
        XCTAssertEqual(off?["text"] as? String, "Bluetooth is off"); XCTAssertEqual(step["title"] as? String, "Turn on Bluetooth"); XCTAssertEqual(step["action"] as? String, "bluetooth")
        let held = try await call("strap.help", ["radio": "ready", "pairingRefused": true])
        XCTAssertEqual(held?["reason"] as? String, "heldElsewhere"); XCTAssertEqual(held?["next"] as? String, "closeOtherApps")
        let ticked = try await call("strap.helpTick", ["radio": "ready", "pairingRefused": true, "step": "closeOtherApps"])
        XCTAssertEqual(ticked?["next"] as? String, "forgetOnPhone")
        let bad = try await call("strap.helpTick", ["pairingRefused": true, "step": "x"]); XCTAssertEqual(bad?["error"] as? String, "args")
        let none = try await call("strap.help", ["hasStrap": false])
        XCTAssertNil(none?["reason"]); XCTAssertEqual(none?["text"] as? String, "No strap in use"); XCTAssertEqual((none?["steps"] as? [Any])?.count, 0)
        // What the connection code saw is judged here, not in Kotlin.
        let lost = try await call("strap.help", ["radio": "ready", "pairingRefused": true, "paused": "lost"])
        XCTAssertEqual(lost?["reason"] as? String, "pairingLost")
        let asked = try await call("strap.help", ["connected": true, "askedAt": 1_797_767_990])
        XCTAssertEqual(asked?["reason"] as? String, "pairingNow"); XCTAssertNil(asked?["report"])
    }

    /// Each state a photograph needs, and a page that never shows an empty line.
    func testTheDemoShowsEveryState() async throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "coreStrapHelpDemo")); d.removePersistentDomain(forName: "coreStrapHelpDemo")
        let now = Date(timeIntervalSince1970: 1_797_768_000)
        let expected = ["well": nil, "apart": "outOfRange", "outOfRange": "outOfRange", "bluetoothOff": "bluetoothOff", "held": "heldElsewhere",
                        "forgotten": "pairingLost", "silent": "noAnswer", "pairing": "pairingNow", "empty": "empty", "drops": "keepsDropping",
                        "noHistory": "noHistory", "clock": "clockWrong", "locked": "locked"] as [String: String?]
        for (kind, reason) in expected {
            for host in [StrapHelp.Host.iPhone, .mac, .android, .androidLocation] {
                let page = StrapHelpPage.read(StrapHealthDemo.help(kind: kind, now: now, host: host), now: now, defaults: d)
                XCTAssertEqual(page.reason, reason, kind)
                XCTAssertFalse(page.text.isEmpty, kind)
                XCTAssertTrue(page.steps.allSatisfy { !$0.title.isEmpty && !$0.detail.isEmpty && ($0.action == nil) == ($0.button == nil) }, kind)
                XCTAssertEqual(page.report == nil, page.steps.isEmpty, kind)
            }
        }
    }

    func testAllTickedSaysWhatToSend() throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "coreStrapHelpAll")); d.removePersistentDomain(forName: "coreStrapHelpAll")
        let now = Date(timeIntervalSince1970: 1_797_768_000), input = StrapHealthDemo.help(kind: "held", now: now, host: .android)
        for step in StrapHelpPage.read(input, now: now, defaults: d).steps { StrapHelpPage.tick(step.step, true, input, now: now, defaults: d) }
        let page = StrapHelpPage.read(input, now: now, defaults: d)
        XCTAssertNil(page.next); XCTAssertNotNil(page.nothingHelped); XCTAssertEqual(page.progress, "5 of 5 done")
        XCTAssertFalse(StrapHelpPage.tick("comeClose", true, StrapHealthDemo.help(kind: "well", now: now, host: .android), now: now, defaults: d))
    }
}
