#if os(iOS)
import SwiftUI

/// How used to heat the wearer is (`heat.*`). Package W3.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeHeatPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.heat), tab: .training) {
            EmptyView()
        }
    }
}
#endif
