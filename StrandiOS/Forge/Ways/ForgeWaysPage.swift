#if os(iOS)
import SwiftUI
import StrandCore

/// Planning a route, every way the wearer took on one map, their routes, new ones, and the places no picture shows (`WayBook`, `OwnRouteBook`).
///
/// Analysis migration required: no. Reads what `RouteRefresh` left behind; it is never started from here.
struct ForgeWaysPage: View {
    @State private var model = WaysModel()
    private let changes = PlannedRouteChanges.shared
    @EnvironmentObject private var repo: Repository

    var body: some View {
        ForgePlainPage(title: AppPages.title(.ways), tab: .training, refresh: load) {
            PlanRouteEntry(family: model.own?.routes.first?.family)
            if model.isEmpty {
                FigureBesideEmpty { ForgeStateLine(.empty(WayText.empty.words)) }.forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                if model.page?.years.isEmpty != true { WaysMapCard(model: model, retry: again) }
                OwnRoutesSection(own: model.own, failed: model.ownFailed, retry: again)
            }
            ForgeGroup {
                if PageReady.newRoutes {
                    link(ForgeNewRoutesPage(), symbol: "point.topleft.down.to.point.bottomright.curvepath", title: AppPages.title(.newRoutes))
                    ForgeRowDivider(inset: 56)
                }
                if PageReady.speed {
                    link(ForgeSpeedPage(), symbol: "stopwatch", title: AppPages.title(.speed))
                    ForgeRowDivider(inset: 56)
                }
                link(ForgePrivatePlacesPage(), symbol: "mappin.slash", title: AppPages.title(.privatePlaces))
            }
        }
        .task(id: model.choice) { await model.loadMap(repo) }
        .task(id: changes.count) { await model.loadOwn(repo) }
    }

    /// Straight to the page: a workout opened in a sheet leads here too, and its stack knows no routes.
    private func link(_ page: some View, symbol: String, title: String) -> some View {
        NavigationLink(destination: page) { ForgeRow(systemImage: symbol, tint: ForgeColor.trainingAccent, title: title, plainMark: true) }.buttonStyle(.plain)
    }

    private func load() async {
        await model.loadMap(repo)
        await model.loadOwn(repo)
    }
    private func again() { Task { await load() } }
}
#endif
