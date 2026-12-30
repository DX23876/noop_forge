#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// The routes the wearer planned, those they took, the often used first, and the courses of their races. A few on the page, all of them behind it.
struct OwnRoutesSection: View {
    let own: OwnRouteBook.Page?
    let failed: Bool
    let retry: () -> Void
    /// How many stand on the page itself.
    private static let few = 5

    var body: some View {
        ForgeSectionTitle(title: "Your routes")
        if let own, !own.routes.isEmpty || !own.courses.isEmpty || !own.planned.isEmpty {
            ForgeGroup {
                let ways = own.planned.map { ShownWay($0) } + own.courses.map { ShownWay($0) } + own.routes.prefix(Self.few).map { ShownWay($0) }
                ForEach(ways) { way in
                    if way.id != ways.first?.id { ForgeRowDivider(inset: 76) }
                    WayRow(way: way)
                }
                if own.routes.count > Self.few {
                    ForgeRowDivider(inset: 16)
                    NavigationLink(destination: OwnRoutesPage(own: own)) {
                        ForgeRow(systemImage: "list.bullet", tint: ForgeColor.trainingAccent, title: String(localized: "All your routes"), value: String(own.routes.count), plainMark: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        } else if !failed {
            ForgeStateLine(own == nil ? .loading() : .empty(RouteSuggestionText.missing(.noRoutes).words))
                .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
        if failed { ForgeStateLine(.failed(retry: retry)).forgeCard(radius: ForgeRadius.card, padding: 16) }
    }
}
#endif
