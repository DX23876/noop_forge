import Foundation
@preconcurrency import UserNotifications
import StrandAnalytics
import StrandCore

/// The evening journal reminder: one notification a day at a time the wearer picks, quiet on a day the
/// wearer already made an entry on. Off by default and on-device only, like every other reminder here.
///
/// Single dates rather than one repeating trigger, because a repeating one cannot skip a day. Opening the app and
/// the background refresh keep the window full.
///
/// Analysis migration required: no.
@MainActor
enum JournalReminder {
    nonisolated static let requestPrefix = "journal-daily"
    private static let ahead = 14

    private enum K {
        static let enabled = "journal.reminder.enabled"
        static let minutes = "journal.reminder.minutes"
        /// The calendar day the last entry was made on.
        static let savedOn = "journal.reminder.savedOn"
    }

    enum Outcome { case scheduled, denied, off }

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: K.enabled) }

    /// Minutes past midnight; 21:00 unless set.
    static var minutes: Int {
        get { min(max(UserDefaults.standard.object(forKey: K.minutes) as? Int ?? 21 * 60, 0), 24 * 60 - 1) }
        set { UserDefaults.standard.set(min(max(newValue, 0), 24 * 60 - 1), forKey: K.minutes) }
    }

    /// An answer was saved for `day`: tonight's reminder is taken back.
    static func noteLogged(day: String) {
        let today = Repository.localDayKey(Date())
        guard countsForTonight(day: day, today: today),
              UserDefaults.standard.string(forKey: K.savedOn) != today else { return }
        UserDefaults.standard.set(today, forKey: K.savedOn)
        refresh()
    }

    /// Today's entry and one made ahead for tomorrow both count for the day they are made on; a late answer for an
    /// earlier day does not. The day an entry is made on decides, not the day it is filed under: whoever fills in
    /// tomorrow every evening would otherwise be reminded only every other day.
    nonisolated static func countsForTonight(day: String, today: String) -> Bool { day >= today }

    /// Turns the reminder on or off. A refused permission is reported instead of arming what would never arrive.
    static func setEnabled(_ on: Bool) async -> Outcome {
        let center = UNUserNotificationCenter.current()
        guard on else {
            UserDefaults.standard.set(false, forKey: K.enabled)
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
            return .off
        }
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            status = granted ? .authorized : .denied
        }
        let allowed = status == .authorized || status == .provisional
        UserDefaults.standard.set(allowed, forKey: K.enabled)
        if allowed { refresh() }
        return allowed ? .scheduled : .denied
    }

    /// Re-arms the window. Safe on launch and after any change.
    static func refresh() {
        guard isEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Journal")
        content.body = String(localized: "Nothing logged today yet. It takes a minute.")
        content.sound = .default
        let logged = UserDefaults.standard.string(forKey: K.savedOn).map { Set([$0]) } ?? []
        let times = WeightTracker.reminderTimes(after: Date(), minutes: minutes, weekdays: [],
                                                weighedInDays: logged, count: ahead)
        for (i, time) in times.enumerated() {
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: time)
            center.add(UNNotificationRequest(
                identifier: "\(requestPrefix)-\(i)", content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    private static var identifiers: [String] { (0..<ahead).map { "\(requestPrefix)-\($0)" } }
}
