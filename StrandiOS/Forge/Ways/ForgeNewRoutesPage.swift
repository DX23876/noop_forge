#if os(iOS)
import SwiftUI

/// New routes from a loaded region (`regions.*`, `loops.*`). Package W6.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeNewRoutesPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.newRoutes), tab: .training) {
            EmptyView()
        }
    }
}
#endif
