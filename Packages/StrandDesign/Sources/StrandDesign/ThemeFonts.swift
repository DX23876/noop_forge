import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Fonts by theme role. A role names a family; three names stand for the system faces (`system`,
/// `system-rounded`, `system-serif`), any other is an installed family. A family that is not installed falls back
/// to the system face of the role's default design, so a theme never draws in a missing font.
public enum ThemeFonts {
    public static let systemFamily = "system"
    public static let systemRoundedFamily = "system-rounded"
    public static let systemSerifFamily = "system-serif"

    /// The roles a theme can set, by name, for code that addresses one generically (an editor, a preview).
    public enum Role: String, CaseIterable, Sendable {
        case figure, title, section, headline, body, label, caption, editorial
    }

    /// Registers the fonts that ship inside the app, so a theme can name them.
    ///
    /// Not built yet: the curated font set and its licence files are a later step of the theme engine
    /// (`docs/fork/design/THEME_ENGINE_PLAN.md`, decision 9). Until then every non-system family a theme names
    /// falls back through `isInstalled(_:)`. Call it once at launch, before the first frame, when it exists.
    public static func registerBundled() {}

    /// Whether `family` can be drawn: a system face always, any other only when the system lists it.
    public static func isInstalled(_ family: String) -> Bool {
        if isSystem(family) { return true }
        return installedFamilies.contains(family)
    }

    static func isSystem(_ family: String) -> Bool {
        family == systemFamily || family == systemRoundedFamily || family == systemSerifFamily
    }

    private static let installedFamilies: Set<String> = {
        #if canImport(UIKit)
        return Set(UIFont.familyNames)
        #elseif canImport(AppKit)
        return Set(NSFontManager.shared.availableFontFamilies)
        #else
        return []
        #endif
    }()

    /// The system design a family stands for, or the role's own default design when the family is not drawable.
    static func design(for family: String, fallback: Font.Design) -> Font.Design {
        switch family {
        case systemFamily: return .default
        case systemRoundedFamily: return .rounded
        case systemSerifFamily: return .serif
        default: return fallback
        }
    }

    /// The role's design when its own family cannot be drawn: that of its default.
    static func fallbackDesign(_ role: Role) -> Font.Design {
        design(for: defaultRole(role).family, fallback: .default)
    }

    public static func role(_ role: Role, in fonts: ThemeFontSet) -> ThemeFontRole {
        switch role {
        case .figure: return fonts.figure
        case .title: return fonts.title
        case .section: return fonts.section
        case .headline: return fonts.headline
        case .body: return fonts.body
        case .label: return fonts.label
        case .caption: return fonts.caption
        case .editorial: return fonts.editorial
        }
    }

    public static func defaultRole(_ role: Role) -> ThemeFontRole { self.role(role, in: ThemeCatalog.defaultFonts) }

    /// Whether the active theme leaves this role as the code drew it before themes.
    public static func isDefault(_ role: Role, theme: Theme = ThemeStore.active) -> Bool {
        self.role(role, in: theme.fonts) == defaultRole(role)
    }

    /// The tracking the active theme gives a role, in points (zero for every bundled role but a themed one).
    public static func tracking(_ role: Role, theme: Theme = ThemeStore.active) -> CGFloat {
        CGFloat(self.role(role, in: theme.fonts).tracking)
    }

    /// The base point size of a text style at the default text size, for a custom face that scales with it.
    static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline: return 17
        case .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        default: return 17
        }
    }

    /// A role at a text style. `defaultWeight` and `defaultDesign` are what the call site drew before themes: a
    /// role the theme leaves at its default draws exactly that; a themed role takes its family and weight.
    public static func font(_ role: Role, style: Font.TextStyle, defaultWeight: Font.Weight,
                            defaultDesign: Font.Design = .default, theme: Theme = ThemeStore.active) -> Font {
        let r = self.role(role, in: theme.fonts)
        guard r != defaultRole(role) else {
            return .system(style, design: defaultDesign, weight: defaultWeight)
        }
        if !isSystem(r.family), isInstalled(r.family) {
            return Font.custom(r.family, size: baseSize(style), relativeTo: style).weight(r.weight.fontWeight)
        }
        return .system(style, design: design(for: r.family, fallback: fallbackDesign(role)), weight: r.weight.fontWeight)
    }

    /// A role at a fixed point size (already scaled by the caller), with the weight the call site asks for.
    public static func font(_ role: Role, size: CGFloat, weight: Font.Weight,
                            defaultDesign: Font.Design = .default, theme: Theme = ThemeStore.active) -> Font {
        let r = self.role(role, in: theme.fonts)
        let isDefault = r == defaultRole(role)
        let family = isDefault ? defaultRole(role).family : r.family
        if !isSystem(family), isInstalled(family) {
            return Font.custom(family, fixedSize: size).weight(weight)
        }
        let design = isDefault ? defaultDesign : self.design(for: family, fallback: fallbackDesign(role))
        return .system(size: size, weight: weight, design: design)
    }

    /// A figure's weight at `size` points: the theme's figure weight from 40 points up, one step heavier from 24,
    /// two below that (the default light gives light, regular and medium, as before themes).
    public static func figureWeight(size: CGFloat, theme: Theme = ThemeStore.active) -> ThemeFontWeight {
        let w = theme.fonts.figure.weight
        return size >= 40 ? w : size >= 24 ? w.stepped(1) : w.stepped(2)
    }
}
