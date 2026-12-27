import StrandAnalytics
import StrandCore
import StrandTraining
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

    func testAWorkoutRowNamesTheSportOfItsPicture() {
        func row(_ kind: String, _ key: String?) -> String? {
            TodayMessages.momentum(kind: kind, tone: "positive", headline: "Your farthest", detail: "", actionLine: nil, asks: true,
                                   topic: nil, answerKey: key, day: "2026-12-26")?.subject
        }
        XCTAssertEqual(row("workoutMoment", "1766700000:Swimming"), "swimming")
        XCTAssertEqual(row("workoutMoment", "1766700000:Road Cycling"), "cycling")
        XCTAssertNil(row("workoutMoment", nil))
        XCTAssertNil(row("morningTalk", "2026-12-26"))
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
        XCTAssertEqual(cards[0]["action"] as? String, "connectionHelp")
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

    func testDoneForTodayHasALineUnderIt() throws {
        let done = try XCTUnwrap(TodayMessages.advice(state: "done", reason: "planned", headline: "", reasonText: "", coach: nil,
                                                      day: "2026-12-26", saysItAll: false))
        XCTAssertFalse(done.body.isEmpty)
        XCTAssertFalse(done.body.contains(done.title))
    }

    /// The advice was read before the night came in: it never stands beside "last night measured".
    func testNoAdviceWithoutANightBesideAMeasuredNight() throws {
        let read = MorningAdvice.resolve(MorningAdviceInput(charge: nil, night: .missing))
        XCTAssertEqual(read.reason, .noNight)
        XCTAssertNil(TodayMessages.advice(read, coach: nil, basis: nil, day: "2026-12-26", nightMeasured: true))
        XCTAssertNotNil(TodayMessages.advice(read, coach: nil, basis: nil, day: "2026-12-26"))
        let fresh = MorningAdvice.held(MorningAdvice.resolve(MorningAdviceInput(charge: 25, night: .scored)), given: read)
        XCTAssertNotNil(TodayMessages.advice(fresh, coach: nil, basis: nil, day: "2026-12-26", nightMeasured: true))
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

    // MARK: The second review of 2026-12-27

    /// L1: whatever became of the day's advice, "rest and have it checked" speaks.
    func testSafetySpeaksInEveryStateOfTheAdvice() throws {
        // Trained first and felt it then; the night still on its way; no score for the night; a scored morning.
        for (name, input) in [("done", MorningAdviceInput(charge: 80, night: .scored, trainedToday: true, safetyStop: true)),
                              ("waiting", MorningAdviceInput(charge: nil, night: .pending, safetyStop: true)),
                              ("no score", MorningAdviceInput(charge: nil, night: .missing, safetyStop: true)),
                              ("ready", MorningAdviceInput(charge: 80, night: .scored, safetyStop: true))] {
            let item = try XCTUnwrap(TodayMessages.advice(MorningAdvice.resolve(input), coach: nil, basis: nil, day: "2026-12-26"), name)
            XCTAssertEqual(item.kind, "advice.safety", name)
            XCTAssertEqual(item.id, "advice-safety:2026-12-26", name)
            XCTAssertEqual(item.title, String(localized: "Rest today and have it checked"), name)
            XCTAssertTrue(item.body.hasPrefix(String(localized: "A rest day is planned for today. The note below says what happens next.")), name)
            // And nothing beside it says train or move, all day long.
            let walk = try XCTUnwrap(TodayMessages.momentum(kind: "stepGoal", tone: "neutral", headline: "2,000 steps to go", detail: "",
                                                            actionLine: nil, asks: false, topic: nil, day: "2026-12-26"))
            for hour in [7, 16, 23] { XCTAssertEqual(settle([walk, item], now: at(hour)).cards.map(\.kind), ["advice.safety"], name) }
        }
    }

    /// L1: neither the advice nor "Done for today", read before, keeps it back, and a session after it does not end it.
    func testSafetySpeaksAfterTheDayWasRead() throws {
        func safety(_ state: String) throws -> TodayMessages.Item {
            try XCTUnwrap(TodayMessages.advice(state: state, reason: "safety", headline: "Rest today and have it checked", reasonText: "Why.",
                                               coach: nil, day: "2026-12-26", saysItAll: false), state)
        }
        let done = try XCTUnwrap(TodayMessages.advice(state: "done", reason: "lowCharge", headline: "", reasonText: "", coach: nil,
                                                      day: "2026-12-26", saysItAll: false))
        var r = settle([advice], now: at(7))
        TodayMessages.read(r.cards[0], inbox: &r.inbox, state: &r.state, now: at(7, 5))
        r = settle([done], r.inbox, r.state, now: at(12))
        TodayMessages.read(try XCTUnwrap(r.cards.first), inbox: &r.inbox, state: &r.state, now: at(12, 5))
        r = settle([try safety("done")], r.inbox, r.state, now: at(13))
        XCTAssertEqual(r.cards.map(\.kind), ["advice.safety"])
        XCTAssertTrue(try XCTUnwrap(r.cards.first).warning)
        // It was there in the morning, a walk is recorded at noon: the same card stands on.
        let morning = settle([try safety("ready")], now: at(8))
        let noon = settle([try safety("done")], morning.inbox, morning.state, now: at(12))
        XCTAssertEqual(noon.cards.map(\.id), morning.cards.map(\.id))
        XCTAssertEqual(noon.inbox.messages.map(\.over), [nil])
        // Answered: gone from the card, and in the list as something that was.
        let answered = settle([], noon.inbox, noon.state, now: at(14))
        XCTAssertTrue(answered.cards.isEmpty)
        XCTAssertEqual(answered.inbox.messages.map(\.over), [true])
    }

    /// L2: not knowing whether it charges is not "it does not charge".
    func testAnEndedBatteryWarningStaysEndedWhileChargingIsUnknown() {
        for (kind, level, facts) in [(AppMessageKind.batteryCritical, 13, AppMessageFacts(battery: 13, connected: true)),
                                     (.batteryLow, 20, AppMessageFacts(battery: 20, connected: true)),
                                     (.batteryRuntime, 20, AppMessageFacts(battery: 20, hoursLeft: 12, connected: true)),
                                     (.batteryFull, 96, AppMessageFacts(battery: 96, connected: true))] {
            var i = inbox([kind], at: at(20))
            // On the charger, or for a full strap off it for a while.
            i.ask(kind == .batteryFull ? .init(battery: 90, connected: true) : .init(battery: 11, charging: true, connected: true), now: ts(at(20, 5)))
            XCTAssertEqual(i.messages.map(\.over), [true], kind.rawValue)
            i.ask(facts, now: ts(at(20, 30)))
            XCTAssertEqual(i.messages.map(\.over), [true], "\(kind.rawValue) at \(level) %, charging unknown")
        }
        // Off the charger again and still low: that is known, so it speaks again.
        var i = inbox([.batteryCritical], at: at(20))
        i.ask(.init(battery: 11, charging: true, connected: true), now: ts(at(20, 5)))
        i.ask(.init(battery: 13, charging: false, connected: true), now: ts(at(20, 30)))
        XCTAssertEqual(i.messages.map(\.over), [nil])
    }

    /// L4: "won't last the night" looks at the strap as soon as something is known about it.
    func testTheNightWarningEndsWhenTheStrapWasChargedOutOfReach() {
        func after(_ facts: AppMessageFacts) -> Bool? {
            var i = AppMessageInbox()
            i.upsert(kind: .batteryBedtime, id: "battery-bedtime", title: "", body: "", numbers: ["left": 6, "needed": 12], now: ts(at(21)))
            i.ask(facts, now: ts(at(22)))
            return i.messages[0].over
        }
        XCTAssertEqual(after(.init(battery: 80, charging: false, connected: true)), true, "the level alone is enough")
        XCTAssertEqual(after(.init(battery: 80, hoursLeft: 90, connected: true)), true)
        XCTAssertNil(after(.init()), "nothing known changes nothing")
        XCTAssertNil(after(.init(battery: 18, charging: false, connected: true)))
        XCTAssertNil(after(.init(battery: 30, charging: false, hoursLeft: 13, connected: true)), "to 0 %, not to where the strap goes dark")
    }

    /// L3: what was read for yesterday is not said today, and today's own message keeps its time.
    func testYesterdaysAdviceIsNeverSaidUnderTodaysName() async throws {
        let tomorrow = at(7).addingTimeInterval(86_400)
        func look(_ page: String, _ advice: String, waited: Bool, at now: Date, state: String = "done", inbox: String = "",
                  kept: String = "") async throws -> [String: Any] {
            let args: [String: Any] = ["now": now.timeIntervalSince1970, "inbox": inbox, "state": kept, "pictures": [String](),
                                       "found": ["readFor": ["page": page, "advice": advice, "momentum": advice, "waited": waited],
                                                 "advice": ["state": state, "reason": "lowCharge", "headline": "Take it easy today", "reasonText": "Why."],
                                                 "momentum": [["kind": "streak", "tone": "positive", "headline": "A week in a row", "detail": ""]],
                                                 "finishSetup": "2 of 5 done"]]
            let out = await CoreCall.run("messages.today", String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
        }
        func kinds(_ o: [String: Any]) -> [String] { (o["cards"] as? [[String: Any]] ?? []).compactMap { $0["kind"] as? String } }
        func list(_ o: [String: Any]) -> [AppMessage] { AppMessageInbox.decode(o["inbox"] as? String).messages }
        func entries(_ o: [String: Any]) -> [String] { MessageStack.State.decode(o["state"] as? String).entries.keys.sorted() }
        let old = "2026-12-26", new = "2026-12-27"
        // The page itself is yesterday's, and the page is today's but its advice is still being read: no word yet.
        for o in [try await look(old, old, waited: true, at: tomorrow), try await look(new, old, waited: false, at: tomorrow)] {
            XCTAssertEqual(kinds(o), [])
            XCTAssertEqual(list(o), [])
            XCTAssertEqual(entries(o), [])
        }
        // The advice does not come: everything else speaks, yesterday's does not.
        let without = try await look(new, old, waited: true, at: tomorrow)
        XCTAssertEqual(kinds(without), ["hint.finishSetup"])
        XCTAssertFalse(entries(without).contains { $0.hasPrefix("advice") || $0.hasPrefix("momentum") })
        XCTAssertFalse(list(without).contains { $0.kind == .dailyAdvice })
        // Trained in the afternoon: "Done for today" has its whole time.
        let o = try await look(new, new, waited: false, at: at(17).addingTimeInterval(86_400),
                               inbox: without["inbox"] as? String ?? "", kept: without["state"] as? String ?? "")
        XCTAssertTrue(kinds(o).contains("advice.done"))
        XCTAssertTrue(kinds(o).contains("streak"))
        // After midnight the training day is a new one and the evening is not over: it is still said.
        let night = try await look(old, new, waited: false, at: at(1).addingTimeInterval(86_400))
        XCTAssertTrue(entries(night).contains("advice-done:" + old))
    }

    /// L8: while a screen reader reads the card nothing new takes its place but a warning.
    func testAWarningComesForwardUnderAScreenReader() async throws {
        let quiet: (Bool, [[String: Any]]) async throws -> [String] = { reading, strap in
            let now = self.at(9)
            var inbox = self.inbox([.personalBest], at: self.at(8))
            inbox.upsert(kind: .dayStreak, id: "new", title: "New", body: "", now: self.ts(self.at(8, 30)))
            var found: [String: Any] = [:]
            strap.first.map { found["strap"] = $0 }
            let args: [String: Any] = ["now": now.timeIntervalSince1970, "inbox": inbox.encoded(), "state": "", "pictures": [String](),
                                       "found": found, "holding": "personal-best", "quiet": true, "reading": reading]
            let out = await CoreCall.run("messages.today", String(decoding: try JSONSerialization.data(withJSONObject: args), as: UTF8.self))
            let o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
            return (o["cards"] as? [[String: Any]] ?? []).compactMap { $0["kind"] as? String }
        }
        let strap: [String: Any] = ["kind": "noHistory", "cause": "unknown", "urgent": true]
        let read = try await quiet(true, [])
        XCTAssertEqual(read, ["personal-best", "day-streak"], "what is read stays where it is")
        let warned = try await quiet(true, [strap])
        XCTAssertEqual(warned, ["hint.strapSync", "personal-best", "day-streak"])
        let seen = try await quiet(false, [strap])
        XCTAssertEqual(seen, ["hint.strapSync", "day-streak", "personal-best"])
    }

    /// L9: beside its goal a day's water reads as reached only when it is.
    func testWaterJustBelowTheGoalDoesNotReadAsReached() async throws {
        func ask(_ op: String, _ ml: Double, _ goal: Int, _ units: String) async throws -> [String: Any] {
            let out = await CoreCall.run(op, #"{"ml":\#(ml),"goalMl":\#(goal),"units":"\#(units)"}"#)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any])
        }
        func number(_ ml: Double, _ goal: Int, _ units: String) async throws -> Double? { try await ask("water.total", ml, goal, units)["number"] as? Double }
        let below = try await number(3_150, 3_200, "metric"), met = try await number(3_200, 3_200, "metric")
        XCTAssertEqual(below, 3.1)
        XCTAssertEqual(met, 3.2)
        let line = try await ask("water.card", 3_150, 3_200, "metric")["text"] as? String
        XCTAssertEqual(line, WaterText.number(WaterUnits.metric.total(3_100)) + " / " + WaterText.total(3_200, units: .metric))
        let ounces = try await number(3_190, 3_200, "imperial"), all = try await number(3_200, 3_200, "imperial")
        XCTAssertEqual(ounces, 107)
        XCTAssertEqual(all, 108)
    }

    func testAHeadlineIsTheFirstSentence() {
        XCTAssertTrue(TodayStateLineText.parts("Resting while you're ill. Forge keeps today light.") == ("Resting while you're ill", "Forge keeps today light."))
        XCTAssertTrue(TodayStateLineText.parts("Welcome back.") == ("Welcome back", ""))
        XCTAssertEqual(TodayMessages.plain("**Easy today.**\n- Walk\n2. Sleep"), "Easy today. Walk Sleep")
    }
}
