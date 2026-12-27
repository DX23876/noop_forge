#if os(iOS)
import SwiftUI
import WhoopStore

/// The way from a workout to the other times on the same way. Package W6, shown under the map of the workout page (W1).
///
/// Empty until its package fills it; an empty view takes no room on the page that holds it.
///
/// Analysis migration required: no.
struct WorkoutWaysLink: View {
    let row: WorkoutRow

    var body: some View {
        EmptyView()
    }
}
#endif
