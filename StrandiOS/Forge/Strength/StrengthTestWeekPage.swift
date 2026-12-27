#if os(iOS)
import SwiftUI

/// The test week that finds the weights (`studio.strengthTest.*`). Package W4.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct StrengthTestWeekPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.strengthTest), tab: .training) {
            EmptyView()
        }
    }
}
#endif
