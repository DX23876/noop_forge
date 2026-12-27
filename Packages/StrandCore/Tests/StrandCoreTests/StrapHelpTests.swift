import XCTest
@testable import StrandCore
import StrandAnalytics

final class StrapHelpTests: XCTestCase {
    private let now = 1_797_768_000

    private func input(connected: Bool = false, radio: StrapRadioState = .ready, warning: (StrapSyncWarning.Kind, StrapSyncWarning.Cause)? = nil, percent: Double? = nil, charging: Bool = false,
                       refused: Bool = false, pairing: StrapHelp.Pairing? = nil, pairs: Bool = true, limited: Bool = false, hasStrap: Bool = true) -> StrapHelp.Input {
        let facts = StrapLinkFacts(hasStrap: hasStrap, connected: connected, connectedSince: nil, handshakeOff: false, pairingRefused: refused, radio: radio)
        let battery = StrapBatteryStatus.resolve(strapIsActive: hasStrap, link: connected ? .connected : .notConnected, livePercent: connected ? percent : nil, liveReadAt: connected ? now : nil,
                                                 liveCharging: charging, stored: percent.map { .init(percent: $0, readAt: now - 600) }, wristThisLink: nil, now: now, calendar: .current)
        let w = warning.map { StrapSyncWarning(kind: $0.0, cause: $0.1, since: nil, urgent: false) }
        return .init(reading: .init(facts: facts, strap: .init(warning: w, lastContactTs: now - 600, lastHistoryTs: now - 600, lastArrivalTs: now - 600, nowTs: now), battery: battery, night: nil),
                     pairing: pairing, pairs: pairs, host: .iPhone, backgroundLimited: limited)
    }

    func testTheReasonIsTheOneTheAppKnows() {
        XCTAssertNil(StrapHelp.reason(input(connected: true, percent: 60))); XCTAssertNil(StrapHelp.reason(input(hasStrap: false)))
        XCTAssertEqual(StrapHelp.reason(input(radio: .off, warning: (.outOfRange, .unknown), refused: true)), .bluetoothOff, "nothing else can be known without Bluetooth")
        XCTAssertEqual(StrapHelp.reason(input(radio: .notAllowed)), .bluetoothNotAllowed)
        XCTAssertEqual(StrapHelp.reason(input()), .outOfRange, "help is there before a warning is due")
        XCTAssertEqual(StrapHelp.reason(input(percent: 6)), .empty); XCTAssertEqual(StrapHelp.reason(input(warning: (.outOfRange, .unknown), percent: 6)), .empty)
        XCTAssertEqual(StrapHelp.reason(input(refused: true)), .heldElsewhere); XCTAssertEqual(StrapHelp.reason(input(pairing: .lost)), .pairingLost); XCTAssertEqual(StrapHelp.reason(input(refused: true, pairing: .unanswered)), .noAnswer)
        let connected: [(StrapSyncWarning.Cause, StrapHelp.Reason)] = [(.linkDrops, .keepsDropping), (.handshakeOff, .noAnswer), (.clockWrong, .clockWrong), (.locked, .locked), (.unknown, .noHistory), (.pairingRefused, .heldElsewhere)]
        for (cause, reason) in connected { XCTAssertEqual(StrapHelp.reason(input(connected: true, warning: (.noHistory, cause))), reason) }
    }

    func testAPairingUnderWayIsNoFaultYet() throws {
        for connected in [false, true] {
            var i = input(connected: connected, percent: 60, pairing: .running)
            XCTAssertEqual(StrapHelp.reason(i), .pairingNow, "no start given")
            i.pairingSince = now - 20
            let plan = try XCTUnwrap(StrapHelp.plan(i)); XCTAssertEqual(plan.reason, .pairingNow); XCTAssertTrue(plan.items.isEmpty)
            i.pairingSince = now - 90
            XCTAssertNotEqual(StrapHelp.reason(i), .pairingNow)
            if !connected { XCTAssertEqual(StrapHelp.reason(i), .noAnswer) }
        }
        XCTAssertEqual(StrapHelp.reason(input(radio: .off, pairing: .running)), .bluetoothOff)
        XCTAssertEqual(StrapHelp.reason(input(pairing: .lost)), .pairingLost)
    }

    func testStepsFitTheStrapAndThePhone() throws {
        let far = try XCTUnwrap(StrapHelp.plan(input())).items.map(\.step)
        XCTAssertEqual(far.first, .comeClose); XCTAssertFalse(far.contains(.keepAlive)); XCTAssertEqual(far.last, .pairingMode)
        let four = try XCTUnwrap(StrapHelp.plan(input(pairs: false, limited: true))).items.map(\.step)
        XCTAssertFalse(four.contains(.pairingMode)); XCTAssertFalse(four.contains(.forgetOnPhone)); XCTAssertTrue(four.contains(.keepAlive))
        func restart(_ pairs: Bool) -> Bool { StrapHelp.plan(input(connected: true, warning: (.noHistory, .unknown), pairs: pairs))!.items.contains { $0.step == .restartStrap } }
        XCTAssertTrue(restart(true)); XCTAssertFalse(restart(false), "a 4.0 does not react to it")
        XCTAssertEqual(StrapHelp.plan(input(radio: .off))?.items.map(\.step), [.turnOnBluetooth])
        for r in StrapHelp.Reason.allCases { let s = StrapHelp.steps(r, input(connected: true, limited: true)); XCTAssertEqual(Set(s).count, s.count, r.rawValue); XCTAssertEqual(s.isEmpty, r == .bluetoothUnsupported || r == .pairingNow) }
    }

    func testWhatTheAppSeesCannotBeTicked() throws {
        let drops = try XCTUnwrap(StrapHelp.plan(input(connected: true, warning: (.noHistory, .linkDrops), percent: 80), ticked: [.comeClose]))
        XCTAssertEqual(drops.items.first { $0.step == .charge }, .init(step: .charge, done: true, seen: true, action: nil)); XCTAssertEqual(drops.next, .closeOtherApps)
        let low = try XCTUnwrap(StrapHelp.plan(input(connected: true, warning: (.noHistory, .linkDrops), percent: 5), ticked: [.comeClose, .charge]))
        XCTAssertEqual(low.next, .charge, "the strap says otherwise")
        let away = try XCTUnwrap(StrapHelp.plan(input(percent: 80), ticked: [.closeOtherApps]))
        XCTAssertEqual(away.items.first { $0.step == .charge }?.seen, false, "an old level proves nothing"); XCTAssertEqual(away.next, .comeClose)
        let all = try XCTUnwrap(StrapHelp.plan(input(refused: true), ticked: Set(StrapHelp.Step.allCases))); XCTAssertNil(all.next)
    }

    func testTicksBelongToOneReasonAndADay() throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "strapHelp")); d.removePersistentDomain(forName: "strapHelp")
        let t = Date(timeIntervalSince1970: Double(now))
        StrapHelpProgress.tick(.restartPhone, true, reason: .outOfRange, now: t, defaults: d); StrapHelpProgress.tick(.closeOtherApps, true, reason: .outOfRange, now: t.addingTimeInterval(3_600), defaults: d)
        XCTAssertEqual(StrapHelpProgress.ticked(.outOfRange, now: t.addingTimeInterval(3_600), defaults: d), [.restartPhone, .closeOtherApps])
        XCTAssertEqual(StrapHelpProgress.ticked(.outOfRange, now: t.addingTimeInterval(24.5 * 3_600), defaults: d), [.closeOtherApps]); XCTAssertEqual(StrapHelpProgress.ticked(.empty, now: t, defaults: d), [])
        StrapHelpProgress.tick(.restartPhone, false, reason: .outOfRange, now: t, defaults: d); XCTAssertFalse(StrapHelpProgress.ticked(.outOfRange, now: t, defaults: d).contains(.restartPhone))
    }

    func testWhatTheConnectionSawOfThePairing() {
        func state(_ s: StrapHelp.PairingSeen) -> StrapHelp.Pairing? { StrapHelp.pairing(s)?.state }
        XCTAssertNil(state(.init(pairs: false, connected: false, bonded: false, removed: true, paused: .refused)), "a 4.0 never pairs")
        XCTAssertNil(state(.init(pairs: true, connected: true, bonded: true, paused: .refused, askedAt: now)), "paired over this link")
        XCTAssertNil(state(.init(pairs: true, connected: false, bonded: false)))
        XCTAssertEqual(state(.init(pairs: true, connected: false, bonded: false, removed: true, paused: .refused)), .lost)
        XCTAssertEqual(state(.init(pairs: true, connected: false, bonded: false, paused: .unanswered)), .unanswered)
        let running = StrapHelp.pairing(.init(pairs: true, connected: true, bonded: false, paused: .refused, askedAt: now))
        XCTAssertEqual(running?.state, .running); XCTAssertEqual(running?.since, now)
        XCTAssertNil(state(.init(pairs: true, connected: true, bonded: false)), "connected and nothing asked: no word about pairing")
    }

    func testEveryStepHasWords() {
        for r in StrapHelp.Reason.allCases { XCTAssertEqual(StrapHelpText.reason(r) == nil, r.rawValue.hasPrefix("bluetooth")) }
        for s in StrapHelp.Step.allCases {
            XCTAssertEqual(StrapHelpText.title(s) == nil, [.allowBluetooth, .turnOnBluetooth].contains(s))
            for h in [StrapHelp.Host.iPhone, .mac, .android] { XCTAssertEqual(StrapHelpText.detail(s, host: h) == nil, StrapHelpText.title(s) == nil) }
        }
    }
}
