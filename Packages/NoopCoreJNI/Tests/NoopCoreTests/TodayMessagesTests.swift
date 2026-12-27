import StrandAnalytics
import StrandCore
import XCTest
@testable import NoopCore

/// Today's one message card (`TodayMessages`): what stands on it, what goes to the inbox, and what "read" does to both.
final class TodayMessagesTests: XCTestCase {
    private var calendar: Calendar { .current }
    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: hour, minute: minute))!
    }
    private let pictures = MessagePictures.Context(hour: 9, month: 12, region: "DE", sex: nil, available: [])
    private func settle(_ items: [TodayMessages.Item], _ inbox: AppMessageInbox = .init(), _ state: MessageStack.State = .init(),
                        now: Date, holding: String? = nil, facts: AppMessageFacts = .init()) -> TodayMessages.Result {
        TodayMessages.settle(items, inbox: inbox, state: state, now: now, pictures: pictures, holding: holding, facts: facts)
    }
    private func ts(_ date: Date) -> Int { Int(date.timeIntervalSince1970) }
    private func inbox(_ kinds: [AppMessageKind], at: Date) -> AppMessageInbox {
        var i = AppMessageInbox()
        for k in kinds { i.upsert(kind: k, id: k.rawValue, title: k.rawValue, body: "", now: ts(at)) }
        return i
    }
    private var advice: TodayMessages.Item {
        TodayMessages.advice(state: "ready", reason: "lowCharge", headline: "Take it easy today", reasonText: "Your Charge is low.",
                             coach: nil, day: "2026-12-26", saysItAll: false)!
    }

    func testEveryMessageOfTheAppHasItsPlaceOnTheCard() {
        for kind in AppMessageKind.allCases where kind != .dailyAdvice && kind != .todayNote {
            XCTAssertTrue(MessageKinds.isKnown(kind.rawValue), kind.rawValue)
        }
        for kind in MomentumKind.allCases { XCTAssertTrue(MessageKinds.isKnown(kind.rawValue), kind.rawValue) }
        for reason in ["safety", "illness", "strainedRecovery", "lowCharge", "strengthWellAbove", "cardioWellAbove", "bothWellAbove",
                       "planned", "plannedShorter", "behindGoal", "steady", "noNight", "done"] {
            XCTAssertTrue(MessageKinds.isKnown("advice." + reason), reason)
        }
    }

    func testTheAdviceStandsInTheInboxOnceWithoutANumber() {
        let first = settle([advice], now: at(8))
        XCTAssertEqual(first.cards.map(\.title), ["Take it easy today"])
        XCTAssertEqual(first.inbox.messages.map(\.kind), [.dailyAdvice])
        XCTAssertEqual(first.inbox.unreadCount(now: Int(at(8).timeIntervalSince1970)), 0)
        var coach = advice
        coach.body = "The coach says it otherwise."
        let again = settle([coach], first.inbox, first.state, now: at(9))
        XCTAssertEqual(again.inbox.messages.count, 1)
        XCTAssertEqual(again.inbox.messages.first?.body, "The coach says it otherwise.")
    }

    func testReadIsReadEvenWhenTheWordsChange() {
        var r = settle([advice], now: at(8))
        TodayMessages.read(r.cards[0], inbox: &r.inbox, state: &r.state, now: at(8, 5))
        XCTAssertEqual(r.inbox.messages.first?.isRead, true)
        var other = advice
        other.body = "Other words."
        XCTAssertTrue(settle([other], r.inbox, r.state, now: at(10)).cards.isEmpty)
        // "Undo" brings it back.
        TodayMessages.unread(r.cards[0], inbox: &r.inbox, state: &r.state)
        XCTAssertEqual(settle([advice], r.inbox, r.state, now: at(8, 6)).cards.count, 1)
        // Deleted in the inbox is gone for good.
        r.inbox.dismiss("advice:2026-12-26", now: Int(at(9).timeIntervalSince1970))
        XCTAssertTrue(settle([advice], r.inbox, r.state, now: at(10)).cards.isEmpty)
    }

    func testAMessageOfTheInboxStandsOnTheCardAndIsReadInBoth() {
        let morning = settle([advice], now: at(8))
        var inbox = morning.inbox
        inbox.upsert(kind: .personalBest, id: "best", title: "A new best", body: "", now: Int(at(9).timeIntervalSince1970))
        var r = settle([advice], inbox, morning.state, now: at(9, 30))
        XCTAssertEqual(r.cards.first?.id, "best", "the newest is on top, the advice goes by its time")
        TodayMessages.read(r.cards[0], inbox: &r.inbox, state: &r.state, now: at(9, 31))
        XCTAssertEqual(r.inbox.messages.first { $0.id == "best" }?.isRead, true)
        XCTAssertEqual(r.inbox.messages.count, 2, "no note beside a message that stands there already")
        XCTAssertEqual(settle([advice], r.inbox, r.state, now: at(9, 32)).cards.map(\.kind), ["advice.lowCharge"])
    }

    func testAMessageWhoseTimeIsOverWaitsUnreadWithoutANumber() {
        let walk = TodayMessages.momentum(kind: "stepGoal", tone: "neutral", headline: "2,000 steps to go", detail: "", actionLine: nil,
                                          asks: false, topic: nil, day: "2026-12-26")!
        let before = settle([walk], now: at(16))
        XCTAssertEqual(before.cards.count, 1)
        let after = settle([walk], before.inbox, before.state, now: at(20, 30))
        XCTAssertTrue(after.cards.isEmpty)
        XCTAssertEqual(after.inbox.messages.map(\.isRead), [false])
        XCTAssertEqual(after.inbox.unreadCount(now: Int(at(20, 30).timeIntervalSince1970)), 0)
        // Not once a minute again.
        XCTAssertEqual(settle([walk], after.inbox, after.state, now: at(20, 31)).inbox, after.inbox)
    }

    func testAWarningStandsFirstAndSaysSo() {
        let ill = TodayMessages.illness(title: "Your night looks different", signals: ["Skin temperature above your usual"], note: "", day: "2026-12-26")
        let r = settle([advice, ill], now: at(9))
        XCTAssertEqual(r.cards.map(\.warning), [true, false])
        XCTAssertEqual(r.cards.first?.action, .doesntFit)
        XCTAssertEqual(r.cards.first?.position, "Message 1 of 2")
        XCTAssertEqual(r.cards.first?.more, "1 more")
        XCTAssertNil(r.cards.last?.more)
    }

    func testTheTileAndTheCardShareTheFeedWithoutARowInBoth() {
        for kind in MomentumKind.allCases {
            XCTAssertNotEqual(TodayMessages.onCard(momentum: kind.rawValue, tileOnBoard: true), TodayMessages.onTile(momentum: kind.rawValue))
            XCTAssertTrue(TodayMessages.onCard(momentum: kind.rawValue, tileOnBoard: false))
        }
    }

    func testAndroidGetsTheSameCardsThroughTheCore() async throws {
        let args: [String: Any] = ["now": at(9).timeIntervalSince1970, "inbox": "", "state": "", "pictures": [String](),
                                   "found": ["advice": ["state": "ready", "reason": "lowCharge", "headline": "Take it easy today",
                                                        "reasonText": "Your Charge is low."],
                                             "strap": ["kind": "noHistory", "cause": "unknown", "urgent": true]]]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self)
        let out = await CoreCall.run("messages.today", json)
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
        let cards = try XCTUnwrap(o["cards"] as? [[String: Any]])
        XCTAssertEqual(cards.map { $0["kind"] as? String }, ["hint.strapSync", "advice.lowCharge"])
        XCTAssertEqual(cards[0]["action"] as? String, "reconnect")
        let put: [String: Any] = ["now": at(9).timeIntervalSince1970, "inbox": o["inbox"]!, "state": o["state"]!, "card": cards[1]]
        let read = await CoreCall.run("messages.todayRead", String(decoding: try JSONSerialization.data(withJSONObject: put), as: UTF8.self))
        let kept = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(read.utf8)) as? [String: Any])
        let list = AppMessageInbox.decode(kept["inbox"] as? String).messages
        XCTAssertEqual(list.filter(\.isRead).map(\.id), [cards[1]["id"] as? String], "only the card that was put away")
    }

    // MARK: The review of 2026-12-27

    func testTheSafetyAdviceIsAMessageOfItsOwn() throws {
        var morning = settle([advice], now: at(7))
        let safety = try XCTUnwrap(TodayMessages.advice(state: "ready", reason: "safety", headline: "Rest today and have it checked",
                                                        reasonText: "You reported chest pain.", coach: nil, day: "2026-12-26", saysItAll: false))
        // Not read before: the ordinary advice does not stand unread beside it.
        XCTAssertEqual(settle([safety], morning.inbox, morning.state, now: at(12)).inbox.messages.map(\.id), ["advice-safety:2026-12-26"])
        TodayMessages.read(morning.cards[0], inbox: &morning.inbox, state: &morning.state, now: at(7, 5))
        let noon = settle([safety], morning.inbox, morning.state, now: at(12))
        XCTAssertEqual(noon.cards.map(\.id), ["advice-safety:2026-12-26"])
        XCTAssertTrue(noon.cards[0].warning && noon.cards[0].full)
    }

    func testAWarningLivesAsLongAsItsCause() {
        let evening = inbox([.batteryCritical, .batteryStale, .illness], at: at(20))
        let before = settle([], evening, now: at(20, 5), facts: .init(battery: 8, connected: true, illness: true))
        XCTAssertEqual(before.cards.map(\.kind), ["illness", "battery-critical"], "heard again, so no longer silent")
        // Charged and the signals gone: off the card, and in the list as something that was.
        let after = settle([], before.inbox, before.state, now: at(21), facts: .init(battery: 100, connected: true, illness: false))
        XCTAssertTrue(after.cards.isEmpty)
        XCTAssertEqual(after.inbox.messages.count, 3)
        XCTAssertTrue(after.inbox.messages.allSatisfy { !$0.isNew && !$0.isRead })
        XCTAssertEqual(after.inbox.unreadCount(now: ts(at(21))), 0)
        // Said again, it is so again.
        var again = after.inbox
        again.upsert(kind: .batteryCritical, id: "battery-critical", title: "battery-critical", body: "", now: ts(at(22)))
        XCTAssertEqual(settle([], again, after.state, now: at(22), facts: .init(battery: 7, connected: true)).cards.map(\.kind), ["battery-critical"])
        // Nothing known changes nothing.
        var i = evening
        XCTAssertEqual(i.ask(.init(), now: ts(at(20, 5))), [])
        XCTAssertEqual(i, evening)
        XCTAssertEqual(Set(i.ask(.init(charging: true, connected: true), now: ts(at(20, 5)))), [.batteryCritical, .batteryStale])
        XCTAssertEqual(i.ask(.init(charging: true, connected: true), now: ts(at(20, 6))), [], "each is named once")
    }

    func testOneWipedStrapWarningLeavesTheOtherUnread() {
        let strap = TodayMessages.strapWarning(.init(kind: .noHistory, cause: .unknown, since: nil, urgent: true), day: "2026-12-26")
        var r = settle([strap], inbox([.batteryCritical], at: at(8)), now: at(9))
        XCTAssertEqual(r.cards.map(\.kind), ["battery-critical", "hint.strapSync"])
        XCTAssertEqual(r.cards[0].more, "1 more")
        let sync = r.cards[1]
        TodayMessages.read(sync, inbox: &r.inbox, state: &r.state, now: at(9, 1))
        XCTAssertEqual(settle([strap], r.inbox, r.state, now: at(9, 2)).cards.map(\.kind), ["battery-critical"])
        XCTAssertEqual(r.inbox.unreadCount(now: ts(at(9, 2))), 1)
    }

    func testATapOpensThePageAMessageIsAbout() {
        let r = settle([], inbox([.restingHRUp, .personalBest, .goalAchieved, .illness], at: at(9)), now: at(9, 30))
        XCTAssertEqual(r.cards.count, 4)
        for card in r.cards {
            XCTAssertNil(card.inbox, card.kind)
            XCTAssertNotNil(card.page, card.kind)
            XCTAssertEqual(r.inbox.messages.first { $0.id == card.id }?.page, card.page, "the list leads there too")
        }
        // A letter opens as one.
        XCTAssertEqual(settle([], inbox([.morningLetter], at: at(8)), now: at(9)).cards.map(\.inbox), ["morning-letter"])
    }

    func testWhatNobodySaysAnyMoreIsStillInTheInbox() {
        let walk = TodayMessages.momentum(kind: "streak", tone: "positive", headline: "A week in a row", detail: "", actionLine: nil,
                                          asks: false, topic: nil, day: "2026-12-26")!
        let shown = settle([walk], now: at(16))
        XCTAssertEqual(shown.inbox.messages.map(\.isRead), [false])
        XCTAssertEqual(shown.inbox.unreadCount(now: ts(at(16))), 0, "without a number")
        let gone = settle([], shown.inbox, shown.state, now: at(17))
        XCTAssertTrue(gone.cards.isEmpty)
        XCTAssertEqual(gone.inbox.messages.map(\.isRead), [false])
        XCTAssertEqual(gone.inbox.messages.map(\.over), [true])
    }

    func testTheUnfinishedNightKeepsItsButton() throws {
        let night = TodayMessages.state(.init(kind: "state.nightPending", title: "Last night is not finished", body: "Ends at 6:10."), day: "2026-12-26")
        var r = settle([night], now: at(8))
        XCTAssertEqual(r.cards.first?.action, .confirmWake)
        TodayMessages.read(r.cards[0], inbox: &r.inbox, state: &r.state, now: at(8, 1))
        r = settle([night], r.inbox, r.state, now: at(8, 2))
        XCTAssertTrue(r.cards.isEmpty)
        let message = try XCTUnwrap(r.inbox.messages.first)
        XCTAssertTrue(TodayMessages.asksWake(message, now: at(8, 2)), "read, and still asked for")
        XCTAssertFalse(TodayMessages.asksWake(message, now: at(8, 2).addingTimeInterval(86_400)))
        // Answered, or the night is in: nothing left to ask.
        XCTAssertTrue(settle([], r.inbox, r.state, now: at(9)).inbox.messages.isEmpty)
        TodayMessages.wakeConfirmed(inbox: &r.inbox)
        XCTAssertTrue(r.inbox.messages.isEmpty)
    }

    func testAStepOfTheTourCanBeTakenBack() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "TodayMessagesTests.tour"))
        defaults.removePersistentDomain(forName: "TodayMessagesTests.tour")
        HelpTour.start(defaults: defaults)
        let first = try XCTUnwrap(HelpTour.current(coachAvailable: false, defaults: defaults))
        XCTAssertEqual(TodayMessages.tour(first, coachAvailable: false).foot, HelpTour.progress(of: first, coachAvailable: false))
        HelpTour.mark(first, coachAvailable: false, defaults: defaults)
        XCTAssertNotEqual(HelpTour.current(coachAvailable: false, defaults: defaults), first)
        HelpTour.unmark(first, defaults: defaults)
        XCTAssertEqual(HelpTour.current(coachAvailable: false, defaults: defaults), first)
    }

    func testTheCoachsNoteStaysWhenTheDayIsDone() throws {
        let done = try XCTUnwrap(TodayMessages.advice(state: "done", reason: "planned", headline: "", reasonText: "", coach: "**Good run.** Eat well.",
                                                      day: "2026-12-26", saysItAll: false))
        XCTAssertEqual(done.body, "Good run. Eat well.")
    }

    func testAnOldAndroidIsAskedForItsOwnPermission() {
        let w = StrapSyncWarning(kind: .noBluetooth, cause: .bluetoothNotAllowed, since: nil, urgent: true)
        let old = TodayMessages.strapWarning(w, day: "2026-12-26", host: .androidLocation)
        XCTAssertNotEqual(old.title + old.body, { $0.title + $0.body }(TodayMessages.strapWarning(w, day: "2026-12-26", host: .android)))
    }

    func testAndroidAsksTheMessagesWhileTodayIsClosed() async throws {
        func call(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
            let out = await CoreCall.run(op, String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
        }
        let now = at(9).timeIntervalSince1970
        let o = try await call("messages.todayFacts", ["now": now, "inbox": inbox([.batteryLow], at: at(8)).encoded(), "facts": ["battery": 80]])
        XCTAssertEqual(o["ended"] as? [String], ["battery-low"])
        XCTAssertEqual(AppMessageInbox.decode(o["inbox"] as? String).messages.map(\.over), [true])
    }

    func testAHeadlineIsTheFirstSentence() {
        XCTAssertTrue(TodayStateLineText.parts("Resting while you're ill. Forge keeps today light.") == ("Resting while you're ill", "Forge keeps today light."))
        XCTAssertTrue(TodayStateLineText.parts("Welcome back.") == ("Welcome back", ""))
        XCTAssertEqual(TodayMessages.plain("**Easy today.**\n- Walk\n2. Sleep"), "Easy today. Walk Sleep")
    }
}
