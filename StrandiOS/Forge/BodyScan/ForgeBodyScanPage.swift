#if os(iOS)
import SwiftUI

/// The body scan. Package W13. Opens behind the lock (`ForgeSwitchedPage`).
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeBodyScanPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.bodyScan), tab: .health) {
            EmptyView()
        }
    }
}
#endif
