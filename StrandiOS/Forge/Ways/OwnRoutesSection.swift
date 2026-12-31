#if os(iOS)
import SwiftUI
import StrandCore

/// The favourites, then the routes the wearer planned, the courses of their races and those they took, the often used first. A few on the page, all
/// of them behind it.
struct OwnRoutesSection: View {
    let model: WaysModel
    let retry: () -> Void

    var body: some View {
        ForgeSectionTitle(title: "Your routes")
        if !model.items.isEmpty {
            ForgeGroup {
                let first = Array(RouteShelf.shown(model.items, RouteShelf.Wish()).prefix(RouteShelf.few))
                ForEach(first) { item in
                    if let way = model.shown[item.id] {
                        if item.id != first.first?.id { ForgeRowDivider(inset: 76) }
                        WayRow(way: way, isFavourite: item.isFavourite)
                    }
                }
                if model.items.count > RouteShelf.few {
                    ForgeRowDivider(inset: 16)
                    NavigationLink(destination: OwnRoutesPage(model: model)) {
                        ForgeRow(systemImage: "list.bullet", tint: ForgeColor.trainingAccent, title: String(localized: "All your routes"), value: String(model.items.count), plainMark: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        } else if !model.ownFailed {
            ForgeStateLine(model.own == nil ? .loading() : .empty(RouteSuggestionText.missing(.noRoutes).words))
                .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
        if model.ownFailed { ForgeStateLine(.failed(retry: retry)).forgeCard(radius: ForgeRadius.card, padding: 16) }
    }
}
#endif
