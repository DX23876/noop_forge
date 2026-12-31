import Combine
import Foundation
import StrandTraining

/// The record attempt that waits for its workout or runs beside it. It outlives a restart of the app and only counts on
/// its own day.
///
/// Analysis migration required: no.
@MainActor
final class RecordAttemptStore: ObservableObject {
    static let shared = RecordAttemptStore()
    static let key = "records.attempt"
    @Published private(set) var attempt: RecordAttempt?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        attempt = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(RecordAttempt.self, from: $0) }
    }

    func set(_ a: RecordAttempt?) {
        attempt = a
        guard let a, let data = try? JSONEncoder().encode(a) else { defaults.removeObject(forKey: Self.key); return }
        defaults.set(data, forKey: Self.key)
    }

    func begin(distanceM: Double, movingS: Double) {
        guard var a = attempt else { return }
        a.begin(distanceM: distanceM, movingS: movingS)
        set(a)
    }

    func again() {
        guard var a = attempt else { return }
        a.again()
        set(a)
    }
}
