import WidgetKit
import SwiftUI
import StrandDesign

/// The selected theme as the widget extension draws it. The app mirrors the design switch and the theme id into the
/// App Group (`ForgeDesignPrefs.mirrorToAppGroup`) and reloads every timeline when either moves; the bundle applies
/// them before the first widget is drawn. Colours, figure and label fonts and corner radii come from the theme's
/// tokens; layouts stay the widgets' own. The wearer's own themes come from their files in the App Group
/// (`UserThemeFiles`).
enum WidgetTheme {
    /// Reads the mirrored switch and theme id and sets the shared design state the tokens resolve through.
    static func applyStored() {
        // The wearer's own themes, from the App Group's files (read again only when one changed), so an own theme
        // that is chosen draws here too.
        UserFontStore.registerAll()
        UserThemeFiles.registerAll()
        let group = UserDefaults(suiteName: WatchScoreSnapshot.appGroupId)
        let on = group?.bool(forKey: WatchScoreSnapshot.forgeDesignKey) ?? false
        NoopVisualStyle.skin = on ? .forge : .standard
        NoopVisualStyle.forgeProfile = NoopVisualStyle.ForgeColorProfile.resolve(
            group?.string(forKey: NoopVisualStyle.ForgeColorProfile.storageKey))
    }

    /// Whether the new design draws the widgets.
    static var isForge: Bool { NoopVisualStyle.skin == .forge }

    /// The theme the widgets draw with: the chosen one in the new design, the default one otherwise.
    static var theme: Theme { isForge ? ThemeStore.active : ThemeStore.fallback }

    /// The appearance a theme made for one appearance forces (Lumen dark); nil follows the system.
    static var forcedScheme: ColorScheme? { theme.scheme.colorScheme }

    // MARK: Colours

    static var canvas: Color { NoopVisualStyle.canvas }
    static var surface: Color { NoopVisualStyle.surface }
    static var text: Color { NoopVisualStyle.themed(\.primaryText) }
    static var secondary: Color { NoopVisualStyle.themed(\.secondaryText) }
    static var tertiary: Color { NoopVisualStyle.themed(\.tertiaryText) }
    static var accent: Color { StrandPalette.accent }
    /// Charge, Effort and Rest: the theme's in the new design (as the app's `ForgeColor`), the chart style's otherwise.
    static var charge: Color { isForge ? NoopVisualStyle.themed(\.charge) : StrandPalette.chargeColor }
    static var effort: Color { isForge ? NoopVisualStyle.themed(\.effort) : StrandPalette.effortColor }
    static var rest: Color { isForge ? NoopVisualStyle.themed(\.rest) : StrandPalette.restColor }

    // MARK: Radii

    /// A tile inside a widget, at the theme's card radius.
    static var cardRadius: CGFloat { CGFloat(theme.radii.card) }

    // MARK: Fonts

    /// A role at a fixed size. A role the theme leaves at its default draws exactly the system face the call site
    /// asked for; a themed role takes the theme's family (a bundled face once `ThemeFonts.registerBundled()` ran).
    static func font(_ role: ThemeFonts.Role, size: CGFloat, weight: Font.Weight,
                     design: Font.Design = .default) -> Font {
        ThemeFonts.font(role, size: size, weight: weight, defaultDesign: design, theme: theme)
    }

    /// The main figure of a home screen widget.
    static let smallFigure: CGFloat = 30, mediumFigure: CGFloat = 34

    /// A figure in the theme's own weight for its size, light where it is large, as the app writes it.
    static func figure(_ size: CGFloat) -> Font {
        font(.figure, size: size, weight: ThemeFonts.figureWeight(size: size, theme: theme).fontWeight, design: .rounded)
            .monospacedDigit()
    }

    /// The same for a figure that carries its unit ("7 h 21 min", "82 bpm"): the unit at half the size, in grey.
    static func figureText(_ value: String, _ size: CGFloat) -> Text {
        .figure(value, font: figure(size), unitFont: font(.figure, size: max(11, size / 2), weight: .regular, design: .rounded),
                unitColor: secondary)
    }
}

extension View {
    /// Reads the mirrored theme again and forces the appearance of a theme made for one appearance, on the content
    /// and the container background. Put it outermost, after `.containerBackground`, so both see it.
    ///
    /// The extension process outlives a reload, so the bundle's own read at launch would keep the old theme after the
    /// app switched it; reading here, where each timeline entry's view is built, picks the switch up on that reload.
    @ViewBuilder
    func widgetThemeScheme() -> some View {
        let _ = WidgetTheme.applyStored()
        if let scheme = WidgetTheme.forcedScheme {
            environment(\.colorScheme, scheme)
        } else {
            self
        }
    }
}
