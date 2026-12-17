import Foundation
@preconcurrency import UserNotifications
import StrandAnalytics
import StrandCore
import WhoopStore

/// Raises a message from the app's one list (`AppMessages.swift`) on Apple: it lands on the page, and when its
/// priority allows a notification, the day's one budget (`TrainingNotificationGate`) decides whether it goes out
/// now, waits for the morning or stays on the page only. Android does the same through `messages.post` and
/// `notify.decide`.
enum AppMessageNotifier {
    /// Raises `kind` under `id` (default: one per kind and day). Only a message new to the list may notify: a check
    /// that repeats the same finding refreshes the page and stays quiet. `mayNotify` false keeps it on the page only;
    /// `notBefore` holds the notification until then (the budget is asked for that time), and `onNotified` runs once
    /// it is sent or scheduled.
    static func raise(_ kind: AppMessageKind, words: AppMessageText.Words, numbers: [String: Double] = [:],
                      id: String? = nil, now: Date = Date(), mayNotify: Bool = true, notBefore: Date? = nil,
                      onNotified: (@MainActor () -> Void)? = nil) {
        let id = id ?? AppMessageInbox.dayID(kind, now: Int(now.timeIntervalSince1970))
        Task { @MainActor in
            let isNew = UpdateStore.shared.postMessage(kind, id: id, title: words.title, body: words.body,
                                                       numbers: numbers, now: now)
            // A topic switched off stays on the page only (`AppMessageTopics`).
            guard isNew, mayNotify, !UserDefaults.standard.bool(forKey: AppMessageTopics.offKey(kind.topic)) else { return }
            if notify(kind, words: words, id: id, now: now, notBefore: notBefore) { onNotified?() }
        }
    }

    /// A daily letter the coach just wrote (`CoachDailyLetters`): on the page with its words and question, and as a
    /// notification with its first sentence under the same budget as every message.
    @MainActor
    static func raiseLetter(_ draft: CoachDailyLetters.Draft, now: Date = Date(), push: Bool = true) {
        let kind = draft.kind.messageKind
        guard UpdateStore.shared.postDailyLetter(draft, now: now), push,
              !UserDefaults.standard.bool(forKey: AppMessageTopics.offKey(kind.topic)) else { return }
        notify(kind, words: AppMessageText.Words(title: draft.title, body: draft.headline), id: draft.id, now: now)
    }

    /// Whether a daily letter may also go out as a notification (`ConversationLedger`): one voice outside the app per
    /// moment, none once the app spoke inside. Records the push when it may, so the next morning voice sees it.
    static func letterMayPush(_ draft: CoachDailyLetters.Draft, store: WhoopStore?, now: Date) async -> Bool {
        guard let store,
              !UserDefaults.standard.bool(forKey: AppMessageTopics.offKey(draft.kind.messageKind.topic)) else { return store == nil }
        let morning = draft.kind == .morning
        let candidate = ConversationLedger.Candidate(
            id: "letter.\(draft.id)", kind: draft.kind.messageKind.rawValue, topic: morning ? "night" : "day",
            moment: morning ? .morning : .evening, channel: .push, priority: .progress, sort: .news)
        return await ConversationLedger.Book(store: store).ask(candidate, today: StoreReader.localDayKey(now),
                                                                now: Int(now.timeIntervalSince1970)).speaks
    }

    /// Takes every message of `kind` back off the page, with its notification, for a fact that stopped being true.
    @MainActor
    static func withdraw(_ kind: AppMessageKind) {
        UpdateStore.shared.removeMessages(kind)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [kind.rawValue])
        center.removeDeliveredNotifications(withIdentifiers: [kind.rawValue])
    }

    /// Whether it went out or was scheduled.
    @discardableResult
    private static func notify(_ kind: AppMessageKind, words: AppMessageText.Words, id: String, now: Date,
                               notBefore: Date? = nil) -> Bool {
        guard let budgetKind = kind.priority.notificationKind else { return false }
        let at = max(now, notBefore ?? now)
        let decision = TrainingNotificationGate.decide(budgetKind, id: id, at: at)
        let fireAt: Date?
        switch decision {
        case .send: fireAt = at > now ? at : nil
        case .hold(let until): fireAt = Date(timeIntervalSince1970: TimeInterval(until))
        case .drop: return false
        }
        TrainingNotificationGate.recordSent(budgetKind, id: id,
                                            at: Date(timeIntervalSince1970: TimeInterval(decision.countsAt(Int(at.timeIntervalSince1970)))))
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = words.title
            content.body = words.body
            if kind == .illness {
                content.subtitle = String(localized: "On-device estimate (approximate), not a diagnosis.")
            }
            content.sound = .default
            // An urgent one may break through a sleep Focus in the hour before bed, the one time it still helps.
            // Without the time-sensitive entitlement the system treats it as active, so asking is safe.
            content.interruptionLevel = kind.priority == .urgent ? .timeSensitive : .active
            content.userInfo = [TrainingNotificationGate.userInfoKey: id]
            let trigger = fireAt.map {
                UNTimeIntervalNotificationTrigger(timeInterval: max(60, $0.timeIntervalSinceNow), repeats: false)
            }
            center.add(UNNotificationRequest(identifier: kind.rawValue, content: content, trigger: trigger))
        }
        return true
    }
}
