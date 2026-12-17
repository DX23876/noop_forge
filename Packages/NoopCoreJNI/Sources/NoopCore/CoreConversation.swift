import Foundation
import StrandCore
import WhoopStore

/// The conversation ledger for Android (plan "lebendig", 2026-12-17): the same rules (`ConversationLedger`) over the
/// same rows the iPhone reads, so a voice on either phone asks one book. Analysis migration required: no.
enum CoreConversation {
    struct Verdict: Encodable { let speak: Bool; let silence: String? }
    struct Prefs: Encodable {
        let level: String
        let pausedUntil: Int?
        let voicesOff: [String]
        let voicesRarer: [String]
    }

    static func run(_ op: String, args: [String: Any], store: WhoopStore) async -> String? {
        let book = ConversationLedger.Book(store: store)
        let now = (args["now"] as? Int) ?? Int(Date().timeIntervalSince1970)
        let today = (args["today"] as? String) ?? StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(now)))
        switch op {
        case "conversation.ask", "conversation.peek":
            guard let c = candidate(args) else { return #"{"speak":false,"silence":"invalid"}"# }
            let v = op == "conversation.ask" ? await book.ask(c, today: today, now: now)
                : await book.peek(c, today: today, now: now)
            return CoreRead.json(verdict(v))
        case "conversation.mark":
            guard let id = args["id"] as? String, let what = args["what"] as? String else { return #"{"ok":false}"# }
            switch what {
            case "seen": await book.seen(id, now: now)
            case "answered": await book.answered(id, answer: args["answer"] as? String ?? "", now: now)
            case "acted": await book.acted(id, now: now)
            case "putAway": await book.putAway(id, now: now)
            default: return #"{"ok":false}"#
            }
            return #"{"ok":true}"#
        case "conversation.preferences":
            let p = await book.preferences()
            return CoreRead.json(Prefs(level: p.level.rawValue, pausedUntil: p.pausedUntil,
                                       voicesOff: p.voicesOff.sorted(), voicesRarer: p.voicesRarer.sorted()))
        case "conversation.setPreference":
            guard let key = args["key"] as? String else { return #"{"ok":false}"# }
            try? await store.setConversationPreference(key, args["value"] as? String)
            return #"{"ok":true}"#
        case "conversation.recent":
            let days = (args["days"] as? Int) ?? 14
            return CoreRead.json(await book.recent(days: days, today: today))
        default:
            return nil
        }
    }

    static func verdict(_ v: ConversationLedger.Verdict) -> Verdict {
        switch v {
        case .speak: return Verdict(speak: true, silence: nil)
        case .silent(let s): return Verdict(speak: false, silence: s.rawValue)
        }
    }

    static func candidate(_ a: [String: Any]) -> ConversationLedger.Candidate? {
        guard let id = a["id"] as? String, let kind = a["kind"] as? String,
              let moment = (a["moment"] as? String).flatMap(ConversationLedger.Moment.init(rawValue:)),
              let channel = (a["channel"] as? String).flatMap(ConversationLedger.Channel.init(rawValue:)) else { return nil }
        return ConversationLedger.Candidate(
            id: id, kind: kind, topic: a["topic"] as? String ?? kind, moment: moment,
            momentKey: a["momentKey"] as? String, channel: channel,
            priority: (a["priority"] as? Int).flatMap(ConversationLedger.Priority.init(rawValue:)) ?? .progress,
            sort: (a["sort"] as? String).flatMap(ConversationLedger.Sort.init(rawValue:)) ?? .glance,
            factKey: a["factKey"] as? String)
    }
}
