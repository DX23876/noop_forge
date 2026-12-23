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
            // The bar is the page's bottom safe area. The reader reaches the screen's bottom edge whatever frame
            // the page has (a ScrollView's already runs under the bar, a fixed page's stops above it) and is still
            // told the bar's height, so the fade always ends where the bar begins and the canvas fills the bar's
            // own height below it. The earlier version faded inside the page's frame, which for a scrolling page
            // lay wholly behind the bar and never showed (photo round 2026-12-23).
            GeometryReader { proxy in
                let bar = proxy.safeAreaInsets.bottom
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    LinearGradient(stops: [.init(color: ForgeColor.canvas.opacity(0), location: 0),
                                           .init(color: ForgeColor.canvas.opacity(0.55), location: 0.45),
                                           .init(color: ForgeColor.canvas.opacity(0.9), location: 0.8),
                                           .init(color: ForgeColor.canvas, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: fade)
                    ForgeColor.canvas.frame(height: bar)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The backdrop of a page that is the root of a sheet: the canvas, and under a theme with a page glow
/// (`ThemePageGlow`, Lumen) a faint version of it. A theme without a glow draws the plain canvas, as before.
struct ForgeSheetBackdrop: View {
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue
    var tab: ForgeTab = .today

    var body: some View {
        ZStack(alignment: .top) {
            ForgeColor.canvas
            if let glow = NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.pageGlow {
                ForgePageGlow(glow: glow, tab: tab, strength: ForgePageGlow.sheetStrength)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// One look for the tab shell's sheets: every page inside learns it is on a sheet (`forgeSheet`), so its
    /// backdrop (`ForgeBackground`) draws the theme's glow faintly, as the sheet roots do (`ForgeSheetBackdrop`).
    /// The sheet's own system background stays: the pages cover it, and a conditional `presentationBackground`
    /// would rebuild the sheet (and lose its scroll position) when the theme is switched from inside it. A theme
    /// without a glow draws exactly as before.
    func forgeSheetChrome(forge: Bool) -> some View { environment(\.forgeSheet, forge) }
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
            // The chosen tab sits on a filled accent pill with onAccent ink. iOS 26's bar fills its own selection
            // capsule with this tint; earlier systems draw no capsule of their own, so they get the pill as the
            // selection image (same items, order, taps and accessibility: only the platform bar's look changes).
            appearance.selectionIndicatorTintColor = UIColor(ForgeColor.accent) // theme-ok: bridges a theme token to UIKit
            if #unavailable(iOS 26.0) {
                appearance.selectionIndicatorImage = pillImage()
            }
            let ink = UIColor(ForgeColor.onAccent) // theme-ok: bridges a theme token to UIKit
            for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance,
                         appearance.compactInlineLayoutAppearance] {
                item.selected.iconColor = ink
                item.selected.titleTextAttributes[.foregroundColor] = ink
            }
        }
        // The labels in the theme's caption face (Instrument Sans in Lumen); a theme whose caption is the
        // system's keeps the platform's label font.
        if forge, let font = labelFont(theme) {
            for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance,
                         appearance.compactInlineLayoutAppearance] {
                item.normal.titleTextAttributes[.font] = font
                item.selected.titleTextAttributes[.font] = font
            }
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

    /// The chosen tab's pill for systems whose bar draws no selection capsule (before iOS 26): a rounded shape
    /// inset in the item, a template tinted by `selectionIndicatorTintColor`, stretched only across its middle.
    private static func pillImage() -> UIImage {
        let size = CGSize(width: 64, height: 49)
        let pill = CGRect(x: 6, y: 5, width: size.width - 12, height: size.height - 10)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.black.setFill() // theme-ok: a template mask, coloured by the selection tint
            UIBezierPath(roundedRect: pill, cornerRadius: pill.height / 2).fill()
        }
        let cap = pill.height / 2 + 6
        return image.withRenderingMode(.alwaysTemplate)
            .resizableImage(withCapInsets: UIEdgeInsets(top: 22, left: cap, bottom: 22, right: cap), resizingMode: .stretch)
    }

    /// The tab label in the theme's caption face at the bar's own size, nil while the caption is the system's.
    private static func labelFont(_ theme: Theme) -> UIFont? {
        guard !ThemeFonts.isDefault(.caption, theme: theme) else { return nil }
        let choice = ThemeFonts.choice(.caption, theme: theme)
        guard let family = ThemeFonts.resolvedFamily(choice.family) else { return nil }
        let size = UIFontMetrics(forTextStyle: .caption2).scaledValue(for: 10)
        let weight: UIFont.Weight
        switch choice.weight {
        case .ultraLight: weight = .ultraLight
        case .thin: weight = .thin
        case .light: weight = .light
        case .regular: weight = .regular
        case .medium: weight = .medium
        case .semibold: weight = .semibold
        case .bold: weight = .bold
        case .heavy: weight = .heavy
        case .black: weight = .black
        }
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: family,
            .traits: [UIFontDescriptor.TraitKey.weight: weight]
        ])
        return UIFont(descriptor: descriptor, size: size)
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
