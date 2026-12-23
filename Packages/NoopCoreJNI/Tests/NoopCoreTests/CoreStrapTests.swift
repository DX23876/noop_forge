import XCTest
import StrandCore
@testable import NoopCore

/// `strap.helloRetryDue` and `strap.syncHealth`: Android's handshake retry and Today warning, answered by the
/// shared rules (`HelloRetrySchedule`, `StrapSyncHealth`).
final class CoreStrapTests: XCTestCase {
    func testTheRetryFollowsTheSharedSchedule() async {
        let legacy = await CoreCall.run("strap.helloRetryDue", #"{"retries":0,"nowSec":1800000000}"#)
        let early = await CoreCall.run("strap.helloRetryDue",
                                       #"{"latchedAtSec":1799999000,"retries":0,"nowSec":1800000000}"#)
        let due = await CoreCall.run("strap.helloRetryDue",
                                     #"{"latchedAtSec":1799996400,"retries":0,"nowSec":1800000000}"#)
        XCTAssertEqual([legacy, early, due], ["true", "false", "true"])
    }

    func testNoStrapNeedsNoStoreAndWarnsOfNothing() async {
        let answer = await CoreCall.run("strap.syncHealth", #"{"hasStrap":false,"nowSec":1800000000}"#)
        XCTAssertEqual(answer, "null")
    }

    func testTheWarningWireCarriesSecondsAndNames() {
        let warning = StrapSyncWarningFixture.make()
        XCTAssertEqual(CoreStrap.wire(warning),
                       #"{"cause":"handshakeOff","kind":"noHistory","sinceSec":1799838000,"urgent":true}"#)
    }

    // MARK: - Bluetooth itself in the way

    func testTheRadioCrossesTheBridgeAndAnUnknownWordClaimsNothing() {
        XCTAssertEqual(CoreStrap.linkFacts(["radio": "off"]).radio, .off)
        XCTAssertEqual(CoreStrap.linkFacts(["radio": "notAllowed"]).radio, .notAllowed)
        XCTAssertEqual(CoreStrap.linkFacts(["radio": "blue"]).radio, .unknown)
        XCTAssertEqual(CoreStrap.linkFacts([:]).radio, .unknown)
        XCTAssertEqual(CoreStrap.wire(StrapSyncWarning(kind: .noBluetooth, cause: .bluetoothOff, since: nil, urgent: false)),
                       #"{"cause":"bluetoothOff","kind":"noBluetooth","urgent":false}"#)
    }

    /// Every named cause has a title and a step on every host; the button exists only where a step does.
    func testEveryNamedCauseHasWordsOnEveryHostAndTheOthersHaveNone() throws {
        for host in [StrapRadioText.Host.iPhone, .mac, .android, .androidLocation] {
            XCTAssertNil(StrapRadioText.words(.ready, host: host))
            XCTAssertNil(StrapRadioText.words(.unknown, host: host))
            let off = try XCTUnwrap(StrapRadioText.words(.off, host: host))
            let refused = try XCTUnwrap(StrapRadioText.words(.notAllowed, host: host))
            let missing = try XCTUnwrap(StrapRadioText.words(.unsupported, host: host))
            XCTAssertEqual(Set([off.title, refused.title, missing.title]).count, 3)
            XCTAssertNotNil(off.button)
            XCTAssertNotNil(refused.button)
            XCTAssertNil(missing.button)
        }
    }

    func testAndroidGetsTheWordsOrNothing() async {
        let off = await CoreCall.run("strap.radioText", #"{"radio":"off","host":"android"}"#)
        XCTAssertEqual(off, CoreRead.json(StrapRadioText.words(.off, host: .android)))
        XCTAssertTrue(off?.contains("\"button\"") == true)
        let ready = await CoreCall.run("strap.radioText", #"{"radio":"ready","host":"android"}"#)
        let unknown = await CoreCall.run("strap.radioText", #"{"radio":"blue","host":"android"}"#)
        XCTAssertEqual([ready, unknown], ["null", "null"])
    }
}

private enum StrapSyncWarningFixture {
    static func make() -> StrapSyncWarning {
        StrapSyncWarning(kind: .noHistory, cause: .handshakeOff,
                         since: Date(timeIntervalSince1970: 1_799_838_000), urgent: true)
    }
}
