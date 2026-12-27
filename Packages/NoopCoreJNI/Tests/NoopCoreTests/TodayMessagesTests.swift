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
                        now: Date, holding: String? = nil) -> TodayMessages.Result {
        TodayMessages.settle(items, inbox: inbox, state: state, now: now, pictures: pictures, holding: holding)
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
        XCTAssertEqual(AppMessageInbox.decode(kept["inbox"] as? String).messages.first?.isRead, true)
    }

    func testAHeadlineIsTheFirstSentence() {
        XCTAssertTrue(TodayStateLineText.parts("Resting while you're ill. Forge keeps today light.") == ("Resting while you're ill", "Forge keeps today light."))
        XCTAssertTrue(TodayStateLineText.parts("Welcome back.") == ("Welcome back", ""))
        XCTAssertEqual(TodayMessages.plain("**Easy today.**\n- Walk\n2. Sleep"), "Easy today. Walk Sleep")
    }
}
