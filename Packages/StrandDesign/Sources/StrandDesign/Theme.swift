import SwiftUI

// MARK: - Themes
//
// A theme is data: colours, fonts, radii, spacing, card and ring style, nothing about layout. The bundled themes
// live as JSON in `Packages/StrandDesign/Themes/` (schema in `SCHEMA.md` there) and reach this package through
// `Generated/ThemeCatalog.swift`, written by `Tools/gen_themes.py`. Android reads the same files through its own
// generated `ThemeCatalog.kt`. Every type here is Codable so a later import and export can use them as they are.

/// One colour for the light and the dark appearance, as `#RRGGBB` or `#RRGGBBAA`.
public struct ThemeColorPair: Hashable, Codable, Sendable {
    public let light: String
    public let dark: String

    public init(light: String, dark: String) {
        self.light = light
        self.dark = dark
    }

    /// A `Color` that follows the appearance it is drawn in.
    public var color: Color { Color(light: light, dark: dark) }
}

/// The appearance a theme draws in: a theme made for one appearance forces it, `system` follows the wearer's choice.
public enum ThemeScheme: String, Codable, Sendable, CaseIterable {
    case light, dark, system

    /// The scheme to force, nil to follow the Appearance setting.
    public var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

/// A theme's colours. A nil accent follows the wearer's accent choice, as the Colorful profile always has.
public struct ThemeColors: Hashable, Codable, Sendable {
    public let canvas, surface, surfaceTop, surfaceBottom, inset, border, borderHighlight, divider: ThemeColorPair
    public let accent: ThemeColorPair?
    public let onAccent: ThemeColorPair?
    public let primaryText, secondaryText, tertiaryText: ThemeColorPair
    public let charge, effort, rest, chargeInk, effortInk, restInk: ThemeColorPair

    public init(canvas: ThemeColorPair, surface: ThemeColorPair, surfaceTop: ThemeColorPair, surfaceBottom: ThemeColorPair,
                inset: ThemeColorPair, border: ThemeColorPair, borderHighlight: ThemeColorPair, divider: ThemeColorPair,
                accent: ThemeColorPair?, onAccent: ThemeColorPair?,
                primaryText: ThemeColorPair, secondaryText: ThemeColorPair, tertiaryText: ThemeColorPair,
                charge: ThemeColorPair, effort: ThemeColorPair, rest: ThemeColorPair,
                chargeInk: ThemeColorPair, effortInk: ThemeColorPair, restInk: ThemeColorPair) {
        self.canvas = canvas
        self.surface = surface
        self.surfaceTop = surfaceTop
        self.surfaceBottom = surfaceBottom
        self.inset = inset
        self.border = border
        self.borderHighlight = borderHighlight
        self.divider = divider
        self.accent = accent
        self.onAccent = onAccent
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.tertiaryText = tertiaryText
        self.charge = charge
        self.effort = effort
        self.rest = rest
        self.chargeInk = chargeInk
        self.effortInk = effortInk
        self.restInk = restInk
    }
}

/// A font weight by name, from ultra light to black.
public enum ThemeFontWeight: String, Codable, Sendable, CaseIterable {
    case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black

    public var fontWeight: Font.Weight {
        switch self {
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

    /// The CSS-style number, 100 to 900.
    public var numeric: Int { (Self.allCases.firstIndex(of: self) ?? 3) * 100 + 100 }

    /// This weight `steps` names heavier (negative: lighter), held inside the scale.
    public func stepped(_ steps: Int) -> ThemeFontWeight {
        let all = Self.allCases
        let index = (all.firstIndex(of: self) ?? 3) + steps
        return all[min(max(index, 0), all.count - 1)]
    }
}

/// One named role of the type: which family, at which weight, with how much tracking (points).
public struct ThemeFontRole: Hashable, Codable, Sendable {
    public let family: String
    public let weight: ThemeFontWeight
    public let tracking: Double

    public init(family: String, weight: ThemeFontWeight, tracking: Double) {
        self.family = family
        self.weight = weight
        self.tracking = tracking
    }
}

/// The roles a theme sets. Sizes stay with the call sites (Dynamic Type text styles); a theme picks the face.
public struct ThemeFontSet: Hashable, Codable, Sendable {
    /// Ring and card figures. Figures under 40 points draw one weight heavier, under 24 two.
    public let figure: ThemeFontRole
    /// A tab's header title and large titles.
    public let title: ThemeFontRole
    /// A section's title on a page.
    public let section: ThemeFontRole
    /// A card's title.
    public let headline: ThemeFontRole
    /// Running text in a card.
    public let body: ThemeFontRole
    /// A row's name, an over-date, a short label.
    public let label: ThemeFontRole
    /// Captions, units, axis marks.
    public let caption: ThemeFontRole
    /// Longer editorial text (a note, a coach line).
    public let editorial: ThemeFontRole

    public init(figure: ThemeFontRole, title: ThemeFontRole, section: ThemeFontRole, headline: ThemeFontRole,
                body: ThemeFontRole, label: ThemeFontRole, caption: ThemeFontRole, editorial: ThemeFontRole) {
        self.figure = figure
        self.title = title
        self.section = section
        self.headline = headline
        self.body = body
        self.label = label
        self.caption = caption
        self.editorial = editorial
    }
}

/// Corner radii in points.
public struct ThemeRadii: Hashable, Codable, Sendable {
    /// Every card.
    public let card: Double
    /// A filled block inside a card.
    public let inner: Double
    /// A field, a segmented control, a menu.
    public let control: Double
    /// A button that is not a capsule.
    public let button: Double
    /// A large panel or sheet.
    public let panel: Double

    public init(card: Double, inner: Double, control: Double, button: Double, panel: Double) {
        self.card = card
        self.inner = inner
        self.control = control
        self.button = button
        self.panel = panel
    }
}

/// The three spacing tokens; every other spacing stays a number at its call site.
public struct ThemeSpacing: Hashable, Codable, Sendable {
    /// The page's side margin.
    public let gutter: Double
    /// Inside a card.
    public let cardPadding: Double
    /// Between two cards.
    public let cardGap: Double

    public init(gutter: Double, cardPadding: Double, cardGap: Double) {
        self.gutter = gutter
        self.cardPadding = cardPadding
        self.cardGap = cardGap
    }
}

/// A white gradient laid over a card's fill, top to bottom, for glass over a picture.
public struct ThemeGlass: Hashable, Codable, Sendable {
    public let top: Double
    public let bottom: Double

    public init(top: Double, bottom: Double) {
        self.top = top
        self.bottom = bottom
    }
}

/// How a card is drawn around its fill.
public struct ThemeCardStyle: Hashable, Codable, Sendable {
    /// A flat white rim at `borderOpacity`, zero for none.
    public let borderWidth: Double
    public let borderOpacity: Double
    /// The soft light-mode shadows under a card.
    public let shadow: Bool
    /// The top-lit rim that fades out down the card.
    public let topHighlight: Bool
    public let glass: ThemeGlass?

    public init(borderWidth: Double, borderOpacity: Double, shadow: Bool, topHighlight: Bool, glass: ThemeGlass?) {
        self.borderWidth = borderWidth
        self.borderOpacity = borderOpacity
        self.shadow = shadow
        self.topHighlight = topHighlight
        self.glass = glass
    }
}

public enum ThemeRingCap: String, Codable, Sendable, CaseIterable {
    case round, butt

    public var lineCap: CGLineCap { self == .round ? .round : .butt }
}

/// How the score rings are drawn.
public struct ThemeRingStyle: Hashable, Codable, Sendable {
    /// A white track at this opacity; nil keeps the design's own track colour.
    public let trackOpacity: Double?
    public let cap: ThemeRingCap
    /// The ring's stroke against the size its call site asks for.
    public let thickness: Double

    public init(trackOpacity: Double?, cap: ThemeRingCap, thickness: Double) {
        self.trackOpacity = trackOpacity
        self.cap = cap
        self.thickness = thickness
    }

    /// The rings as each call site drew them before themes: its own track, its own ends, its own stroke. The five
    /// older profiles carry exactly this, so a ring under them draws as it did.
    public static let standard = ThemeRingStyle(trackOpacity: nil, cap: .round, thickness: 1)

    /// The style rings draw with now: the active theme's in the new design, the standard one in the shipped design.
    public static var active: ThemeRingStyle { NoopVisualStyle.skin == .forge ? ThemeStore.active.ring : .standard }

    public var isStandard: Bool { self == .standard }

    /// The stroke for a ring whose call site asks for `base` points.
    public func lineWidth(_ base: CGFloat) -> CGFloat { base * CGFloat(thickness) }

    /// The ends of a ring whose call site draws `own`: kept under the standard style, the theme's otherwise.
    public func lineCap(_ own: CGLineCap = .round) -> CGLineCap { isStandard ? own : cap.lineCap }

    /// The track behind a ring whose call site draws `own`: kept unless the theme sets a white track.
    public func track(_ own: Color) -> Color { trackOpacity.map { Color.white.opacity($0) } ?? own }

    /// The arc's stroke: the themed width and ends.
    public func stroke(_ base: CGFloat, cap own: CGLineCap = .round) -> StrokeStyle {
        StrokeStyle(lineWidth: lineWidth(base), lineCap: lineCap(own))
    }
}

/// The faint colour at the top of a plain page, one per area, and the Energy page's own.
public struct ThemeWashes: Hashable, Codable, Sendable {
    public let today, training, sleep, health, nutrition, energy: ThemeColorPair

    public init(today: ThemeColorPair, training: ThemeColorPair, sleep: ThemeColorPair, health: ThemeColorPair,
                nutrition: ThemeColorPair, energy: ThemeColorPair) {
        self.today = today
        self.training = training
        self.sleep = sleep
        self.health = health
        self.nutrition = nutrition
        self.energy = energy
    }

    /// Washes for a theme that brings none: each area's colour laid faintly over the canvas (Today the accent, or
    /// Rest without one; Training, Nutrition and Energy Effort; Sleep Rest; Health Charge).
    public static func derived(from colors: ThemeColors, amount: Double = 0.14) -> ThemeWashes {
        func wash(_ hue: ThemeColorPair) -> ThemeColorPair { colors.canvas.mixed(with: hue, amount: amount) }
        return ThemeWashes(today: wash(colors.accent ?? colors.rest), training: wash(colors.effort),
                           sleep: wash(colors.rest), health: wash(colors.charge), nutrition: wash(colors.effort),
                           energy: wash(colors.effort))
    }
}

extension ThemeColorPair {
    /// This colour with `amount` of `other` laid over it, opaque, per appearance (alpha is composited away).
    public func mixed(with other: ThemeColorPair, amount: Double) -> ThemeColorPair {
        ThemeColorPair(light: Self.mix(light, other.light, amount), dark: Self.mix(dark, other.dark, amount))
    }

    static func rgba(_ hex: String) -> (Double, Double, Double, Double) {
        let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let v = UInt64(s, radix: 16) ?? 0
        if s.count == 8 {
            return (Double((v >> 24) & 0xFF) / 255, Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255,
                    Double(v & 0xFF) / 255)
        }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255, 1)
    }

    static func mix(_ base: String, _ over: String, _ amount: Double) -> String {
        let b = rgba(base), o = rgba(over)
        let a = min(max(amount, 0), 1) * o.3
        func channel(_ x: Double, _ y: Double) -> Int { Int(((x * (1 - a) + y * a) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channel(b.0, o.0), channel(b.1, o.1), channel(b.2, o.2))
    }
}

/// One theme.
public struct Theme: Hashable, Codable, Sendable, Identifiable {
    public let id: String
    /// The theme's own name. It is a name, not a sentence: pickers show their localised label for bundled themes.
    public let name: String
    public let scheme: ThemeScheme
    public let colors: ThemeColors
    public let fonts: ThemeFontSet
    public let radii: ThemeRadii
    public let spacing: ThemeSpacing
    public let card: ThemeCardStyle
    public let ring: ThemeRingStyle
    /// The page washes; nil (a theme file without them) takes `ThemeWashes.derived` from the colours.
    public let washes: ThemeWashes?

    public init(id: String, name: String, scheme: ThemeScheme, colors: ThemeColors, fonts: ThemeFontSet,
                radii: ThemeRadii, spacing: ThemeSpacing, card: ThemeCardStyle, ring: ThemeRingStyle,
                washes: ThemeWashes? = nil) {
        self.id = id
        self.name = name
        self.scheme = scheme
        self.colors = colors
        self.fonts = fonts
        self.radii = radii
        self.spacing = spacing
        self.card = card
        self.ring = ring
        self.washes = washes
    }

    /// The washes this theme draws: its own, or those derived from its colours.
    public var resolvedWashes: ThemeWashes { washes ?? .derived(from: colors) }

    /// This theme with every number moved into `ThemeLimits`, for a theme that did not come from the bundle.
    public func clamped() -> Theme {
        func c(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }
        func role(_ r: ThemeFontRole) -> ThemeFontRole {
            ThemeFontRole(family: r.family, weight: r.weight, tracking: c(r.tracking, ThemeLimits.tracking))
        }
        let rad = ThemeLimits.radius, sp = ThemeLimits.spacing, op = ThemeLimits.opacity
        return Theme(
            id: id, name: name, scheme: scheme, colors: colors,
            fonts: ThemeFontSet(figure: role(fonts.figure), title: role(fonts.title), section: role(fonts.section),
                                headline: role(fonts.headline), body: role(fonts.body), label: role(fonts.label),
                                caption: role(fonts.caption), editorial: role(fonts.editorial)),
            radii: ThemeRadii(card: c(radii.card, rad), inner: c(radii.inner, rad), control: c(radii.control, rad),
                              button: c(radii.button, rad), panel: c(radii.panel, rad)),
            spacing: ThemeSpacing(gutter: c(spacing.gutter, sp), cardPadding: c(spacing.cardPadding, sp),
                                  cardGap: c(spacing.cardGap, sp)),
            card: ThemeCardStyle(borderWidth: c(card.borderWidth, ThemeLimits.borderWidth),
                                 borderOpacity: c(card.borderOpacity, op), shadow: card.shadow,
                                 topHighlight: card.topHighlight,
                                 glass: card.glass.map { ThemeGlass(top: c($0.top, op), bottom: c($0.bottom, op)) }),
            ring: ThemeRingStyle(trackOpacity: ring.trackOpacity.map { c($0, op) }, cap: ring.cap,
                                 thickness: c(ring.thickness, ThemeLimits.ringThickness)),
            washes: washes)
    }
}

/// The way in to the themes: lookup by id with the fallback, and the theme the app draws with now.
public enum ThemeStore {
    /// Every bundled theme, in picker order.
    public static var all: [Theme] { ThemeCatalog.all }

    public static func theme(id: String) -> Theme? { byId[id] }

    /// Read on every draw of a themed token, so a lookup rather than a search.
    private static let byId: [String: Theme] = Dictionary(ThemeCatalog.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    /// The stored id's theme; a missing or unknown id is the fallback (Colorful).
    public static func resolve(_ raw: String?) -> Theme {
        raw.flatMap(theme(id:)) ?? fallback
    }

    public static var fallback: Theme { theme(id: ThemeCatalog.fallbackId) ?? ThemeCatalog.colorful }

    /// The theme the new design draws with: the chosen colour profile's.
    public static var active: Theme { NoopVisualStyle.forgeProfile.theme }
}
