import SwiftUI

// MARK: - The page's glow and the tab bar
//
// Two optional groups of a theme (`pageGlow`, `tabBar` in `Themes/SCHEMA.md`). They change how the page's backdrop
// and the tab bar look, never their layout or the bar's shape. A theme without them draws exactly as before themes:
// no glow, the platform's own bar, no fade above it.

/// Per-tab colours of the page glow; a tab left out takes the glow's own colour.
public struct ThemePageGlowTabs: Hashable, Codable, Sendable {
    public let today, training, sleep, health, nutrition: ThemeColorPair?

    public init(today: ThemeColorPair? = nil, training: ThemeColorPair? = nil, sleep: ThemeColorPair? = nil,
                health: ThemeColorPair? = nil, nutrition: ThemeColorPair? = nil) {
        self.today = today
        self.training = training
        self.sleep = sleep
        self.health = health
        self.nutrition = nutrition
    }
}

/// A soft tinted wash from the top edge of a page: `color` at `opacity` there, gone at `height` (a share of the
/// screen's height).
public struct ThemePageGlow: Hashable, Codable, Sendable {
    public let color: ThemeColorPair
    public let height: Double
    public let opacity: Double
    public let tabs: ThemePageGlowTabs

    public init(color: ThemeColorPair, height: Double, opacity: Double, tabs: ThemePageGlowTabs = ThemePageGlowTabs()) {
        self.color = color
        self.height = height
        self.opacity = opacity
        self.tabs = tabs
    }

    private enum CodingKeys: String, CodingKey { case color, height, opacity, tabs }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(color: try c.decode(ThemeColorPair.self, forKey: .color),
                  height: try c.decode(Double.self, forKey: .height),
                  opacity: try c.decode(Double.self, forKey: .opacity),
                  tabs: try c.decodeIfPresent(ThemePageGlowTabs.self, forKey: .tabs) ?? ThemePageGlowTabs())
    }

    /// The glow's colour on a page of `tab`: the tab's own, or the glow's.
    public func color(forTab tab: KeyPath<ThemePageGlowTabs, ThemeColorPair?>) -> ThemeColorPair {
        tabs[keyPath: tab] ?? color
    }

    func clamped() -> ThemePageGlow {
        ThemePageGlow(color: color, height: min(max(height, ThemeLimits.glowHeight.lowerBound), ThemeLimits.glowHeight.upperBound),
                      opacity: min(max(opacity, 0), 1), tabs: tabs)
    }
}

/// The colour of the open tab and of every tint that names a tab: the theme's accent on every tab, or each area its own
/// (`ThemeChrome.tabSleep` and its neighbours, Colorful's).
public enum ThemeTabTint: String, Codable, Sendable, CaseIterable {
    case accent, areas
}

/// The tab bar's look. A nil opacity keeps the platform's own bar.
public struct ThemeTabBar: Hashable, Codable, Sendable {
    /// The bar's fill, the canvas at this opacity.
    public let fillOpacity: Double?
    /// The bar's hairline, `chrome.tabBarBorder` at this opacity.
    public let strokeOpacity: Double?
    /// How far above the bar a page fades into its canvas, in points; 0 for no fade.
    public let contentFade: Double
    /// The open tab's colour, and every tint that names a tab.
    public let tint: ThemeTabTint

    public init(fillOpacity: Double? = ThemeDefaults.TabBar.fillOpacity,
                strokeOpacity: Double? = ThemeDefaults.TabBar.strokeOpacity,
                contentFade: Double = ThemeDefaults.TabBar.contentFade, tint: ThemeTabTint = ThemeDefaults.TabBar.tint) {
        self.fillOpacity = fillOpacity
        self.strokeOpacity = strokeOpacity
        self.contentFade = contentFade
        self.tint = tint
    }

    private enum CodingKeys: String, CodingKey { case fillOpacity, strokeOpacity, contentFade, tint }

    /// Every key is optional; one left out takes the standard bar's.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ThemeDefaults.TabBar.self
        self.init(fillOpacity: try c.decodeIfPresent(Double.self, forKey: .fillOpacity) ?? d.fillOpacity,
                  strokeOpacity: try c.decodeIfPresent(Double.self, forKey: .strokeOpacity) ?? d.strokeOpacity,
                  contentFade: try c.decodeIfPresent(Double.self, forKey: .contentFade) ?? d.contentFade,
                  tint: try c.decodeIfPresent(ThemeTabTint.self, forKey: .tint) ?? d.tint)
    }

    /// The bar as it was drawn before themes.
    public static let standard = ThemeTabBar()

    public var isStandard: Bool { self == .standard }

    func clamped() -> ThemeTabBar {
        func unit(_ v: Double?) -> Double? { v.map { min(max($0, 0), 1) } }
        let fade = ThemeLimits.contentFade
        return ThemeTabBar(fillOpacity: unit(fillOpacity), strokeOpacity: unit(strokeOpacity), contentFade: min(max(contentFade, fade.lowerBound), fade.upperBound), tint: tint)
    }
}

extension Theme {
    /// The tab bar this theme draws: its own, or the standard bar.
    public var resolvedTabBar: ThemeTabBar { tabBar ?? .standard }
}
