#if os(iOS)
import SwiftUI
import UIKit
import StrandDesign

/// A page's foot fading into its canvas just above the tab bar, so a card does not run under the bar's edge. Only a
/// theme that asks for it (`ThemeTabBar.contentFade`, Lumen) draws one; every other theme draws nothing here.
struct ForgeTabBarFade: View {
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue
    /// Whether the new design is on; the shipped design keeps its own bar and no fade.
    var forge: Bool

    var body: some View {
        let fade = forge ? CGFloat(NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.resolvedTabBar.contentFade) : 0
        if fade > 0 {
            // The page ends where the bar begins (the bar is the page's bottom safe area): the fade rises from there,
            // and the canvas fills the bar's own height below it.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                LinearGradient(colors: [ForgeColor.canvas.opacity(0), ForgeColor.canvas], startPoint: .top, endPoint: .bottom)
                    .frame(height: fade)
                ForgeColor.canvas.frame(height: 0).ignoresSafeArea(edges: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The platform tab bar dressed by the theme (`ThemeTabBar`): its fill, its hairline and the chosen tab's pill. The
/// standard bar, every theme without a `tabBar` group, is the bar as it was set before themes.
enum ForgeTabBarAppearance {
    @MainActor
    static func apply(forge: Bool) {
        let theme = ThemeStore.active
        let bar = forge ? theme.resolvedTabBar : .standard
        let appearance = UITabBarAppearance()
        appearance.selectionIndicatorTintColor = .clear
        if let fill = bar.fillOpacity {
            appearance.configureWithTransparentBackground()
            appearance.backgroundColor = faded(ForgeColor.canvas, fill)
        }
        if let stroke = bar.strokeOpacity {
            appearance.shadowColor = faded(theme.resolvedChrome.tabBarBorder.color, stroke)
        }
        if bar.selectedPill == .accent {
            // The chosen tab sits on an accent pill. The platform bar draws its own selection shape, so the pill is
            // the accent laid faintly under the symbol, which keeps the accent symbol readable on every system.
            appearance.selectionIndicatorTintColor = faded(ForgeColor.accent, 0.24)
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        // Bars already on screen keep the appearance they were made with; hand them the new one.
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                for tabBar in tabBars(in: window) {
                    tabBar.standardAppearance = appearance
                    tabBar.scrollEdgeAppearance = appearance
                }
            }
        }
    }

    /// `color` at `alpha` of its own opacity, resolved per appearance.
    private static func faded(_ color: Color, _ alpha: Double) -> UIColor {
        let base = UIColor(color) // theme-ok: bridges a theme token to UIKit
        return UIColor { trait in
            let resolved = base.resolvedColor(with: trait)
            return resolved.withAlphaComponent(resolved.cgColor.alpha * CGFloat(alpha))
        }
    }

    private static func tabBars(in view: UIView) -> [UITabBar] {
        if let bar = view as? UITabBar { return [bar] }
        return view.subviews.flatMap(tabBars(in:))
    }
}
#endif
