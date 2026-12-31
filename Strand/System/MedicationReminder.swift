#if os(iOS)
import Foundation
@preconcurrency import UserNotifications
import StrandCore
import WhoopStore

/// The reminder of the medication plan: one notification for every moment something is open, planned from the core's one list
/// (`MedicationPlan.reminders`). Its words never name a medicine, and it is no voice (`NotificationExemption.medicationReminder`):
/// the wearer set the time, so the dial never silences it. An open dose is said once and not repeated.
///
/// Only the next `ahead` are planned, and they always have their places among the phone's 64 (`NoticePlan`); every answer,
/// change, launch and background wake plans them again. The times are times on the clock, so after a flight they come at the same local time even before
/// the app was opened.
///
/// Analysis migration required: no.
@MainActor
enum MedicationReminder {
    private static let ahead = 30
    private static var ids: [String] { (0..<ahead).map { "medication-\($0)" } }

    /// The plan's switch under Extras, as long as the app has the page at all.
    static var isOn: Bool { PageReady.medication && ExtraFeatures.isOn(ExtraFeatures.medicationKey) }

    static func refresh() async {
        guard let store = await AppModel.shared?.repo.storeHandle() else { return }
        await refresh(store: store)
    }

    static func refresh(store: WhoopStore) async {
        // The core hears what the switch says: off, the journal asks for its medicines again.
        try? await MedicationPlan.setOn(isOn, store: store)
        let now = Int(Date().timeIntervalSince1970), zone = TimeZone.current
        // Unreadable is not "nothing planned": what is set stays set.
        guard let list = try? await MedicationPlan.reminders(store: store, now: now, timeZone: zone) else { return }
        NotificationQueue.removePending(ids)
        for (id, reminder) in zip(ids, list) {
            let words = MedicationText.reminder(count: reminder.doses.count)
            let content = UNMutableNotificationContent()
            content.title = words.title.words
            content.body = words.body.words
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let at = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: TimeInterval(reminder.at)))
            NotificationQueue.add(UNNotificationRequest(identifier: id, content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: false)))
        }
        // A notification that asks for nothing any more goes from the lock screen.
        let today = WallClock.reading(now, timeZone: zone).day
        guard let medications = try? await store.medications(), let answers = try? await store.medicationDoses(from: today, to: today) else { return }
        let doses = MedicationPlan.doses(on: today, medications: medications, answers: answers, now: now, timeZone: zone)
        if !isOn || !doses.contains(where: \.isDue) { NotificationQueue.removeDelivered(ids) }
    }

    /// Whether notifications may come. `asking`: the system's question, which it only shows once.
    static func allowed(asking: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined, asking { return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
        return [.authorized, .provisional, .ephemeral].contains(status)
    }
}
#endif
