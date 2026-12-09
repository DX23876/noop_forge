import Foundation
import StrandAnalytics

/// The app's one message list for Android (`AppMessages.swift`, Nachrichtenseite plan step A): the words of a
/// message, adding it to the list and the list's reads and marks. Pure; Kotlin keeps the list's JSON under
/// `AppMessageInbox.key` and posts the notification after `notify.decide` with the budget kind this answers.
enum CoreMessages {

    static func run(_ op: String, _ args: [String: Any]) -> String? {
        let now = (args["now"] as? NSNumber)?.intValue ?? Int(Date().timeIntervalSince1970)
        var inbox = AppMessageInbox.decode(args["inbox"] as? String)
        func id() -> String { args["id"] as? String ?? "" }
        switch op {
        case "messages.words":
            guard let kind = kind(args), let words = words(kind, args) else { return #"{"error":"kind"}"# }
            return CoreRead.json(["title": words.title, "body": words.body])
        case "messages.post":
            guard let kind = kind(args) else { return #"{"error":"kind"}"# }
            let shown = words(kind, args)
            let title = shown?.title ?? args["title"] as? String ?? ""
            let body = shown?.body ?? args["body"] as? String ?? ""
            let messageId = (args["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? AppMessageInbox.dayID(kind, now: now)
            let numbers = (args["numbers"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
            let isNew = inbox.upsert(kind: kind, id: messageId, title: title, body: body, numbers: numbers, now: now)
            struct Wire: Encodable {
                let inbox: String; let id: String; let isNew: Bool; let title: String; let body: String
                /// The budget kind for `notify.decide`, nil for the list only.
                let notifyKind: String?
                /// Its topic, whose switch may keep it off the notifications (`AppMessageTopics`).
                let topic: String
            }
            return CoreRead.json(Wire(inbox: inbox.encoded(), id: messageId, isNew: isNew, title: title, body: body,
                                      notifyKind: kind.priority.notificationKind?.rawValue, topic: kind.topic))
        case "messages.list":
            inbox.prune(now: now)
            struct Row: Encodable {
                let id: String, kind: String, title: String, body: String, topic: String, priority: String
                let destination: String?, read: Bool, updatedAt: Int
                /// "new", "week" or "older" (`AppMessageGroup`), and whether the coach wrote it.
                let group: String, coach: Bool
            }
            let rows = inbox.visible(now: now).map {
                Row(id: $0.id, kind: $0.kind.rawValue, title: $0.shownTitle, body: $0.shownBody, topic: $0.kind.topic,
                    priority: $0.kind.priority.rawValue, destination: $0.kind.destination, read: $0.isRead,
                    updatedAt: $0.updatedAt, group: $0.group(now: now).rawValue, coach: $0.kind.fromCoach)
            }
            struct Wire: Encodable { let inbox: String; let messages: [Row]; let unread: Int }
            return CoreRead.json(Wire(inbox: inbox.encoded(), messages: rows, unread: inbox.unreadCount(now: now)))
        case "messages.read":
            inbox.markRead(id(), now: now)
            return CoreRead.json(["inbox": inbox.encoded()])
        case "messages.readAll":
            inbox.markAllRead(now: now)
            return CoreRead.json(["inbox": inbox.encoded()])
        case "messages.dismiss":
            inbox.dismiss(id(), now: now)
            return CoreRead.json(["inbox": inbox.encoded()])
        case "messages.remove":
            guard let kind = kind(args) else { return #"{"error":"kind"}"# }
            inbox.remove(kind: kind)
            return CoreRead.json(["inbox": inbox.encoded()])
        default:
            return nil
        }
    }

    private static func kind(_ args: [String: Any]) -> AppMessageKind? {
        (args["kind"] as? String).flatMap(AppMessageKind.init(rawValue:))
    }

    /// The shared words for the kinds the core writes (the strap); nil for kinds whose caller supplies its own.
    /// `numbers`: `pct`, `hours`, `left`, `needed`, `ageSeconds`.
    static func words(_ kind: AppMessageKind, _ args: [String: Any]) -> AppMessageText.Words? {
        let n = (args["numbers"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
        return AppMessageText.words(kind, numbers: n)
    }
}
