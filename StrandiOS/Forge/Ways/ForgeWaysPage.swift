#if os(iOS)
import SwiftUI

/// The map of all ways, own routes and new ones (`ways.*`, `routes.*`, `regions.*`). Package W6.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeWaysPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.ways), tab: .training) {
            EmptyView()
        }
    }
}
#endif
