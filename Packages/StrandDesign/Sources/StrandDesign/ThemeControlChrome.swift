import SwiftUI
#if canImport(UIKit) && !os(watchOS)
import UIKit
#endif

/// The system controls SwiftUI draws through UIKit (a segmented `Picker`) take their chosen colour from the appearance
/// proxy, not from `.tint`. A theme with filled controls (`ThemeButtonFill.filledPill`) fills the chosen segment with its
/// accent and writes its label in `onAccent`; every other theme, and the shipped design, leaves the proxy unset, so the
/// system's grey segment stays exactly as before. `ThemeStore` applies it whenever the selection, the skin (the New design
/// switch) or the selected registered theme changes, so turning the design off gives the controls back the system look;
/// the tree is rebuilt with the profile (`noopForgeProfile`), so every control made after it takes the new colours.
public enum ThemeControlChrome {
    /// `apply()` on the main thread: now when called there, else as soon as the main queue runs.
    static func applyOnMain() {
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async { apply() } }
    }

    /// Whether the system switches, sliders and sheets wear the theme: its accent on a switch that is on and on a
    /// slider's filled track, its canvas behind a sheet's list. True in the new design under a theme with filled
    /// controls (Lumen) and under every theme the wearer made or imported; the five calm and colourful bundled themes
    /// and the shipped design keep the system's controls exactly as before.
    public static func dressesSystemControls(_ theme: ResolvedTheme = ThemeStore.current) -> Bool {
        NoopVisualStyle.skin == .forge && (theme.controls.buttons == .filledPill || !ThemeStore.isBundled(theme.id))
    }

    public static func apply() {
        #if canImport(UIKit) && !os(watchOS)
        // Switches and sliders: the theme's accent where the theme dresses them, the system's colours (nil) otherwise.
        // A control with its own `.tint` keeps it.
        let accent: UIColor? = dressesSystemControls() ? UIColor(StrandPalette.forgeAccent) : nil
        UISwitch.appearance().onTintColor = accent
        UISlider.appearance().minimumTrackTintColor = accent
        let proxy = UISegmentedControl.appearance()
        // The segment's words in the theme's label face when the theme sets that role; the system face otherwise.
        let font = labelFont()
        let normal: [NSAttributedString.Key: Any]? = font.map { [.font: $0] }
        proxy.setTitleTextAttributes(normal, for: .normal)
        guard ThemeSelection.isTinted else {
            proxy.selectedSegmentTintColor = nil
            proxy.setTitleTextAttributes(normal, for: .selected)
            return
        }
        proxy.selectedSegmentTintColor = UIColor(ThemeSelection.fill)
        var selected: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(ThemeSelection.ink)]
        if let font { selected[.font] = font }
        proxy.setTitleTextAttributes(selected, for: .selected)
        #endif
    }

    #if canImport(UIKit) && !os(watchOS)
    /// The label role's family at the segmented control's own size (13 points, grown with the text size), or nil while
    /// the theme leaves the role at its default, the shipped design draws, or the family is not installed.
    static func labelFont() -> UIFont? {
        guard NoopVisualStyle.skin == .forge, !ThemeFonts.isDefault(.label) else { return nil }
        let choice = ThemeFonts.choice(.label)
        guard let family = ThemeFonts.resolvedFamily(choice.family) else { return nil }
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: family,
            .traits: [UIFontDescriptor.TraitKey.weight: Self.uiWeight(choice.weight)],
        ])
        let size = UIFontMetrics(forTextStyle: .footnote).scaledValue(for: 13)
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func uiWeight(_ weight: ThemeFontWeight) -> UIFont.Weight {
        switch weight {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        }
    }
    #endif
}

public extension ThemeControlChrome {
    /// The colour a switch or slider with a colour of its own is tinted: the theme's accent where the theme dresses the
    /// system controls (`dressesSystemControls`), `standard` (the colour it was drawn in before) everywhere else.
    static func controlTint(_ standard: Color) -> Color {
        dressesSystemControls() ? StrandPalette.forgeAccent : standard
    }
}

public extension View {
    /// A switch or slider without a colour of its own in the theme's accent where the theme dresses the system controls
    /// (`ThemeControlChrome.dressesSystemControls`); everywhere else the view stays exactly as it was, with no tint set.
    @ViewBuilder
    func themeControlTint() -> some View {
        if ThemeControlChrome.dressesSystemControls() {
            tint(StrandPalette.forgeAccent)
        } else {
            self
        }
    }
}

/// How a chosen segment looks, apart from how the theme fills its buttons: a segment is a state and a button is an
/// action, so the two must not read alike. Under a theme with filled controls the choice is a tinted area with its words
/// in the accent; every other theme keeps the neutral raised thumb.
public enum ThemeSelection {
    /// The accent's share in the tinted area.
    public static let opacity: Double = 0.16

    public static var isTinted: Bool {
        NoopVisualStyle.skin == .forge && ThemeControls.active.buttons == .filledPill
    }
    public static var fill: Color { StrandPalette.forgeAccent.opacity(opacity) }
    public static var ink: Color { StrandPalette.forgeAccent }
}
