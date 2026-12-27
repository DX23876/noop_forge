#if os(iOS)
import SwiftUI

/// Values read from a report (`input.lab`). Package W9.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeLabReportPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.labReport), tab: .health) {
            EmptyView()
        }
    }
}
#endif
