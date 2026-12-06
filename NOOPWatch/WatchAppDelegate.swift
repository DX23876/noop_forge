import WatchKit
import HealthKit

/// App-level hooks: crash recovery of a running workout and "start on the watch" from the phone.
/// Owned by the training area; the session itself is `WatchWorkoutSession.shared`.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
}
