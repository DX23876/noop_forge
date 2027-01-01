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

/// One named role of the type: which family, at which weight.
public struct ThemeFontRole: Hashable, Codable, Sendable {
    public let family: String
    public let weight: ThemeFontWeight

    public init(family: String, weight: ThemeFontWeight) {
        self.family = family
        self.weight = weight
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

/// Corner radii in points: five roles (`card` to `panel`) and a ladder of steps for every other corner a screen draws
/// (`docs/fork/design/THEME_TOKEN_MAP.md`). Each step defaults to the number the screens drew before themes, so a
/// theme that leaves the ladder alone draws exactly as before; an imported theme may leave any step out.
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
    /// 4: a small mark or fill inside a card (a bar, a lane, a swatch).
    public let xs: Double
    /// 6: a small block (a stage lane's well, a badge, a thumbnail).
    public let s: Double
    /// 8: a chip or a small tile.
    public let m: Double
    /// 16: a large tile or a row block.
    public let l: Double
    /// 18: a board tile (a plan day, a quick action).
    public let tile: Double
    /// 20: a dialog or a sheet drawn by hand.
    public let sheet: Double
    /// 22: a soft card (an explainer, a highlighted block).
    public let xl: Double
    /// 24: a large picture or feature card.
    public let feature: Double
    /// 28: the largest stage (a hero card, a full-width picture).
    public let xxl: Double

    /// The ladder's defaults, the numbers the screens drew before themes (`ThemeDefaults.Radius`, generated from
    /// `RADIUS_LADDER` in `Tools/gen_themes.py`).
    public typealias Defaults = ThemeDefaults.Radius

    public init(card: Double, inner: Double, control: Double, button: Double, panel: Double,
                xs: Double = Defaults.xs, s: Double = Defaults.s, m: Double = Defaults.m, l: Double = Defaults.l,
                tile: Double = Defaults.tile, sheet: Double = Defaults.sheet, xl: Double = Defaults.xl,
                feature: Double = Defaults.feature, xxl: Double = Defaults.xxl) {
        self.card = card
        self.inner = inner
        self.control = control
        self.button = button
        self.panel = panel
        self.xs = xs
        self.s = s
        self.m = m
        self.l = l
        self.tile = tile
        self.sheet = sheet
        self.xl = xl
        self.feature = feature
        self.xxl = xxl
    }

    private enum CodingKeys: String, CodingKey {
        case card, inner, control, button, panel, xs, s, m, l, tile, sheet, xl, feature, xxl
    }

    /// The five roles are required; a ladder step a theme file leaves out takes its default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func step(_ key: CodingKeys, _ fallback: Double) throws -> Double {
            try c.decodeIfPresent(Double.self, forKey: key) ?? fallback
        }
        self.init(card: try c.decode(Double.self, forKey: .card), inner: try c.decode(Double.self, forKey: .inner),
                  control: try c.decode(Double.self, forKey: .control), button: try c.decode(Double.self, forKey: .button),
                  panel: try c.decode(Double.self, forKey: .panel),
                  xs: try step(.xs, Defaults.xs), s: try step(.s, Defaults.s), m: try step(.m, Defaults.m),
                  l: try step(.l, Defaults.l), tile: try step(.tile, Defaults.tile), sheet: try step(.sheet, Defaults.sheet),
                  xl: try step(.xl, Defaults.xl), feature: try step(.feature, Defaults.feature),
                  xxl: try step(.xxl, Defaults.xxl))
    }

    /// Every radius moved into `range`.
    func clamped(to range: ClosedRange<Double>) -> ThemeRadii {
        func c(_ v: Double) -> Double { min(max(v, range.lowerBound), range.upperBound) }
        return ThemeRadii(card: c(card), inner: c(inner), control: c(control), button: c(button), panel: c(panel),
                          xs: c(xs), s: c(s), m: c(m), l: c(l), tile: c(tile), sheet: c(sheet), xl: c(xl),
                          feature: c(feature), xxl: c(xxl))
    }

    /// Every corner for a card corner of `newCard`, each in the same proportion to the card as here, rounded to whole
    /// points and held in `ThemeLimits.radius`. Cards that are square here say nothing about proportions, so then
    /// the corners take the proportions of `reference` (the fallback theme's), and rounding a square theme rounds
    /// every corner, not only the cards.
    public func scaled(toCard newCard: Double, reference: ThemeRadii = ThemeCatalog.colorful.radii) -> ThemeRadii {
        let base = card > 0 ? self : (reference.card > 0 ? reference : ThemeCatalog.colorful.radii)
        let factor = newCard / base.card
        let limit = ThemeLimits.radius
        func s(_ v: Double) -> Double { min(max((v * factor).rounded(), limit.lowerBound), limit.upperBound) }
        return ThemeRadii(card: min(max(newCard, limit.lowerBound), limit.upperBound),
                          inner: s(base.inner), control: s(base.control), button: s(base.button), panel: s(base.panel),
                          xs: s(base.xs), s: s(base.s), m: s(base.m), l: s(base.l), tile: s(base.tile),
                          sheet: s(base.sheet), xl: s(base.xl), feature: s(base.feature), xxl: s(base.xxl))
    }
}

/// The spacing tokens; every other spacing stays a number at its call site. `gutter`, `cardPadding` and `cardGap` are
/// required; the per-page steps beside them default to the numbers the pages drew before themes (`SPACING_LADDER` in
/// `Tools/gen_themes.py`), since the pages did not share one margin: Today 22, the other tabs `gutter` (16), a pushed
/// page 16; the stack of cards 14 on a tab, 16 on a pushed page.
public struct ThemeSpacing: Hashable, Codable, Sendable {
    /// The page's side margin on a tab (Training, Sleep, Health, Nutrition).
    public let gutter: Double
    /// Inside a card.
    public let cardPadding: Double
    /// Between two cards.
    public let cardGap: Double
    /// Today's side margin (22).
    public let gutterToday: Double
    /// A pushed page's side margin (Trends, Energy, AgeLess, Cycle: 16).
    public let gutterDetail: Double
    /// The gap between the cards of a tab's page (14).
    public let cardGapTab: Double
    /// The gap between the cards of a pushed page (16).
    public let cardGapDetail: Double

    /// The per-page steps' defaults (`ThemeDefaults.Spacing`, generated from `SPACING_LADDER`).
    public typealias Defaults = ThemeDefaults.Spacing

    public init(gutter: Double, cardPadding: Double, cardGap: Double, gutterToday: Double = Defaults.gutterToday,
                gutterDetail: Double = Defaults.gutterDetail, cardGapTab: Double = Defaults.cardGapTab,
                cardGapDetail: Double = Defaults.cardGapDetail) {
        self.gutter = gutter
        self.cardPadding = cardPadding
        self.cardGap = cardGap
        self.gutterToday = gutterToday
        self.gutterDetail = gutterDetail
        self.cardGapTab = cardGapTab
        self.cardGapDetail = cardGapDetail
    }

    private enum CodingKeys: String, CodingKey {
        case gutter, cardPadding, cardGap, gutterToday, gutterDetail, cardGapTab, cardGapDetail
    }

    /// The three base tokens are required; a per-page step a theme file leaves out takes its default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func step(_ key: CodingKeys, _ fallback: Double) throws -> Double {
            try c.decodeIfPresent(Double.self, forKey: key) ?? fallback
        }
        self.init(gutter: try c.decode(Double.self, forKey: .gutter),
                  cardPadding: try c.decode(Double.self, forKey: .cardPadding),
                  cardGap: try c.decode(Double.self, forKey: .cardGap),
                  gutterToday: try step(.gutterToday, Defaults.gutterToday),
                  gutterDetail: try step(.gutterDetail, Defaults.gutterDetail),
                  cardGapTab: try step(.cardGapTab, Defaults.cardGapTab),
                  cardGapDetail: try step(.cardGapDetail, Defaults.cardGapDetail))
    }

    /// Every spacing moved into `range`.
    func clamped(to range: ClosedRange<Double>) -> ThemeSpacing {
        func c(_ v: Double) -> Double { min(max(v, range.lowerBound), range.upperBound) }
        return ThemeSpacing(gutter: c(gutter), cardPadding: c(cardPadding), cardGap: c(cardGap),
                            gutterToday: c(gutterToday), gutterDetail: c(gutterDetail), cardGapTab: c(cardGapTab),
                            cardGapDetail: c(cardGapDetail))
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

    /// Whether the theme draws its cards flat: no light edge from above, or a rim of its own without a shadow. Today's
    /// rings then stand on a card like every other one instead of the dark chamber.
    public var isFlat: Bool { !topHighlight || (borderWidth > 0 && !shadow) }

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

/// The three rings' own colours, kept while a theme's rings take their scores' (`ThemeRingStyle.kept`).
public struct ThemeKeptRings: Hashable, Codable, Sendable {
    public let charge, effort, rest: ThemeColorPair

    public init(charge: ThemeColorPair, effort: ThemeColorPair, rest: ThemeColorPair) {
        self.charge = charge
        self.effort = effort
        self.rest = rest
    }
}

/// How the score rings are drawn.
public struct ThemeRingStyle: Hashable, Codable, Sendable {
    /// A white track at this opacity; nil keeps the design's own track colour.
    public let trackOpacity: Double?
    public let cap: ThemeRingCap
    /// The ring's stroke against the size its call site asks for.
    public let thickness: Double
    /// The kind of score ring the theme brings; nil leaves it to the wearer's setting (`ScoreRingStyle.resolve`).
    public let style: ScoreRingStyle?
    /// Whether the wearer gave the rings colours apart from their scores'. Only the theme editor reads it (the rings draw
    /// from the palette either way); nil in a file from before the key.
    public let own: Bool?
    /// The rings' own colours while they are switched off, so the editor brings them back.
    public let kept: ThemeKeptRings?

    public init(trackOpacity: Double?, cap: ThemeRingCap, thickness: Double, style: ScoreRingStyle? = nil,
                own: Bool? = nil, kept: ThemeKeptRings? = nil) {
        self.own = own
        self.kept = kept
        self.trackOpacity = trackOpacity
        self.cap = cap
        self.thickness = thickness
        self.style = style
    }

    /// The rings as each call site drew them before themes: its own track, its own ends, its own stroke. The five
    /// older profiles carry exactly this, so a ring under them draws as it did.
    public static let standard = ThemeRingStyle(trackOpacity: nil, cap: .round, thickness: 1)

    /// The style rings draw with now: the active theme's in the new design, the standard one in the shipped design.
    public static var active: ThemeRingStyle { NoopVisualStyle.skin == .forge ? ThemeStore.current.ring : .standard }

    /// Whether the stroke is the standard one; the ring kind says nothing about it.
    public var isStandard: Bool { trackOpacity == nil && cap == .round && thickness == 1 }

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

/// One keyframe of the time-of-day sky: its top, middle and horizon at `hour` (0 to 24).
public struct ThemeSkyKeyframe: Hashable, Codable, Sendable {
    public let hour: Double
    public let top, middle, horizon: ThemeColorPair

    public init(hour: Double, top: ThemeColorPair, middle: ThemeColorPair, horizon: ThemeColorPair) {
        self.hour = hour
        self.top = top
        self.middle = middle
        self.horizon = horizon
    }
}

/// The scene behind a page: the time-of-day sky (Android's shipped-design sky, iOS `liquidSkyAt`), the colour it settles
/// into at its foot, the warm atmosphere and whether the day-cycle sky comes on with the theme. Every key is optional;
/// a colour a theme leaves out takes `ThemeCatalog.defaultScene`, the colours drawn before themes, and a switch takes
/// `ThemeDefaults.Scene` (off). A colour's alpha multiplies the opacity its call site draws it at.
public struct ThemeScene: Hashable, Codable, Sendable {
    public let sky: [ThemeSkyKeyframe]?
    public let settle: ThemeColorPair?
    /// The atmosphere's warm glow at the top edge (drawn at 0.34).
    public let atmosphereGlow: ThemeColorPair?
    /// The atmosphere's deeper sand toward the bottom (drawn at 0.38).
    public let atmosphereFoot: ThemeColorPair?
    /// Whether choosing the theme turns the day-cycle sky on (Colorful); nil is off.
    public let daySky: Bool?
    /// Whether a plain page draws the atmosphere, `atmosphereGlow` from the top and `atmosphereFoot` toward the bottom
    /// (none of the bundled ones does); nil is off.
    public let atmosphere: Bool?

    public init(sky: [ThemeSkyKeyframe]? = nil, settle: ThemeColorPair? = nil, atmosphereGlow: ThemeColorPair? = nil,
                atmosphereFoot: ThemeColorPair? = nil, daySky: Bool? = nil, atmosphere: Bool? = nil) {
        self.sky = sky
        self.settle = settle
        self.atmosphereGlow = atmosphereGlow
        self.atmosphereFoot = atmosphereFoot
        self.daySky = daySky
        self.atmosphere = atmosphere
    }
}

/// The chrome's small colours: the card's shadow tint and highlight, the switch and segment thumbs, the tab bar's
/// hairline, a menu tile's gloss and edge, the organic ring's lit edge, ink on an accent fill, and Colorful's tab tints.
/// Every key is optional; one a theme leaves out takes `ThemeCatalog.defaultChrome`. A colour's alpha multiplies the
/// opacity its call site draws it at, so `#FFFFFF00` turns a gloss off.
public struct ThemeChrome: Hashable, Codable, Sendable {
    public let shadowTint, cardHighlight, switchThumb: ThemeColorPair?
    /// Nil by default: white in light, the raised surface in dark.
    public let segmentThumb: ThemeColorPair?
    public let tabBarBorder, tileGloss, tileEdge, ringHighlight, onAccentFixed: ThemeColorPair?
    public let tabToday, tabSleep, tabHealth, tabOther: ThemeColorPair?

    public init(shadowTint: ThemeColorPair? = nil, cardHighlight: ThemeColorPair? = nil, switchThumb: ThemeColorPair? = nil,
                segmentThumb: ThemeColorPair? = nil, tabBarBorder: ThemeColorPair? = nil, tileGloss: ThemeColorPair? = nil,
                tileEdge: ThemeColorPair? = nil, ringHighlight: ThemeColorPair? = nil, onAccentFixed: ThemeColorPair? = nil,
                tabToday: ThemeColorPair? = nil, tabSleep: ThemeColorPair? = nil, tabHealth: ThemeColorPair? = nil, tabOther: ThemeColorPair? = nil) {
        self.shadowTint = shadowTint
        self.cardHighlight = cardHighlight
        self.switchThumb = switchThumb
        self.segmentThumb = segmentThumb
        self.tabBarBorder = tabBarBorder
        self.tileGloss = tileGloss
        self.tileEdge = tileEdge
        self.ringHighlight = ringHighlight
        self.onAccentFixed = onAccentFixed
        self.tabToday = tabToday
        self.tabSleep = tabSleep
        self.tabHealth = tabHealth
        self.tabOther = tabOther
    }
}

/// A theme's scene with every key filled from the defaults.
public struct ResolvedThemeScene: Hashable, Sendable {
    public let sky: [ThemeSkyKeyframe]
    public let settle, atmosphereGlow, atmosphereFoot: ThemeColorPair
    public let daySky, atmosphere: Bool
}

/// A theme's chrome colours with every key filled from the defaults.
public struct ResolvedThemeChrome: Hashable, Sendable {
    public let shadowTint, cardHighlight, switchThumb, segmentThumb, tabBarBorder, tileGloss, tileEdge, ringHighlight,
               onAccentFixed, tabToday, tabSleep, tabHealth, tabOther: ThemeColorPair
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

/// The data palette beside Charge, Effort and Rest: the chart and tile colours of the three scores, the living rings,
/// Charge's ring per band and the per-measure accents. Every key is optional; one a theme leaves out keeps what
/// `StrandPalette` draws for the wearer's chart style, so the older themes, which carry no palette, draw as before.
/// Colours with a fixed meaning across themes (food macronutrients, heart-rate zones, the coloured ring style's
/// traffic light, cycle phases) are not themed; sleep stages have a group of their own (`ThemeSleepStages`).
public struct ThemePalette: Hashable, Codable, Sendable {
    public let chargeLine, effortLine, restLine: ThemeColorPair?
    public let ringEffort, ringRest: ThemeColorPair?
    public let chargeDepleted, chargeLow, chargeModerate, chargePrimed, chargePeak: ThemeColorPair?
    public let metricCyan, metricPurple, metricAmber, metricRose: ThemeColorPair?
    /// A screen area's own chrome colour (a page picture, a badge, an icon, a button, a ring that names the area),
    /// per area; nil keeps each call site's colour.
    public let areas: ThemeAreas?
    /// The chrome of a warning and an alert (a notification dot, an "outside your normal range" hint, a chip's tint).
    public let status: ThemeStatusColors?
    /// The band behind a chart line that marks the wearer's normal range.
    public let chartRange: ThemeColorPair?
    /// The accent and the food colour where they fill a shape and carry no words, so they may be brighter than text can.
    public let accentFill: ThemeColorPair?

    public init(chargeLine: ThemeColorPair? = nil, effortLine: ThemeColorPair? = nil, restLine: ThemeColorPair? = nil,
                ringEffort: ThemeColorPair? = nil, ringRest: ThemeColorPair? = nil,
                chargeDepleted: ThemeColorPair? = nil, chargeLow: ThemeColorPair? = nil,
                chargeModerate: ThemeColorPair? = nil, chargePrimed: ThemeColorPair? = nil,
                chargePeak: ThemeColorPair? = nil, metricCyan: ThemeColorPair? = nil,
                metricPurple: ThemeColorPair? = nil, metricAmber: ThemeColorPair? = nil,
                metricRose: ThemeColorPair? = nil, areas: ThemeAreas? = nil, status: ThemeStatusColors? = nil,
                chartRange: ThemeColorPair? = nil, accentFill: ThemeColorPair? = nil) {
        self.areas = areas
        self.status = status
        self.chartRange = chartRange
        self.accentFill = accentFill
        self.chargeLine = chargeLine
        self.effortLine = effortLine
        self.restLine = restLine
        self.ringEffort = ringEffort
        self.ringRest = ringRest
        self.chargeDepleted = chargeDepleted
        self.chargeLow = chargeLow
        self.chargeModerate = chargeModerate
        self.chargePrimed = chargePrimed
        self.chargePeak = chargePeak
        self.metricCyan = metricCyan
        self.metricPurple = metricPurple
        self.metricAmber = metricAmber
        self.metricRose = metricRose
    }

    /// The colour the active theme gives `key` in the new design; nil keeps the chart style's own colour (every
    /// older theme, and the shipped design always).
    public static func active(_ key: KeyPath<ThemePalette, ThemeColorPair?>) -> Color? {
        guard NoopVisualStyle.skin == .forge, let pair = ThemeStore.current.palette?[keyPath: key] else { return nil }
        return pair.color
    }

    /// Charge's band colour from the active theme, or nil to keep the chart style's.
    public static func activeCharge(_ band: ChargeBand) -> Color? {
        switch band {
        case .depleted: return active(\.chargeDepleted)
        case .low: return active(\.chargeLow)
        case .moderate: return active(\.chargeModerate)
        case .primed: return active(\.chargePrimed)
        case .peak: return active(\.chargePeak)
        }
    }

    /// A deeper and a brighter tone of a themed line colour, for the two-stop domain gradients.
    public static func activeTone(_ key: KeyPath<ThemePalette, ThemeColorPair?>, deeper: Bool) -> Color? {
        guard NoopVisualStyle.skin == .forge, let pair = ThemeStore.current.palette?[keyPath: key] else { return nil }
        let toward = ThemeColorPair(light: deeper ? "#000000" : "#FFFFFF", dark: deeper ? "#000000" : "#FFFFFF")
        return pair.mixed(with: toward, amount: deeper ? 0.22 : 0.28).color
    }
}

/// One screen area's chrome colours: `accent` for fills, rings, badges and symbols, `ink` for words and small marks on a
/// card (4.5:1 on the surface; falls back to `accent`), `on` for text on an `accent` fill. Every key is optional.
public struct ThemeAreaColor: Hashable, Codable, Sendable {
    public let accent, ink, on: ThemeColorPair?

    public init(accent: ThemeColorPair? = nil, ink: ThemeColorPair? = nil, on: ThemeColorPair? = nil) {
        self.accent = accent
        self.ink = ink
        self.on = on
    }
}

/// The areas whose chrome a theme may recolour. Colours that carry meaning in them (macronutrients, heart-rate zones,
/// sleep stages, which have a group of their own, cycle phase dots, the stress traffic light, good and bad status) are
/// not part of an area.
public enum ThemeArea: String, CaseIterable, Sendable {
    case weight, training, nutrition, stress, energy, insights, cycle, health
}

/// The per-area chrome colours; an area a theme leaves out keeps its call sites' colours.
public struct ThemeAreas: Hashable, Codable, Sendable {
    public let weight, training, nutrition, stress, energy, insights, cycle, health: ThemeAreaColor?

    public init(weight: ThemeAreaColor? = nil, training: ThemeAreaColor? = nil, nutrition: ThemeAreaColor? = nil,
                stress: ThemeAreaColor? = nil, energy: ThemeAreaColor? = nil, insights: ThemeAreaColor? = nil,
                cycle: ThemeAreaColor? = nil, health: ThemeAreaColor? = nil) {
        self.weight = weight
        self.training = training
        self.nutrition = nutrition
        self.stress = stress
        self.energy = energy
        self.insights = insights
        self.cycle = cycle
        self.health = health
    }

    public subscript(area: ThemeArea) -> ThemeAreaColor? {
        switch area {
        case .weight: return weight
        case .training: return training
        case .nutrition: return nutrition
        case .stress: return stress
        case .energy: return energy
        case .insights: return insights
        case .cycle: return cycle
        case .health: return health
        }
    }
}

/// A warning's, an alert's and a good verdict's colour; each is used as words on a card too (4.5:1 on the surface).
public struct ThemeStatusColors: Hashable, Codable, Sendable {
    public let warning, alert, good: ThemeColorPair?

    public init(warning: ThemeColorPair? = nil, alert: ThemeColorPair? = nil, good: ThemeColorPair? = nil) {
        self.warning = warning
        self.alert = alert
        self.good = good
    }
}

public extension ThemeArea {
    /// The area's chrome colour in the active theme, else `literal` (every older theme and the shipped design).
    func accent(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge,
              let pair = ThemeStore.current.palette?.areas?[self]?.accent else { return literal }
        return pair.color
    }

    /// The area's colour for words and small marks on a card: its `ink`, else its `accent`, else `literal`.
    func ink(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge, let area = ThemeStore.current.palette?.areas?[self],
              let pair = area.ink ?? area.accent else { return literal }
        return pair.color
    }

    /// Text on the area's accent fill: its `on` when the theme recolours the accent, else `literal`.
    func onAccent(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge, let area = ThemeStore.current.palette?.areas?[self],
              area.accent != nil, let pair = area.on else { return literal }
        return pair.color
    }
}

public extension ThemePalette {
    /// A warning's chrome colour (a notification dot, an off-normal hint) from the active theme, else `literal`.
    static func warning(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge, let pair = ThemeStore.current.palette?.status?.warning else { return literal }
        return pair.color
    }

    /// An alert's chrome colour from the active theme, else `literal`.
    static func alert(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge, let pair = ThemeStore.current.palette?.status?.alert else { return literal }
        return pair.color
    }

    /// The colour of a good verdict (in range, helps, on goal, younger) from the active theme, else `literal`. A verdict
    /// only: Charge itself, links and progress keep their own colours.
    static func good(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge, let pair = ThemeStore.current.palette?.status?.good else { return literal }
        return pair.color
    }

    /// A shape filled with the accent or the food colour from the active theme, else `literal`.
    static func accentFill(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge, let pair = ThemeStore.current.palette?.accentFill else { return literal }
        return pair.color
    }

    /// The normal-range band behind a chart line from the active theme, else `literal`.
    static func chartRange(or literal: Color) -> Color {
        guard NoopVisualStyle.skin == .forge, let pair = ThemeStore.current.palette?.chartRange else { return literal }
        return pair.color
    }
}

/// How a theme fills what is chosen: segments, switches and a card's prominent chip. A page's main button is solid in
/// every theme and does not ask this.
public enum ThemeButtonFill: String, Codable, Sendable, CaseIterable {
    /// A quiet fill behind words in the accent (the drawing before themes).
    case tinted
    /// A capsule filled with the accent, its text in `onAccent`.
    case filledPill
}

/// How a menu row's symbol is drawn.
public enum ThemeIconStyle: String, Codable, Sendable, CaseIterable {
    /// On a coloured tile in its topic's colour (the drawing before themes).
    case tile
    /// A line symbol in the theme's accent, no tile; a colour that means something (a destructive red) stays.
    case plain
    /// A line symbol in its topic's colour, no tile.
    case colored
}

/// What colours the trend lines of the metric tiles (Today, Health).
public enum ThemeLineColor: String, Codable, Sendable, CaseIterable {
    /// One colour for every line of a page, its tab's tint.
    case page
    /// Each line in its measure's own colour, the one its symbol has.
    case measure
}

/// What a card with a colour of its own (a metric tile, an area's card) does with it.
public enum ThemeCardTint: String, Codable, Sendable, CaseIterable {
    /// Every card in the theme's surface.
    case surface
    /// The card's colour laid over the surface, its rim in that colour too. A card without one takes its tab's tint,
    /// fainter (`pageShare`).
    case tinted
    /// No card: a group stands on the page itself, for a theme whose page is a place. Panes that decide something (the
    /// message card) keep their own surface.
    case open

    /// How much of the strength a card without a colour of its own gets, in its tab's tint.
    public static let pageShare = 0.4

    /// How strongly the colour covers the card at its top and its foot.
    public static func strength(dark: Bool) -> (top: Double, foot: Double) { dark ? (0.34, 0.17) : (0.24, 0.12) }

    /// Whether the new design draws a card's own colour now.
    public static var isDrawn: Bool { ThemeControls.active.cards == .tinted }
}

/// How controls and menu symbols are drawn. Either key may be left out of a theme file and takes its default.
public struct ThemeControls: Hashable, Codable, Sendable {
    public let buttons: ThemeButtonFill
    public let icons: ThemeIconStyle
    public let lines: ThemeLineColor
    public let cards: ThemeCardTint

    public init(buttons: ThemeButtonFill = ThemeDefaults.Controls.buttons, icons: ThemeIconStyle = ThemeDefaults.Controls.icons,
                lines: ThemeLineColor = ThemeDefaults.Controls.lines, cards: ThemeCardTint = ThemeDefaults.Controls.cards) {
        self.buttons = buttons
        self.icons = icons
        self.lines = lines
        self.cards = cards
    }

    private enum CodingKeys: String, CodingKey { case buttons, icons, lines, cards }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(buttons: try c.decodeIfPresent(ThemeButtonFill.self, forKey: .buttons) ?? ThemeDefaults.Controls.buttons,
                  icons: try c.decodeIfPresent(ThemeIconStyle.self, forKey: .icons) ?? ThemeDefaults.Controls.icons,
                  lines: try c.decodeIfPresent(ThemeLineColor.self, forKey: .lines) ?? ThemeDefaults.Controls.lines,
                  cards: try c.decodeIfPresent(ThemeCardTint.self, forKey: .cards) ?? ThemeDefaults.Controls.cards)
    }

    /// The drawing before themes.
    public static let standard = ThemeControls()

    /// The controls the new design draws with now: the active theme's, the standard ones in the shipped design.
    public static var active: ThemeControls {
        NoopVisualStyle.skin == .forge ? ThemeStore.current.controls : .standard
    }
}

/// A text style by name, for theme data.
public enum ThemeTextStyle: String, Codable, Sendable, CaseIterable {
    case largeTitle, title, title2, title3, headline, body, callout, subheadline, footnote, caption, caption2

    public var textStyle: Font.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .body: return .body
        case .callout: return .callout
        case .subheadline: return .subheadline
        case .footnote: return .footnote
        case .caption: return .caption
        case .caption2: return .caption2
        }
    }
}

/// Which of the three text colours a label takes.
public enum ThemeTextTone: String, Codable, Sendable, CaseIterable {
    case primary, secondary, tertiary
}

extension ThemeFonts.Role: Codable {}

/// A section's title over a group of cards: case, tracking, text style, font role and colour. Every key may be left out
/// of a theme file; the defaults are the bold title3 in primary text drawn before themes.
public struct ThemeSectionLabel: Hashable, Codable, Sendable {
    public let uppercase: Bool
    public let tracking: Double
    public let style: ThemeTextStyle
    public let role: ThemeFonts.Role
    public let tone: ThemeTextTone

    public init(uppercase: Bool = ThemeDefaults.SectionLabel.uppercase, tracking: Double = ThemeDefaults.SectionLabel.tracking,
                style: ThemeTextStyle = ThemeDefaults.SectionLabel.style, role: ThemeFonts.Role = ThemeDefaults.SectionLabel.role,
                tone: ThemeTextTone = ThemeDefaults.SectionLabel.tone) {
        self.uppercase = uppercase
        self.tracking = tracking
        self.style = style
        self.role = role
        self.tone = tone
    }

    private enum CodingKeys: String, CodingKey { case uppercase, tracking, style, role, tone }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ThemeDefaults.SectionLabel.self
        self.init(uppercase: try c.decodeIfPresent(Bool.self, forKey: .uppercase) ?? d.uppercase,
                  tracking: try c.decodeIfPresent(Double.self, forKey: .tracking) ?? d.tracking,
                  style: try c.decodeIfPresent(ThemeTextStyle.self, forKey: .style) ?? d.style,
                  role: try c.decodeIfPresent(ThemeFonts.Role.self, forKey: .role) ?? d.role,
                  tone: try c.decodeIfPresent(ThemeTextTone.self, forKey: .tone) ?? d.tone)
    }

    /// The section title drawn before themes.
    public static let standard = ThemeSectionLabel()

    public var isStandard: Bool { self == .standard }

    /// The section label the new design draws with now: the active theme's, the standard one in the shipped design.
    ///
    /// A theme that ships with the app never writes its titles in capitals (one rule for every theme, 2026-12): a
    /// section is named in sentence case at 20 points in the theme's section face. Capitals stay a choice of a
    /// wearer's own theme.
    public static var active: ThemeSectionLabel {
        guard NoopVisualStyle.skin == .forge else { return .standard }
        let theme = ThemeStore.current
        return theme.sectionLabel.uppercase && ThemeStore.isBundled(theme.id) ? .standard : theme.sectionLabel
    }

    /// The label's font: under the standard label exactly `ForgeFont.section` (title3 bold), else its role at its style.
    public var font: Font {
        isStandard ? ThemeFonts.font(.section, style: .title3, defaultWeight: .bold)
                   : ThemeFonts.font(role, style: style.textStyle, defaultWeight: .semibold)
    }

    /// The label's colour, from the theme's text colours.
    public var color: Color {
        switch tone {
        case .primary: return NoopVisualStyle.themed(\.primaryText)
        case .secondary: return NoopVisualStyle.themed(\.secondaryText)
        case .tertiary: return NoopVisualStyle.themed(\.tertiaryText)
        }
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
    /// The scene's colours; nil, or a key left out, takes `ThemeCatalog.defaultScene`.
    public let scene: ThemeScene?
    /// The chrome's small colours; nil, or a key left out, takes `ThemeCatalog.defaultChrome`.
    public let chrome: ThemeChrome?
    /// The data palette; nil, or a key left out, keeps the chart style's colour.
    public let palette: ThemePalette?
    /// How controls and menu symbols are drawn; nil is `ThemeControls.standard`.
    public let controls: ThemeControls?
    /// A section's title; nil is `ThemeSectionLabel.standard`.
    public let sectionLabel: ThemeSectionLabel?
    /// A tinted wash at the top of a page; nil draws none (`ThemeShell.swift`).
    public let pageGlow: ThemePageGlow?
    /// The tab bar's look; nil is `ThemeTabBar.standard` (`ThemeShell.swift`).
    public let tabBar: ThemeTabBar?
    /// A bundled family per script (`ThemeFontScript` raw value, "cyrillic"), drawn instead of a role's family when
    /// the app language needs that script and the role's family lacks it (`ThemeFonts.choice`); nil for none.
    public let scriptFallbacks: [String: String]?
    /// Figure weights, a figure's unit and the header title's size; nil is `ThemeTypography.standard`.
    public let typography: ThemeTypography?
    /// The extra set of Today widgets this theme offers while it is chosen (`widgetSet`, "lumen"); nil for none.
    /// Widgets of a set stay in the stored layout under any other theme and return with one that offers it.
    public let widgetSet: String?
    /// How charts, sleep stages, ratings, the main figure and the top of the Sleep page are drawn (`ThemeRoles.swift`);
    /// each nil is the drawing before the group.
    public let charts: ThemeCharts?
    public let sleepStages: ThemeSleepStages?
    public let rating: ThemeRating?
    public let header: ThemeHeader?
    public let night: ThemeNight?
    /// The scale every pulse is coloured on, and the line of the day page (`ThemeTrail.swift`).
    public let pulse: ThemePulse?
    public let burn: ThemeBurn?
    public let age: ThemeAge?
    public let intake: ThemeIntake?
    public let trail: ThemeTrail?
    /// What a page stands on, by name (`ThemeBackdropKind`); nil is `none`.
    public let background: String?

    public init(id: String, name: String, scheme: ThemeScheme, colors: ThemeColors, fonts: ThemeFontSet,
                radii: ThemeRadii, spacing: ThemeSpacing, card: ThemeCardStyle, ring: ThemeRingStyle,
                washes: ThemeWashes? = nil, scene: ThemeScene? = nil, chrome: ThemeChrome? = nil,
                palette: ThemePalette? = nil, controls: ThemeControls? = nil, sectionLabel: ThemeSectionLabel? = nil,
                pageGlow: ThemePageGlow? = nil, tabBar: ThemeTabBar? = nil, scriptFallbacks: [String: String]? = nil,
                typography: ThemeTypography? = nil, widgetSet: String? = nil,
                charts: ThemeCharts? = nil, sleepStages: ThemeSleepStages? = nil, rating: ThemeRating? = nil,
                header: ThemeHeader? = nil, night: ThemeNight? = nil, pulse: ThemePulse? = nil, burn: ThemeBurn? = nil, age: ThemeAge? = nil, intake: ThemeIntake? = nil, trail: ThemeTrail? = nil, background: String? = nil) {
        self.charts = charts
        self.sleepStages = sleepStages
        self.rating = rating
        self.header = header
        self.night = night
        self.pulse = pulse
        self.burn = burn
        self.age = age
        self.intake = intake
        self.trail = trail
        self.background = background
        self.widgetSet = widgetSet
        self.typography = typography
        self.scriptFallbacks = scriptFallbacks
        self.pageGlow = pageGlow
        self.tabBar = tabBar
        self.palette = palette
        self.controls = controls
        self.sectionLabel = sectionLabel
        self.scene = scene
        self.chrome = chrome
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

    /// The scene this theme draws: its own keys over the defaults.
    public var resolvedScene: ResolvedThemeScene {
        let d = ThemeCatalog.defaultScene
        func pick(_ key: KeyPath<ThemeScene, ThemeColorPair?>) -> ThemeColorPair {
            scene?[keyPath: key] ?? d[keyPath: key] ?? ThemeColorPair(light: "#000000", dark: "#000000")
        }
        return ResolvedThemeScene(sky: scene?.sky ?? d.sky ?? [], settle: pick(\.settle),
                                  atmosphereGlow: pick(\.atmosphereGlow), atmosphereFoot: pick(\.atmosphereFoot),
                                  daySky: daySky, atmosphere: drawsAtmosphere)
    }

    /// Whether choosing this theme turns the day-cycle sky on (`scene.daySky`, Colorful).
    public var daySky: Bool { scene?.daySky ?? ThemeDefaults.Scene.daySky }

    /// Whether a plain page draws the warm atmosphere (`scene.atmosphere`).
    public var drawsAtmosphere: Bool { scene?.atmosphere ?? ThemeDefaults.Scene.atmosphere }

    /// Whether the theme follows the wearer's accent choice (no accent of its own, Colorful), so a picker offers it.
    public var followsWearerAccent: Bool { colors.accent == nil }

    /// The chrome colours this theme draws: its own keys over the defaults. The segment thumb without one is white in
    /// light and this theme's raised surface (`surfaceTop`) in dark.
    public var resolvedChrome: ResolvedThemeChrome {
        let d = ThemeCatalog.defaultChrome
        func pick(_ key: KeyPath<ThemeChrome, ThemeColorPair?>) -> ThemeColorPair {
            chrome?[keyPath: key] ?? d[keyPath: key] ?? ThemeColorPair(light: "#000000", dark: "#000000")
        }
        let thumb = chrome?.segmentThumb ?? ThemeColorPair(light: "#FFFFFF", dark: colors.surfaceTop.dark)
        return ResolvedThemeChrome(
            shadowTint: pick(\.shadowTint), cardHighlight: pick(\.cardHighlight), switchThumb: pick(\.switchThumb),
            segmentThumb: thumb, tabBarBorder: pick(\.tabBarBorder), tileGloss: pick(\.tileGloss),
            tileEdge: pick(\.tileEdge), ringHighlight: pick(\.ringHighlight), onAccentFixed: pick(\.onAccentFixed),
            tabToday: pick(\.tabToday), tabSleep: pick(\.tabSleep), tabHealth: pick(\.tabHealth), tabOther: pick(\.tabOther))
    }

    /// This theme with every number moved into `ThemeLimits`, for a theme that did not come from the bundle.
    public func clamped() -> Theme {
        func c(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }
        let rad = ThemeLimits.radius, sp = ThemeLimits.spacing, op = ThemeLimits.opacity
        return Theme(
            id: id, name: name, scheme: scheme, colors: colors,
            fonts: fonts,
            radii: radii.clamped(to: rad),
            spacing: spacing.clamped(to: sp),
            card: ThemeCardStyle(borderWidth: c(card.borderWidth, ThemeLimits.borderWidth),
                                 borderOpacity: c(card.borderOpacity, op), shadow: card.shadow,
                                 topHighlight: card.topHighlight,
                                 glass: card.glass.map { ThemeGlass(top: c($0.top, op), bottom: c($0.bottom, op)) }),
            ring: ThemeRingStyle(trackOpacity: ring.trackOpacity.map { c($0, op) }, cap: ring.cap,
                                 thickness: c(ring.thickness, ThemeLimits.ringThickness), style: ring.style,
                                 own: ring.own, kept: ring.kept),
            washes: washes, scene: scene, chrome: chrome, palette: palette, controls: controls,
            sectionLabel: sectionLabel.map {
                ThemeSectionLabel(uppercase: $0.uppercase, tracking: c($0.tracking, ThemeLimits.tracking), style: $0.style,
                                  role: $0.role, tone: $0.tone)
            },
            pageGlow: pageGlow?.clamped(), tabBar: tabBar?.clamped(), scriptFallbacks: scriptFallbacks,
            typography: typography?.clamped(), widgetSet: widgetSet, charts: charts?.clamped(),
            sleepStages: sleepStages, rating: rating, header: header, night: night, pulse: pulse, burn: burn, age: age, intake: intake, trail: trail?.clamped(), background: background)
    }

    /// The family this theme draws `script` in when a role's own family lacks it; nil when it names none.
    public func fallbackFamily(for script: ThemeFontScript) -> String? { scriptFallbacks?[script.rawValue] }
}

private struct PicturedRingsKey: EnvironmentKey {
    static let defaultValue: ThemeRingStyle? = nil
}

public extension EnvironmentValues {
    /// The ends, track and thickness of a theme other than the chosen one, for a subtree that pictures its rings (the
    /// theme editor's ring tiles); nil everywhere else, where the active theme's hold.
    var picturedRings: ThemeRingStyle? {
        get { self[PicturedRingsKey.self] }
        set { self[PicturedRingsKey.self] = newValue }
    }
}
