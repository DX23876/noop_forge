#if os(iOS)
import SwiftUI
import StrandDesign

/// Settings › Today & Trends › Tab bar: which page stands between Training and Sleep (`AppTabs`), under the bar as it then
/// looks, and how the bar behaves. Nutrition stays one tap away on the You page while another page has its place.
struct FreeTabChoice: View {
    @AppStorage(AppTabs.storageKey) private var raw = ""
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachOn = false
    @AppStorage("noop.bottomBarAutoHide") private var hidesOnScroll = false
    @AppStorage("noop.tabSwipe") private var swipes = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let chosen = AppTabs.chosen(raw, coachOn: coachOn)
        SettingsListGroup(title: "Tab bar", info: Text("The page between Training and Sleep is yours to choose. While another page stands there, you find Nutrition behind the person at the top right.")) {
            ThemePreviewTabBar(selected: .nutrition, bottomInset: 6, free: chosen)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .padding(.vertical, NoopMetrics.space1)
            SettingsPreviewTiles(title: "Between Training and Sleep",
                                 options: AppTabs.choices(coachOn: coachOn).map { ($0, Text($0.tabTitle)) },
                                 selection: Binding(get: { chosen }, set: { raw = $0.rawValue }),
                                 columns: typeSize.isAccessibilitySize ? 2 : 3, height: 34) { page in
                Image(systemName: page.symbol)
                    .font(.system(size: 21, weight: .medium))
                    .symbolVariant(page == chosen ? .fill : .none)
                    .foregroundStyle(page == chosen ? ForgeColor.tabTint(page.forgeTab) : StrandPalette.textSecondary)
            }
            // The system minimises the bar to a pill on a scroll since iOS 26; below that there is nothing to switch.
            if #available(iOS 26.0, *) {
                SettingsToggleRow(icon: SettingsIcon("dock.rectangle", hue: .indigo), title: "Hide tab bar",
                                  caption: Text("It shrinks while you scroll down."), isOn: $hidesOnScroll)
            }
            // Off by default: a sideways swipe inside routines, charts or a carousel also changed the tab (tester report,
            // 2026-11-25). For those who want it back, at the risk of that.
            SettingsToggleRow(icon: SettingsIcon("hand.draw.fill", hue: .teal), title: "Swipe between tabs",
                              caption: Text("A sideways swipe opens the next tab."), isOn: $swipes)
        }
    }
}
#endif
