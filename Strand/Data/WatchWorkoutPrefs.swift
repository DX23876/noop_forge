#if os(iOS)
import Foundation
import StrandWatchLink

/// The phone's store for how workouts run on the watch (Settings › Apple Watch). The bridge copies the
/// current values into every state bundle; a change posts `changedNotification` so the watch gets it at
/// once rather than at the next routine push.
enum WatchWorkoutPrefs {
    static let startPageKey = "noop.watch.startPage"
    static let zoneAlertsKey = "noop.watch.zoneAlerts"
    static let splitAlertsKey = "noop.watch.splitAlerts"
    static let showsZonesKey = "noop.watch.showsZones"
    static let changedNotification = Notification.Name("noop.watch.workoutPrefsChanged")

    /// The stored values, each falling back to the watch's default while never set.
    static func current(_ defaults: UserDefaults = .standard) -> WatchWorkoutSettings {
        let standard = WatchWorkoutSettings.standard
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
        }
        return WatchWorkoutSettings(
            startPage: defaults.string(forKey: startPageKey).flatMap(WatchWorkoutSettings.StartPage.init(rawValue:))
                ?? standard.startPage,
            zoneAlerts: bool(zoneAlertsKey, standard.zoneAlerts),
            splitAlerts: bool(splitAlertsKey, standard.splitAlerts),
            showsZones: bool(showsZonesKey, standard.showsZones))
    }
}
#endif
