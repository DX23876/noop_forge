#if os(iOS)
import SwiftUI
import UIKit
import StrandDesign

/// A page's foot fading into its canvas just above the tab bar, so a card does not run under the bar's edge. Only a
/// theme that asks for it (`ThemeTabBar.contentFade`, Lumen) draws one above the bar. Every other theme lets the page
/// run under the glass: in dark the glass hides it, in light words and bars showed through the tab labels (photo round
/// 2026-12-27), so there the canvas lies behind the bar's own strip and nothing changes above it.
struct ForgeTabBarFade: View {
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue
    /// Whether the new design is on; the shipped design keeps its own bar and no fade.
    var forge: Bool
    /// A page holds a bar of its own right above the tab bar (`footBar()`): only the tab bar's strip is filled, so the
    /// fade does not lie over that bar's buttons.
    var underFootBar = false
    @Environment(\.colorScheme) private var colorScheme
    /// How much of the page the canvas covers behind the light bar, and over how many points below its top edge it
    /// comes in: a trace of colour still moves under the glass, words do not.
    private static let lightCover: Double = 0.9
    private static let lightRise: CGFloat = 16
    /// A page without the tab bar has only the home indicator's inset below it and gets nothing.
    private static let barInset: CGFloat = 48

    var body: some View {
        let fade = forge ? CGFloat(NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.resolvedTabBar.contentFade) : 0
        if fade > 0 {
            // The reader keeps to the safe area, so it is told the bar's height (a reader that itself ignores the
            // safe area reads none, which left the fade behind the bar). The fade is then drawn taller than the
            // reader by that height: it ends where the bar begins and the canvas fills the bar's own strip.
            GeometryReader { proxy in
                let bar = proxy.safeAreaInsets.bottom
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if !underFootBar { ForgeFootFade() }
                    ForgeColor.canvas.frame(height: bar)
                }
                .frame(width: proxy.size.width, height: proxy.size.height + bar, alignment: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else if forge, colorScheme == .light {
            GeometryReader { proxy in
                let bar = proxy.safeAreaInsets.bottom
                if bar > Self.barInset {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [ForgeColor.canvas.opacity(0), ForgeColor.canvas.opacity(Self.lightCover)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: Self.lightRise)
                        ForgeColor.canvas.opacity(Self.lightCover)
                    }
                    .frame(width: proxy.size.width, height: bar)
                    .offset(y: proxy.size.height)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The fade itself, as high as the theme asks for and nothing under a theme without one. A page whose own button floats
/// above the tab bar puts it behind that button.
struct ForgeFootFade: View {
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue

    var body: some View {
        let fade = CGFloat(NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.resolvedTabBar.contentFade)
        if fade > 0 {
            LinearGradient(stops: [.init(color: ForgeColor.canvas.opacity(0), location: 0),
                                   .init(color: ForgeColor.canvas.opacity(0.55), location: 0.45),
                                   .init(color: ForgeColor.canvas.opacity(0.9), location: 0.8),
                                   .init(color: ForgeColor.canvas, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: fade)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// A tab's stack with the fade above its bar, and with the place its pages tell of a bar of their own (`footBar()`).
struct ForgeTabBarFadeHost: ViewModifier {
    var forge: Bool
    @StateObject private var bars = FootBars()

    func body(content: Content) -> some View {
        content
            .environment(\.footBars, bars)
            .overlay { ForgeTabBarFade(forge: forge, underFootBar: !bars.isEmpty) }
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

/// The platform bars dressed by the theme (`ThemeTabBar`): the tab bar's fill, its hairline and its label face,
/// and the face of the navigation titles. The chosen
/// tab keeps the platform's selection, tinted by the theme (`ForgeColor.tabTint`). The standard bar, every theme without a `tabBar` group, is the bar as it was set before themes.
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
        // The labels in the theme's caption face (Instrument Sans in Lumen); a theme whose caption is the
        // system's keeps the platform's label font.
        if forge, let font = labelFont(theme) {
            for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance,
                         appearance.compactInlineLayoutAppearance] {
                item.normal.titleTextAttributes[.font] = font
                item.selected.titleTextAttributes[.font] = font
            }
        }
        applyNavigationTitles(forge: forge, theme: theme)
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

    /// The system navigation bar's titles (the pages in sheets) in the theme's title face, so they do not stay in
    /// the system face beside a theme's own headings. A theme with the system face leaves the bar untouched.
    @MainActor
    private static func applyNavigationTitles(forge: Bool, theme: Theme) {
        let bar = UINavigationBar.appearance()
        let inline = forge ? uiFont(.title, theme: theme, style: .headline, size: 17) : nil
        let large = forge ? uiFont(.title, theme: theme, style: .largeTitle, size: 34) : nil
        bar.titleTextAttributes = inline.map { [.font: $0] }
        bar.largeTitleTextAttributes = large.map { [.font: $0] }
    }

    /// The tab label in the theme's caption face at the bar's own size, nil while the caption is the system's.
    private static func labelFont(_ theme: Theme) -> UIFont? {
        uiFont(.caption, theme: theme, style: .caption2, size: 10)
    }

    /// A theme role as a UIKit font at `size` points, scaled with `style`; nil while the role is the system's.
    private static func uiFont(_ role: ThemeFonts.Role, theme: Theme, style: UIFont.TextStyle,
                               size: CGFloat) -> UIFont? {
        guard !ThemeFonts.isDefault(role, theme: theme) else { return nil }
        let choice = ThemeFonts.choice(role, theme: theme)
        guard let family = ThemeFonts.resolvedFamily(choice.family) else { return nil }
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
        return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: size))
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
