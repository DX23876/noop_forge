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
    /// The Today page's stack, so a ring tap and a tile push the same way.
    @State private var todayPath: [TodayDetail] = []
    @State private var launcher = WatchTrainingLauncher.shared

    /// Opens on `initialPage`, or without one on the page chosen on the phone (Settings › Apple Watch):
    /// the workout list unless the wearer picked Today.
    init(initialPage: Page? = nil) {
        let chosen = WatchLink.shared.workoutSettings.startPage == .today ? Page.today : Page.training
        _page = State(initialValue: initialPage ?? chosen)
    }

    var body: some View {
        TabView(selection: $page) {
            NavigationStack(path: $todayPath) { WatchTodayView(open: openToday) }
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
        // The Action button, Siri or a crash recovery asked for a workout: show the Training page.
        .onChange(of: launcher.wantsTrainingPage || launcher.hasSessionOnScreen, initial: true) { _, wants in
            if wants { page = .training }
        }
    }

    private func openToday(_ detail: TodayDetail) {
        todayPath.append(detail)
    }
}
