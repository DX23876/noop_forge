#if os(iOS)
import SwiftUI

/// The places no picture may show (`ways.places.*`). Package W6.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgePrivatePlacesPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.privatePlaces), tab: .training) {
            EmptyView()
        }
    }
}
#endif
