#if os(iOS)
import SwiftUI

/// What a change would do to the body age (`ageSliders.*`). Package W10.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeAgeSlidersPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.ageSliders), tab: .health) {
            EmptyView()
        }
    }
}
#endif
