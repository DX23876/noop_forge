#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// Every route the wearer took, by sport.
struct OwnRoutesPage: View {
    let own: OwnRouteBook.Page
    @State private var choice = WaysChoice()
    private var shown: [OwnRoutes.Own] { choice.family.map { f in own.routes.filter { $0.family == f } } ?? own.routes }

    var body: some View {
        ForgePlainPage(title: String(localized: "All your routes"), tab: .training) {
            WaysChoiceBar(families: own.families, years: [], choice: $choice)
            ForgeGroup {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { route in
                        if route.id != shown.first?.id { ForgeRowDivider(inset: 76) }
                        WayRow(way: ShownWay(route))
                    }
                }
            }
        }
    }
}
#endif
