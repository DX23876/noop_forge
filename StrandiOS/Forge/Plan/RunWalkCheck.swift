#if os(iOS)
import SwiftUI
import WhoopStore

/// "How was it?" after a run of the run and walk plan. Package W2, shown on the summary after a workout (W1).
///
/// Empty until its package fills it; an empty view takes no room on the page that holds it.
///
/// Analysis migration required: no.
struct RunWalkCheck: View {
    let row: WorkoutRow
    /// The recording is in the store; before that nothing can be read or written for it.
    let saved: Bool

    var body: some View {
        EmptyView()
    }
}
#endif
