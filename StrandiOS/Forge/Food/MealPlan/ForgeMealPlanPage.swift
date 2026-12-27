#if os(iOS)
import SwiftUI

/// The plan for the rest of the day's meals (`mealPlan.*`). Package W8.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeMealPlanPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.mealPlan), tab: .nutrition) {
            EmptyView()
        }
    }
}
#endif
