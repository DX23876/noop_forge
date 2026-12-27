#if os(iOS)
import SwiftUI

/// The medication plan (`medications.*`). Package W10. Opens behind the lock (`ForgeSwitchedPage`).
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeMedicationPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.medication), tab: .health) {
            EmptyView()
        }
    }
}
#endif
