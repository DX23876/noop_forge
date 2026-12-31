#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// A route by distance or time: new loops out of map data that lies on the phone (`LoopRoutes`, `RouteRegions`), without any the wearer's
/// own ways. While no map data is published the page says so and offers a loop set by hand as well.
///
/// Analysis migration required: no.
struct ForgeNewRoutesPage: View {
    /// The planned session a loop is wanted for; without one the wearer says what they want.
    var session: StudioSession?
    private let shelf = RegionShelf.shared
    @State private var search = LoopSearch()
    @State private var plans = false

    var body: some View {
        ForgePlainPage(title: AppPages.title(.newRoutes), tab: .training) {
            if let installed = shelf.installed {
                if installed.isEmpty, RouteRegionHost.list == nil {
                    RoutePhotoCard(photo: "routePhoto_loop", title: String(localized: "Set your loop yourself"),
                                   line: String(localized: "Two or three points are enough. Forge closes the loop and tells you how long it is."))
                    ForgeCardButtons(first: AppPages.title(.planRoute), tint: ForgeColor.trainingAccent) { plans = true }
                    LoopWishCard(search: search, session: session, hasMap: false)
                    LoopResults(search: search, session: session, hasMap: false)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: RouteRegionHostText.notYet.words).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                        Text(verbatim: RouteRegionHostText.notYetNext.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                } else {
                    LoopWishCard(search: search, session: session, hasMap: !installed.isEmpty)
                    LoopResults(search: search, session: session, hasMap: !installed.isEmpty)
                    RegionsSection(shelf: shelf)
                }
            } else {
                ForgeStateLine(.loading()).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .navigationDestination(isPresented: $plans) { PlanRoutePage(shape: .loop) }
        .task { await shelf.read() }
    }
}
#endif
