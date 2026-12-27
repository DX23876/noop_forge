import Foundation

/// How far the first reading of older workouts is (`RouteRefresh`): the pages that rest on it say "12 of 480" while it runs.
///
/// Analysis migration required: no.
@MainActor
final class RouteReading: ObservableObject {
    static let shared = RouteReading()
    struct Progress: Equatable {
        var done: Int
        var of: Int
        /// A handful is done before the sentence is read.
        var isLong: Bool { of >= 10 }
        var text: String { String(localized: "Reading your older workouts, \(done) of \(of).") }
    }
    /// nil when nothing waits.
    @Published private(set) var progress: Progress?

    /// `open` workouts still wait; the most that ever waited in this run is the whole.
    func report(open: Int) {
        let of = max(progress?.of ?? 0, open)
        let next = open > 0 ? Progress(done: of - open, of: of) : nil
        if next != progress { progress = next }
    }
}
