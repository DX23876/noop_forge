#if os(iOS)
import SwiftUI
import WhoopStore

/// What was left in the tank over a ride with a power meter. Package W3, shown in the workout page (W1).
///
/// Empty until its package fills it; an empty view takes no room on the page that holds it.
///
/// Analysis migration required: no.
struct ReserveRideCard: View {
    let row: WorkoutRow

    var body: some View {
        EmptyView()
    }
}
#endif
