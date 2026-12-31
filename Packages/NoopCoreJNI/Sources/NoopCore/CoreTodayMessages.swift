import Foundation
import StrandAnalytics
import StrandCore

/// Today's one message card for Android (`TodayMessages`, the rules and words the iPhone's card reads directly). Kotlin
/// hands in what the phone found, the inbox and the card's state as it keeps them, and stores what comes back:
/// `messages.today` the cards, `messages.todayRead` and `messages.todayUnread` a card put away and taken back,
/// `messages.todayFacts` a cause that is gone while Today is closed.
enum CoreTodayMessages {
    /// What the phone found, each in the shape the op that found it answered.
    struct Found: Decodable {
        struct Advice: Decodable {
            var state: String, reason: String, headline: String, reasonText: String
            /// The coach's own words for this advice.
            var coach: String?
            var ateTooLittle: Bool?
            /// The nights it stands on (`basisLine` of `today.snapshot`).
            var basis: String?
            /// The page holds last night's own Recovery (`TodayScores.ownCharge`).
            var nightMeasured: Bool?
        }
        struct Illness: Decodable { var title: String, signals: [String], note: String }
        struct Momentum: Decodable {
            var kind: String, tone: String, headline: String, detail: String, actionLine: String?
            var asks: Bool?, topic: String?, answerKey: String?
        }
        struct Strap: Decodable { var kind: String, cause: String, sinceSec: Double?, urgent: Bool? }

        /// The days the page, the advice and Momentum were read for.
        var readFor: TodayMessages.ReadFor?
        var advice: Advice?
        var illness: Illness?
        var strap: Strap?
        var states: [TodayStateLineText.Message]?
        var momentum: [Momentum]?
        /// The Momentum tile stands on the board and carries its rows itself.
        var momentumOnBoard: Bool?
        /// The step the tour is at, and whether the coach has one in it.
        var tour: String?, tourCoach: Bool?
        /// "android", or "androidLocation" before Android 12, whose Bluetooth hangs on another permission.
        var host: String?
        /// What the strap and the body say at this moment.
        var facts: AppMessageFacts?
        /// The first-week line and the line of the strap's first download, as `today.firstWeek` and `today.firstSync` word them.
        var firstWeek: String?, firstWeekRecap: Bool?, firstSync: String?
        /// Up to when that download has arrived, and whether it is one after the first week.
        var firstSyncMore: String?, firstSyncLater: Bool?
        var weighIn: Bool?
        struct Proposal: Decodable { var id: String, sport: String }
        var proposal: Proposal?
        /// The two lines of a trip's plan for today.
        struct JetLag: Decodable { var line: String, today: String }
        var jetLag: JetLag?
        /// "2 of 5 done", while something is open.
        var finishSetup: String?
        struct Note: Decodable { var id: String, title: String, body: String }
        var olderRecords: [Note]?
        var whatsNew: [Note]?
    }

    static func items(_ f: Found, now: Date) -> [TodayMessages.Item] {
        let day = LogicalDay.key(now)
        /// Each part under the day it was read for.
        func of(_ read: String?) -> String { f.readFor == nil ? day : TodayMessages.day(read: read, now: now) }
        let pageDay = of(f.readFor?.page), adviceDay = of(f.readFor?.advice), feedDay = of(f.readFor?.momentum)
        var out: [TodayMessages.Item] = []
        if let i = f.illness { out.append(TodayMessages.illness(title: i.title, signals: i.signals, note: i.note, day: day)) }
        if let s = f.strap, let kind = StrapSyncWarning.Kind(rawValue: s.kind), let cause = StrapSyncWarning.Cause(rawValue: s.cause) {
            out.append(TodayMessages.strapWarning(StrapSyncWarning(kind: kind, cause: cause, since: s.sinceSec.map(Date.init(timeIntervalSince1970:)),
                                                                   urgent: s.urgent ?? false), day: day,
                                                  host: f.host.flatMap(StrapRadioText.Host.init(rawValue:)) ?? .current))
        }
        out += (f.states ?? []).map { TodayMessages.state($0, day: pageDay) }
        if let a = f.advice {
            TodayMessages.advice(state: a.state, reason: a.reason, headline: a.headline, reasonText: a.reasonText, coach: a.coach,
                                 day: adviceDay, saysItAll: a.reason == AdviceReason.steady.rawValue && a.state == AdviceState.ready.rawValue,
                                 nightMeasured: a.nightMeasured ?? false,
                                 notes: (a.ateTooLittle == true ? [TrainingGuidanceText.ateTooLittle] : [])
                                     + [a.basis].compactMap { $0 }).map { out.append($0) }
        }
        out += (f.momentum ?? []).filter { TodayMessages.onCard(momentum: $0.kind, tileOnBoard: f.momentumOnBoard ?? false) }
            .compactMap { TodayMessages.momentum(kind: $0.kind, tone: $0.tone, headline: $0.headline, detail: $0.detail,
                                                 actionLine: $0.actionLine, asks: $0.asks ?? false, topic: $0.topic,
                                                 answerKey: $0.answerKey, day: feedDay) }
        f.proposal.map { out.append(TodayMessages.proposal(id: $0.id, sport: $0.sport)) }
        if f.weighIn == true { out.append(TodayMessages.weighIn(day: day)) }
        TodayMessages.moved().map { out.append($0) }
        f.tour.flatMap(HelpTopic.init(rawValue:)).map { out.append(TodayMessages.tour($0, coachAvailable: f.tourCoach ?? false)) }
        out += (f.olderRecords ?? []).map { TodayMessages.olderRecords(id: $0.id, title: $0.title, detail: $0.body) }
        f.firstSync.map { out.append(TodayMessages.firstSync($0, more: f.firstSyncMore, later: f.firstSyncLater == true ? day : nil)) }
        f.firstWeek.map { out.append(TodayMessages.firstWeek($0, recap: f.firstWeekRecap ?? false, day: day)) }
        f.jetLag.map { out.append(TodayMessages.jetLag(line: $0.line, today: $0.today, day: day)) }
        f.finishSetup.map { out.append(TodayMessages.finishSetup(progress: $0)) }
        out += (f.whatsNew ?? []).map { TodayMessages.whatsNew(id: $0.id, title: $0.title, body: $0.body) }
        return out
    }

    static func run(_ op: String, _ args: [String: Any], json: String) -> String? {
        guard op.hasPrefix("messages.today") else { return nil }
        let now = Date(timeIntervalSince1970: (args["now"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970)
        var inbox = AppMessageInbox.decode(args["inbox"] as? String)
        var state = MessageStack.State.decode(args["state"] as? String)
        struct Kept: Encodable { let inbox: String, state: String }
        struct Settled: Encodable { let inbox: String, state: String, cards: [TodayMessages.Card], words: TodayMessages.Words }
        struct Wire<T: Decodable>: Decodable { let found: T }
        struct Put: Decodable { let card: TodayMessages.Card }
        func decoded<T: Decodable>(_ type: T.Type) -> T? { try? JSONDecoder().decode(type, from: Data(json.utf8)) }
        switch op {
        case "messages.today":
            guard let found = decoded(Wire<Found>.self)?.found else { return #"{"error":"found"}"# }
            let parts = Calendar.current.dateComponents([.hour, .month], from: now)
            let context = MessagePictures.Context(
                hour: parts.hour ?? 12, month: parts.month ?? 1, region: args["region"] as? String, sex: args["sex"] as? String,
                weather: (args["weather"] as? String).flatMap(MessagePictures.Weather.init(rawValue:)),
                available: Set(args["pictures"] as? [String] ?? []))
            let r = TodayMessages.settle(items(found, now: now), inbox: inbox, state: state, now: now,
                                         bedtimeMinute: (args["bedtimeMinute"] as? NSNumber)?.intValue,
                                         wakeMinute: (args["wakeMinute"] as? NSNumber)?.intValue, pictures: context,
                                         holding: args["holding"] as? String, quiet: args["quiet"] as? Bool ?? false,
                                         reading: args["reading"] as? Bool ?? false, readFor: found.readFor,
                                         facts: found.facts ?? .init())
            return CoreRead.json(Settled(inbox: r.inbox.encoded(), state: r.state.encoded(), cards: r.cards, words: .init()))
        case "messages.todayRead", "messages.todayUnread":
            guard let card = decoded(Put.self)?.card else { return #"{"error":"card"}"# }
            if op == "messages.todayRead" { TodayMessages.read(card, inbox: &inbox, state: &state, now: now) }
            else { TodayMessages.unread(card, inbox: &inbox, state: &state) }
            return CoreRead.json(Kept(inbox: inbox.encoded(), state: state.encoded()))
        case "messages.todayFacts":
            // What the strap or the body says now, while Today is closed: the kinds that no longer hold, whose
            // notifications go too.
            struct Asked: Decodable { let facts: AppMessageFacts }
            guard let facts = decoded(Asked.self)?.facts else { return #"{"error":"facts"}"# }
            struct Ended: Encodable { let inbox: String, ended: [String] }
            let ended = inbox.ask(facts, now: Int(now.timeIntervalSince1970))
            return CoreRead.json(Ended(inbox: inbox.encoded(), ended: ended.map(\.rawValue)))
        case "messages.todayWake":
            // "Wake time is right" was answered, wherever that was.
            TodayMessages.wakeConfirmed(inbox: &inbox)
            return CoreRead.json(Kept(inbox: inbox.encoded(), state: state.encoded()))
        case "messages.todayPictures":
            // The names the phone looks for among its own pictures, once per process.
            return CoreRead.json(["names": MessagePictures.all.map(\.name)])
        default:
            return nil
        }
    }
}
