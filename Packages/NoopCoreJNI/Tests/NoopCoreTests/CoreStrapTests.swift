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
}

private enum StrapSyncWarningFixture {
    static func make() -> StrapSyncWarning {
        StrapSyncWarning(kind: .noHistory, cause: .handshakeOff,
                         since: Date(timeIntervalSince1970: 1_799_838_000), urgent: true)
    }
}
