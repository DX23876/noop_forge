#if os(iOS)
import SwiftUI

/// The year in sport (`year.read`). Package W7.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeYearInSportPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.yearInSport), tab: .training) {
            EmptyView()
        }
    }
}
#endif
