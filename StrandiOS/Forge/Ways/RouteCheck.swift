#if os(iOS)
import Observation
import WhoopStore

/// Whether a workout has a recorded way. Asked from a view's body, once per workout: a view that draws nothing runs no `.task`.
@MainActor
@Observable
final class RouteCheck {
    private(set) var exists = false
    @ObservationIgnored private var asked: String?

    func request(_ row: WorkoutRow) {
        let key = RouteStore.key(startTs: row.startTs, sport: row.sport)
        guard key != asked else { return }
        asked = key
        Task {
            // Every line lies in one record, so it is read off the main thread.
            let found = await Task.detached(priority: .userInitiated) { RouteStore.load(startTs: row.startTs, sport: row.sport) != nil }.value
            if key == asked { exists = found }
        }
    }
}
#endif
