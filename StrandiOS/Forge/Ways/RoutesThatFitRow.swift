#if os(iOS)
import SwiftUI
import StrandTraining

/// Own ways that fit the length of a planned session. Package W6, shown in the session sheet (W2).
///
/// Empty until its package fills it; an empty view takes no room on the page that holds it.
///
/// Analysis migration required: no.
struct RoutesThatFitRow: View {
    let session: StudioSession

    var body: some View {
        EmptyView()
    }
}
#endif
