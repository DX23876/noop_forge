#if os(iOS)
import SwiftUI

/// The plan pauses and goes on (`plan.pause.*`). Package W2.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgePlanPausePage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.planPause), tab: .training) {
            EmptyView()
        }
    }
}
#endif
