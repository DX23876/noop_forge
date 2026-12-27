#if os(iOS)
import SwiftUI
import WhoopStore

/// The best time a workout holds, as one line. Package W3, shown in the workout page (W1).
///
/// Empty until its package fills it; an empty view takes no room on the page that holds it.
///
/// Analysis migration required: no.
struct WorkoutBestTimesLine: View {
    let row: WorkoutRow

    var body: some View {
        EmptyView()
    }
}
#endif
