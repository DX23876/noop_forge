#if os(iOS)
import SwiftUI

/// Speed and best times: getting fitter, what you could run, best times, stretches (`studio.running.*`, `routes.*`). Package W3.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeSpeedPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.speed), tab: .training) {
            EmptyView()
        }
    }
}
#endif
