#if os(iOS)
import SwiftUI

/// Forgecore: what is left of the day (`energyBattery.read`). Package W12.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeDayBatteryPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.forgecore), tab: .today) {
            EmptyView()
        }
    }
}
#endif
