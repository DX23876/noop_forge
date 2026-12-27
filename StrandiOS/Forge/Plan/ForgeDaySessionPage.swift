#if os(iOS)
import SwiftUI

/// Today's session on a day without a plan (`studio.day.*`). Package W2.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeDaySessionPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.daySession), tab: .training) {
            EmptyView()
        }
    }
}
#endif
