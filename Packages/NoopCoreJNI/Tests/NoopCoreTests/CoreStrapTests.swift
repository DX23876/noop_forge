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

    // MARK: - A sync that brought nothing (`SyncProblemText`)

    func testEverySyncProblemHasItsOwnWords() {
        let all: [SyncProblemText.Problem] = [.strapQuiet, .clockAhead, .silentFor(days: 24), .clockLost, .noMeasurements,
                                              .unreadable(lost: false), .unreadable(lost: true)]
        XCTAssertEqual(Set(all.map(SyncProblemText.message)).count, all.count)
        // Charging helps a stopped clock, so only those cases advise it (#1754), and nobody is sent to another app.
        XCTAssertTrue(SyncProblemText.message(.clockLost).contains("100%"))
        XCTAssertFalse(SyncProblemText.message(.noMeasurements).contains("100%"))
        XCTAssertFalse(all.map(SyncProblemText.message).contains { $0.contains("WHOOP") })
    }

    func testAnEmptySyncNamesTheAgeOfTheNewestEntryFirst() {
        let now = 1_787_820_941
        XCTAssertEqual(SyncProblemText.emptySync(newestUnix: 1_785_692_420, now: now, noFlashCursor: true), .silentFor(days: 24))
        XCTAssertEqual(SyncProblemText.emptySync(newestUnix: nil, now: now, noFlashCursor: true), .clockLost)
        XCTAssertEqual(SyncProblemText.emptySync(newestUnix: nil, now: now, noFlashCursor: false), .noMeasurements)
    }

    func testAndroidReadsTheSameSyncWords() async {
        let cases: [(String, SyncProblemText.Problem)] = [
            (#"{"problem":"strapQuiet"}"#, .strapQuiet), (#"{"problem":"clockAhead"}"#, .clockAhead),
            (#"{"problem":"empty","nowSec":1787820941,"newestSec":1785692420,"noFlashCursor":true}"#, .silentFor(days: 24)),
            (#"{"problem":"empty","nowSec":1787820941,"noFlashCursor":true}"#, .clockLost),
            (#"{"problem":"empty","nowSec":1787820941,"noFlashCursor":false}"#, .noMeasurements),
        ]
        for (args, problem) in cases {
            let answer = await CoreCall.run("strap.syncProblem", args)
            XCTAssertEqual(answer, CoreRead.json(["text": SyncProblemText.message(problem)]), args)
        }
        let unknown = await CoreCall.run("strap.syncProblem", #"{"problem":"other"}"#)
        XCTAssertEqual(unknown, "null")
    }
}
