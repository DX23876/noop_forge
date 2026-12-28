#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore

/// Everything the wearer can arrange, back to how the app came: the top of Today, its tiles, cards and timeline, the free
/// tab, and the order and tiles of Training, Sleep and Health. Never data, and never what is a matter of look or feel
/// (theme, colours, rings, vibration). Android's twin is `ArrangementReset`; `Tools/test_free_tab.py` holds the stored
/// keys of the two against each other.
@MainActor enum ArrangementReset {
    static let plainKeys = [ThemeHeaderScores.storageKey, TodayScoreOrder.storageKey, AppTabs.storageKey, KeyMetricPrefs.columnsKey,
                            ForgeTodayWidgetStore.showsTimelineKey, ForgeTodayWidgetStore.belowTimelineKey,
                            ForgeVitalTileStore.columnsKey]

    static func run(_ defaults: UserDefaults = .standard) {
        plainKeys.forEach { defaults.removeObject(forKey: $0) }
        ForgeTodayWidgetStore.shared.startOver()
        ForgeVitalTileStore.shared.startOver()
        for page in [ForgePageLayoutStore.sleep, .training, .health] { page.update { $0 = .standard(page.page) } }
    }
}

/// Settings › Today & Trends, at the foot: the way back, asked once more before it runs.
struct ArrangementResetCard: View {
    @State private var asking = false

    var body: some View {
        SettingsListGroup(title: "Arrangement",
                          note: Text("You arrange each page on the page itself: hold a section there for a moment. Your data, your theme and all other settings stay as they are.")) {
            Button { asking = true } label: {
                Text("Reset the arrangement").foregroundStyle(StrandPalette.statusCritical)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .alert("Reset the arrangement?", isPresented: $asking) {
            Button("Reset", role: .destructive) {
                ArrangementReset.run()
                StrandHaptic.commit.play()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Today, the tab bar and the order of Training, Sleep and Health go back to how they came. Your data stays.")
        }
    }
}
#endif
