#if os(iOS)
import SwiftUI

/// What to buy for the plan (`mealPlan.*`). Package W8.
///
/// Empty until its package fills it: `PageReady` keeps it out of the lists and the search until then.
///
/// Analysis migration required: no.
struct ForgeShoppingListPage: View {
    var body: some View {
        ForgePlainPage(title: AppPages.title(.shoppingList), tab: .nutrition) {
            EmptyView()
        }
    }
}
#endif
