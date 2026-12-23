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

/// How the chosen tab is marked: the platform's own way, or a filled accent pill with onAccent ink.
public enum ThemeTabPill: String, Codable, Sendable, CaseIterable {
    case plain, accent
}

/// The tab bar's look. A nil opacity keeps the platform's own bar.
public struct ThemeTabBar: Hashable, Codable, Sendable {
    /// The bar's fill, the canvas at this opacity.
    public let fillOpacity: Double?
    /// The bar's hairline, `chrome.tabBarBorder` at this opacity.
    public let strokeOpacity: Double?
    public let selectedPill: ThemeTabPill
    /// How far above the bar a page fades into its canvas, in points; 0 for no fade.
    public let contentFade: Double

    public init(fillOpacity: Double? = nil, strokeOpacity: Double? = nil, selectedPill: ThemeTabPill = .plain,
                contentFade: Double = 0) {
        self.fillOpacity = fillOpacity
        self.strokeOpacity = strokeOpacity
        self.selectedPill = selectedPill
        self.contentFade = contentFade
    }

    private enum CodingKeys: String, CodingKey { case fillOpacity, strokeOpacity, selectedPill, contentFade }

    /// Every key is optional; one left out takes the standard bar's.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(fillOpacity: try c.decodeIfPresent(Double.self, forKey: .fillOpacity),
                  strokeOpacity: try c.decodeIfPresent(Double.self, forKey: .strokeOpacity),
                  selectedPill: try c.decodeIfPresent(ThemeTabPill.self, forKey: .selectedPill) ?? .plain,
                  contentFade: try c.decodeIfPresent(Double.self, forKey: .contentFade) ?? 0)
    }

    /// The bar as it was drawn before themes.
    public static let standard = ThemeTabBar()

    public var isStandard: Bool { self == .standard }

    func clamped() -> ThemeTabBar {
        func unit(_ v: Double?) -> Double? { v.map { min(max($0, 0), 1) } }
        let fade = ThemeLimits.contentFade
        return ThemeTabBar(fillOpacity: unit(fillOpacity), strokeOpacity: unit(strokeOpacity), selectedPill: selectedPill,
                           contentFade: min(max(contentFade, fade.lowerBound), fade.upperBound))
    }
}

extension Theme {
    /// The tab bar this theme draws: its own, or the standard bar.
    public var resolvedTabBar: ThemeTabBar { tabBar ?? .standard }
}
