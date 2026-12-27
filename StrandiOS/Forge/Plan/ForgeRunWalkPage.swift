#if os(iOS)
import SwiftUI

/// Running with walking breaks: the question and the plan (`studio.runWalk.*`). Package W2.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeRunWalkPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.runWalk), tab: .training) {
            EmptyView()
        }
    }
}
#endif
