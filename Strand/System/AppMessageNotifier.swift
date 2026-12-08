import Foundation
@preconcurrency import UserNotifications
import StrandAnalytics

/// Raises a message from the app's one list (`AppMessages.swift`) on Apple: it lands on the page, and when its
/// priority allows a notification, the day's one budget (`TrainingNotificationGate`) decides whether it goes out
/// now, waits for the morning or stays on the page only. Android does the same through `messages.post` and
/// `notify.decide`.
enum AppMessageNotifier {
    static func raise(_ kind: AppMessageKind, words: AppMessageText.Words, numbers: [String: Double] = [:],
                      now: Date = Date()) {
        let id = AppMessageInbox.dayID(kind, now: Int(now.timeIntervalSince1970))
        Task { @MainActor in
            UpdateStore.shared.postMessage(kind, id: id, title: words.title, body: words.body, numbers: numbers, now: now)
        }
        guard let budgetKind = kind.priority.notificationKind else { return }
        let decision = TrainingNotificationGate.decide(budgetKind, id: id, at: now)
        let fireAt: Date?
        switch decision {
        case .send: fireAt = nil
        case .hold(let until): fireAt = Date(timeIntervalSince1970: TimeInterval(until))
        case .drop: return
        }
        TrainingNotificationGate.recordSent(budgetKind, id: id,
                                            at: Date(timeIntervalSince1970: TimeInterval(decision.countsAt(Int(now.timeIntervalSince1970)))))
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = words.title
            content.body = words.body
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
    }
}
