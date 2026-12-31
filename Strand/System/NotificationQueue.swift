import Foundation
#if canImport(UserNotifications)
import StrandCore
@preconcurrency import UserNotifications

/// The one way the app talks to the notification centre.
///
/// `removePendingNotificationRequests`, `removeDeliveredNotifications` and `add` each wait for an answer from another
/// process. Most reminders are planned again at launch, so a slow centre held the main thread and the app stood still
/// (seen 2026-12-25: `GoalNotifier.reschedule` waiting while Today was on screen). Here the caller returns at once.
/// One serial queue for all of them keeps the order asked: a reminder taken back and planned again stays planned.
/// So every call for one identifier goes through here, not only the removal.
///
/// iOS keeps 64 planned notifications for the whole app and drops the rest silently, so what is planned goes to one desk
/// (`NoticeDesk`), which gives the places away by the core's order (`NoticePlan`) and keeps what has to wait. A new
/// reminder names its identifier in `NoticePlan.known`; without a name there it counts as a suggestion of the app.
enum NotificationQueue {
    /// The kinds (`NoticePlan.Kind`, joined by commas) of which something due within a day could not be planned.
    static let untakenKey = "noop.notices.untaken"

    private static let queue = DispatchQueue(label: "noop.notifications", qos: .userInitiated)
    private static let desk: NoticeDesk = {
        let desk = NoticeDesk(queue: queue)
        // Another time zone or a clock set by hand changes which one is the nearest.
        for name in [Notification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in refresh() }
        }
        return desk
    }()

    static func removePending(_ identifiers: [String]) {
        queue.async { desk.removePending(identifiers) }
    }

    /// Takes back every planned one whose identifier begins with `prefix`, one that waits included.
    static func removePending(prefix: String) {
        queue.async { desk.removePending(prefix: prefix) }
    }

    static func removeDelivered(_ identifiers: [String]) {
        queue.async { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers) }
    }

    /// Plans a notification, or posts one without a trigger.
    static func add(_ request: UNNotificationRequest) {
        queue.async { desk.add(request) }
    }

    /// For a notification button's answer that plans something (a snooze): iOS may suspend the app as soon as the answer
    /// is handled, so this one returns when the phone has it.
    static func addBeforeReturning(_ request: UNNotificationRequest) {
        queue.sync {
            desk.add(request)
            desk.settleIfOwed()
        }
    }

    /// Everything planned, what waits for a place included.
    static func pending() async -> [UNNotificationRequest] {
        await withCheckedContinuation { done in queue.async { done.resume(returning: desk.allPending()) } }
    }

    /// Gives free places to what waits. When the app comes forward or goes back, and on a background refresh.
    static func refresh() {
        queue.async { desk.refresh() }
    }

    /// Returns once everything asked so far is done. A background task waits here before it says it is finished: iOS may
    /// suspend the app right after, with a reminder taken back and not yet planned again.
    static func drain() async {
        await withCheckedContinuation { done in
            queue.async {
                desk.settleIfOwed()
                done.resume()
            }
        }
    }
}
#endif
