import SwiftUI
import StrandDesign

// MARK: - WatchRootView — the vertical page deck
//
// watchOS 10 layout: a vertical page TabView, each page with its own NavigationStack so a tile or a row
// pushes its detail page and the Digital Crown moves between pages. Four pages, in the order a day uses
// them: Today (rings, tiles, details), Log (quick entries and voice), Training (planned, routines,
// cardio, strength), Breathe (with Intervals). True black canvas throughout (Forge on the OLED).
struct WatchRootView: View {
    enum Page: String, Hashable, CaseIterable { case today, log, training, breathe }

    @State private var page: Page

    init(initialPage: Page = .today) {
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        TabView(selection: $page) {
            NavigationStack { WatchTodayView() }
                .tag(Page.today)
            NavigationStack { WatchLogView() }
                .tag(Page.log)
            NavigationStack { WatchTrainingView() }
                .tag(Page.training)
            NavigationStack { WatchBreathePage() }
                .tag(Page.breathe)
        }
        .tabViewStyle(.verticalPage)
        .containerBackground(ForgeWatchPalette.canvas, for: .tabView)
    }
}
