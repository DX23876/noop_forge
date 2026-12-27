#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// New loops from here, out of map data that lies on the phone (`LoopRoutes`, `RouteRegions`). While no map data is published the page
/// says so and offers nothing that cannot work.
///
/// Analysis migration required: no.
struct ForgeNewRoutesPage: View {
    /// The planned session a loop is wanted for; without one the wearer says what they want.
    var session: StudioSession?
    private let shelf = RegionShelf.shared
    @State private var search = LoopSearch()

    var body: some View {
        ForgePlainPage(title: AppPages.title(.newRoutes), tab: .training) {
            if let installed = shelf.installed {
                if installed.isEmpty, RouteRegionHost.list == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: RouteRegionHostText.notYet.words).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                        Text(verbatim: RouteRegionHostText.notYetNext.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                } else {
                    if !installed.isEmpty {
                        LoopWishCard(search: search, session: session)
                        LoopResults(search: search, session: session)
                    }
                    RegionsSection(shelf: shelf)
                }
            } else {
                ForgeStateLine(.loading()).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task { await shelf.read() }
    }
}
#endif
