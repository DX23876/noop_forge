#if os(iOS)
import SwiftUI

/// The sober counter (`sober.*`). Package W10. Opens behind the lock (`ForgeSwitchedPage`).
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeSoberPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.sober), tab: .health) {
            EmptyView()
        }
    }
}
#endif
