#if os(iOS)
import SwiftUI

/// Starts a workout that follows a way. Package W5, shown on the page of a way (W6).
///
/// Empty until its package fills it; an empty view takes no room on the page that holds it.
///
/// Analysis migration required: no.
struct FollowRouteButton: View {
    /// The way's id as `ways.*` gives it.
    let wayId: String
    let title: String

    var body: some View {
        EmptyView()
    }
}
#endif
