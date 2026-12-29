#if os(iOS)
import Foundation
import StrandCore
@preconcurrency import UserNotifications
import WhoopStore

/// The reminders of what the wearer planned for a day (`DayPlan`), in their own words at the time they chose. No voice
/// (`NotificationExemption.dayPlanReminder`): the dial never silences it.
///
/// iOS keeps 64 planned notifications for the whole app, so only the next `ahead` are planned; every change, launch and
/// background wake plans them again.
///
/// Analysis migration required: no.
@MainActor
enum DayPlanReminder {
    private static let ahead = 12
    private static var ids: [String] { (0..<ahead).map { "dayplan-\($0)" } }

    static func refresh() async {
        guard let store = await AppModel.shared?.repo.storeHandle() else { return }
        await refresh(store: store)
    }

    static func refresh(store: WhoopStore) async {
        let now = Int(Date().timeIntervalSince1970)
        // Unreadable is not "nothing planned": what is set stays set.
        guard let list = try? await DayPlan.reminders(after: now, now: now, store: store, timeZone: .current) else { return }
        NotificationQueue.removePending(ids)
        for (id, plan) in zip(ids, list) {
            guard let remindAt = plan.remindAt else { continue }
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = Date(timeIntervalSince1970: TimeInterval(plan.at)).formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))
            content.sound = .default
            let at = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(remindAt)))
            NotificationQueue.add(UNNotificationRequest(identifier: id, content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: false)))
        }
    }
}
#endif
