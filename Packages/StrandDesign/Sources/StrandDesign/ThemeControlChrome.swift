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

    public static func apply() {
        #if canImport(UIKit) && !os(watchOS)
        let proxy = UISegmentedControl.appearance()
        // The segment's words in the theme's label face when the theme sets that role; the system face otherwise.
        let font = labelFont()
        let normal: [NSAttributedString.Key: Any]? = font.map { [.font: $0] }
        proxy.setTitleTextAttributes(normal, for: .normal)
        guard ThemeControls.active.buttons == .filledPill else {
            proxy.selectedSegmentTintColor = nil
            proxy.setTitleTextAttributes(normal, for: .selected)
            return
        }
        proxy.selectedSegmentTintColor = UIColor(StrandPalette.forgeAccent)
        var selected: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(StrandPalette.forgeOnAccent)]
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
