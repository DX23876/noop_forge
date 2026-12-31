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

    // MARK: - Strap Health

    func testStrapHealthNeedsAStore() async throws {
        // The session is one per process, and another suite may have opened its store already.
        try XCTSkipIf(ShadowSession.reader != nil, "a session is open in this process")
        let answer = await CoreCall.run("strap.health", #"{"hasStrap":true,"nowSec":1800000000}"#)
        XCTAssertEqual(answer, "null")
    }

    /// The names the Android page reads by: every action, tone and night state it draws, and a headline for each finding.
    func testEveryStateOfStrapHealthHasWordsAndAtMostOneStep() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for kind in [nil, "well", "noPulse", "outOfRange", "apart", "bluetoothOff", "catchingUp", "justBack"] {
            let page = StrapHealthText.page(StrapHealthDemo.reading(kind: kind, now: now), now: now)
            XCTAssertFalse(page.headline.isEmpty)
            XCTAssertFalse(page.detail.isEmpty)
            XCTAssertEqual(Set(page.rows.map(\.id)).count, page.rows.count)
            let json = CoreRead.json(page)
            XCTAssertTrue(json.contains("\"headline\""), json)
        }
        let thin = StrapHealthText.page(StrapHealthDemo.reading(kind: "noPulse", now: now), now: now)
        let night = try XCTUnwrap(thin.night)
        // One fact, one answer: without a strap Strap Health says what the Strap page says.
        XCTAssertFalse(StrapHealthDemo.reading(kind: StrapHealthDemo.kind(nil, connected: false), now: now).facts.connected)
        XCTAssertTrue(StrapHealthDemo.reading(kind: StrapHealthDemo.kind(nil, connected: true), now: now).facts.connected)
        // Live and the Strap page take the link from the same state.
        for kind in ["well", "noPulse", "outOfRange", "apart", "bluetoothOff", "catchingUp", "justBack"] {
            XCTAssertEqual(StrapHealthDemo.link(kind).connected, StrapHealthDemo.reading(kind: kind, now: now).facts.connected, kind)
        }
        XCTAssertFalse(StrapHealthDemo.link("noPulse").pulse)
        // A night that arrived whole is over before the last contact, whatever the clock says.
        for hour in 0..<24 {
            let moment = now.addingTimeInterval(TimeInterval(hour * 3_600))
            let reading = StrapHealthDemo.reading(kind: "well", now: moment)
            XCTAssertLessThanOrEqual(try XCTUnwrap(reading.night).end, try XCTUnwrap(reading.strap.lastContactTs))
        }
        XCTAssertEqual(night.parts.map(\.share).reduce(0, +), 1, accuracy: 0.001)
        XCTAssertEqual(Set(night.parts.map(\.state)), Set(night.keys.map(\.state)))
        XCTAssertEqual(thin.tone, .attention)
        // Word and colour of one line speak of the same thing: "On wrist" stood there in the red of a poor night.
        let contact = try XCTUnwrap(thin.rows.first { $0.id == "contact" })
        XCTAssertNotEqual(contact.value, String(localized: "On wrist"))
        XCTAssertNotEqual(contact.tone, .good)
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

    func testTheSignalIsResolvedAndWordedInTheCore() async {
        let good = await CoreCall.run("strap.signal", #"{"connected":true,"trusted":true,"fullyPaired":true,"hasPulse":true}"#)
        XCTAssertEqual(good, CoreRead.json(StrapReadingText.words(.good)))
        let off = await CoreCall.run("strap.signal", #"{"connected":true,"trusted":true,"fullyPaired":true,"worn":false}"#)
        XCTAssertEqual(off, CoreRead.json(StrapReadingText.words(.offWrist)))
        let looking = await CoreCall.run("strap.signal", #"{"connected":false,"searching":true}"#)
        XCTAssertEqual(looking, CoreRead.json(StrapReadingText.words(.searching)))
        // Whenever something is missing there is a step that helps, and only then.
        for signal in StrapReadingState.allCases {
            XCTAssertEqual(StrapReadingText.words(signal).detail == nil, signal == .good)
        }
    }

    func testTheLinkIsResolvedAndWordedInTheCore() async {
        let full = await CoreCall.run("strap.link", #"{"connected":true,"trusted":true,"fullyPaired":true}"#)
        XCTAssertEqual(full, CoreRead.json(StrapReadingText.link(.connected)))
        let away = await CoreCall.run("strap.link", #"{"connected":false,"known":true}"#)
        XCTAssertEqual(away, CoreRead.json(StrapReadingText.link(.notConnected, known: true)))
        // The link and the reading say the same words for the same state, and a strap that is not paired in full is never
        // simply "Connected": the features that need the pairing are named instead (#1635).
        XCTAssertEqual(StrapReadingText.link(.notConnected).title, StrapReadingText.words(.notConnected).title)
        XCTAssertEqual(StrapReadingText.link(.searching).title, StrapReadingText.words(.searching).title)
        XCTAssertEqual(StrapReadingText.link(.connecting).title, StrapReadingText.words(.connecting).title)
        let partly = StrapReadingText.link(.partlyPaired)
        XCTAssertNotEqual(partly.title, StrapReadingText.link(.connected).title)
        for lost in ["Motion", "alarms", "sync", "pulse alone"] { XCTAssertTrue(partly.detail.contains(lost), lost) }
        XCTAssertEqual(Set(StrapLinkState.allCases.map { StrapReadingText.link($0).title }).count, StrapLinkState.allCases.count)
    }

    func testAndroidGetsTheWordsOrNothing() async {
        let off = await CoreCall.run("strap.radioText", #"{"radio":"off","host":"android"}"#)
        XCTAssertEqual(off, CoreRead.json(StrapRadioText.words(.off, host: .android)))
        XCTAssertTrue(off.contains("\"button\""))
        let ready = await CoreCall.run("strap.radioText", #"{"radio":"ready","host":"android"}"#)
        let unknown = await CoreCall.run("strap.radioText", #"{"radio":"blue","host":"android"}"#)
        XCTAssertEqual([ready, unknown], ["null", "null"])
    }

    // MARK: - A longer backlog (`HistoryCatchUp`)

    /// One download as Android reports it: the state goes back and forth as text, a lost link in between.
    func testAndroidDrivesTheCatchUpOverTheBridge() async throws {
        var state: String?
        func step(_ event: String, _ more: [String: Any] = [:], at now: Double) async throws -> SyncProgressWords? {
            var args: [String: Any] = ["event": event, "now": now, "strap": "AA:BB", "whoop5": true]
            state.map { args["state"] = $0 }
            args.merge(more) { $1 }
            let json = String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self)
            let answer = try JSONDecoder().decode(CoreStrap.CatchUpStep.self,
                                                  from: Data(await CoreCall.run("strap.catchUp", json).utf8))
            state = answer.state
            return answer.progress
        }
        let t = 1_790_000_000.0
        var words = try await step("began", at: t)
        XCTAssertNil(words, "nothing is known yet")
        words = try await step("range", ["acked": 100, "behind": 2_400, "capacity": 131_072], at: t + 1)
        XCTAssertEqual(words?.percent, 0)
        words = try await step("chunk", ["token": 1_060, "newest": 1_789_978_000], at: t + 9)
        XCTAssertEqual(words?.percent, 40)
        XCTAssertNotNil(words?.reached)
        XCTAssertNil(words?.remaining)
        XCTAssertEqual(words?.detail, words?.reached)
        words = try await step("chunk", ["token": 0xFFFF_FFFF], at: t + 10)
        XCTAssertEqual(words?.percent, 40)
        words = try await step("linkLost", at: t + 11)
        XCTAssertNil(words)
        words = try await step("began", at: t + 60)
        XCTAssertEqual(words?.percent, 40)
        words = try await step("ended", ["end": "broken", "rows": 0], at: t + 70)
        XCTAssertNil(words)
        let unknown = await CoreCall.run("strap.catchUp", #"{"event":"other"}"#)
        XCTAssertTrue(unknown.contains("error"))
        let demo = try await step("demo", at: t)
        XCTAssertEqual(demo?.percent, 40)
        XCTAssertNotNil(demo?.remaining)
    }

    // MARK: - The strap's clock (`StrapClockExchange`)

    /// One connect as Android drives it: the exchange goes back and forth as text, and only text.
    func testAndroidDrivesTheClockExchangeOverTheBridge() async throws {
        var exchange: String?
        func step(_ event: String, _ more: [String: Any] = [:], at now: Double) async throws -> CoreStrap.ClockStep {
            var args: [String: Any] = ["event": event, "now": now]
            exchange.map { args["exchange"] = $0 }
            args.merge(more) { $1 }
            let json = String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self)
            let answer = try JSONDecoder().decode(CoreStrap.ClockStep.self,
                                                  from: Data(await CoreCall.run("strap.clock", json).utf8))
            exchange = answer.exchange
            return answer
        }
        let t = 1_790_000_000.0
        var answer = try await step("begin", ["leadIn": [35]], at: t)
        XCTAssertEqual(answer.output.writes.map(\.command), [35])
        XCTAssertEqual(answer.wakeAt, t + 0.5)
        answer = try await step("tick", at: t + 0.5)
        XCTAssertEqual(answer.output.writes.first?.payload.count, 8)
        XCTAssertEqual(answer.output.writes.first?.confirmed, true)
        answer = try await step("reply", ["command": 10, "number": 2], at: t + 0.6)
        answer = try await step("due", at: t + 0.6)
        XCTAssertEqual(answer.gate, .wait)
        answer = try await step("reply", ["command": 10, "number": 3], at: t + 0.7)
        answer = try await step("reply", ["command": 11, "number": 4, "clock": 1_790_000_000], at: t + 0.8)
        XCTAssertTrue(answer.output.ended)
        XCTAssertEqual(answer.output.correlation?.device, 1_790_000_000)
        XCTAssertEqual(answer.standing, .good)
        answer = try await step("due", at: t + 3)
        XCTAssertEqual(answer.gate, .go)
        XCTAssertEqual(CoreStrap.linkFacts(["clock": answer.verdict]).clock,
                       StrapClockVerdict(standing: .good, evidence: .readBack, observedAt: 1_790_000_000, strapTime: 1_790_000_000))
        XCTAssertEqual(CoreStrap.linkFacts([:]).clock, .unchecked)
        let unknown = await CoreCall.run("strap.clock", #"{"event":"other"}"#)
        XCTAssertTrue(unknown.contains("error"))
    }

    func testTheClockWarningBringsItsWords() {
        let wire = CoreStrap.wire(StrapSyncWarning(kind: .noHistory, cause: .clockWrong, since: nil, urgent: false))
        XCTAssertTrue(wire.contains(#""cause":"clockWrong""#))
        XCTAssertTrue(wire.contains(#""title":"#) && wire.contains("100%"))
    }

    func testTheEarlierLinksCrossTheBridgeAndTheirWarningBringsItsWords() {
        let links = CoreStrap.linkFacts(["earlierLinks": [[100, 160], [200], [300, 310]]]).earlierLinks
        XCTAssertEqual(links.map { $0.end.timeIntervalSince($0.start) }, [60, 10])
        let wire = CoreStrap.wire(StrapSyncWarning(kind: .noHistory, cause: .linkDrops, since: nil, urgent: false))
        XCTAssertTrue(wire.contains(#""title":"#) && wire.contains(#""detail":"#), wire)
    }

    // MARK: - A sync that brought nothing (`SyncProblemText`)

    func testEverySyncProblemHasItsOwnWords() {
        let all: [SyncProblemText.Problem] = [.strapQuiet, .clockAhead, .silentFor(days: 24), .clockLost, .clockWrong, .noMeasurements,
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
            (#"{"problem":"notStored"}"#, .notStored),
            (#"{"problem":"empty","nowSec":1787820941,"newestSec":1785692420,"noFlashCursor":true}"#, .silentFor(days: 24)),
            (#"{"problem":"empty","nowSec":1787820941,"noFlashCursor":true}"#, .clockLost),
            (#"{"problem":"empty","nowSec":1787820941,"noFlashCursor":false}"#, .noMeasurements),
            (#"{"problem":"empty","nowSec":1787820941,"newestSec":1785692420,"noFlashCursor":true,"clock":"wrong"}"#, .clockWrong),
            (#"{"problem":"empty","nowSec":1787820941,"noFlashCursor":true,"clock":"good"}"#, .noMeasurements),
        ]
        for (args, problem) in cases {
            let answer = await CoreCall.run("strap.syncProblem", args)
            XCTAssertEqual(answer, CoreRead.json(["text": SyncProblemText.message(problem)]), args)
        }
        let unknown = await CoreCall.run("strap.syncProblem", #"{"problem":"other"}"#)
        XCTAssertEqual(unknown, "null")
    }
}

private enum StrapSyncWarningFixture {
    static func make() -> StrapSyncWarning {
        StrapSyncWarning(kind: .noHistory, cause: .handshakeOff,
                         since: Date(timeIntervalSince1970: 1_799_838_000), urgent: true)
    }
}
