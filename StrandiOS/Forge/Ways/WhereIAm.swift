#if os(iOS)
import CoreLocation
import StrandTraining

/// Where the wearer is, once, for one answer: the nearest own route, a loop from here, a place to keep private. Asked only when
/// something that says so is tapped, handed to whoever asked and written nowhere.
///
/// Analysis migration required: no.
@MainActor
final class WhereIAm: NSObject, CLLocationManagerDelegate {
    enum Answer: Equatable {
        case here(RouteFix)
        /// The wearer does not share the location with the app. Not asked a second time.
        case refused
        case notFound
    }

    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<Answer, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    /// Shows the system's question where it has not been answered yet.
    func ask() async -> Answer {
        guard waiting == nil else { return .notFound }
        return await withCheckedContinuation { continuation in
            waiting = continuation
            goOn()
        }
    }

    private func goOn() {
        guard waiting != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: answer(.refused)
        }
    }

    private func answer(_ answer: Answer) {
        waiting?.resume(returning: answer)
        waiting = nil
    }

    // CoreLocation calls on the thread the manager was made on, which is the main one.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let asked = manager.authorizationStatus != .notDetermined
        MainActor.assumeIsolated { if asked { goOn() } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let at = locations.last?.coordinate else { return }
        MainActor.assumeIsolated { answer(.here(RouteFix(lat: at.latitude, lon: at.longitude))) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { answer(.notFound) }
    }
}
#endif
