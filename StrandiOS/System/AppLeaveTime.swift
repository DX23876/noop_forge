#if os(iOS)
import UIKit

/// The short time the system grants work already begun when the wearer leaves the app, given back when the work ends or
/// the time is up.
@MainActor
final class AppLeaveTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
#endif
