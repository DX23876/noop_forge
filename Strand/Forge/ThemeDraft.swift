#if os(iOS)
import Foundation
import StrandDesign

/// What the theme editor lets the wearer change, read from a theme file and written back into it. Everything else in
/// the file stays exactly as it was: the draft only writes the keys of a value the wearer changed, and a value it
/// never touched keeps the file's own text (`apply(to:)`). Switching light or dark is the one exception: the groups
/// tuned for the old appearance give way to the standard look (`dropAppearanceGroups`).
///
/// Colours are opaque or translucent hex strings for the one appearance the theme draws in (`dark`); a theme made for
/// one appearance writes one hex for both, as the bundled files do.
///
/// Analysis migration required: no. Themes change how the app looks, never a stored value.
struct ThemeDraft: Equatable {
    var name: String
    /// The appearance the theme forces: dark or light.
    var dark: Bool
    /// The theme's own accent; nil follows the wearer's accent choice.
    var accent: String?
    var canvas: String
    var surface: String
    var primaryText: String
    var secondaryText: String
    var tertiaryText: String
    var charge: String
    var effort: String
    var rest: String
    /// The title role's family (with the section titles).
    var titleFamily: String
    /// The figure role's family.
    var figureFamily: String
    /// The running text's family: card titles, text, labels and captions.
    var textFamily: String
    /// A card's corner, in points; every other corner moves with it in proportion.
    var cornerRadius: Double
    /// A tab's side margin, in points; Today's and a pushed page's margin move by the same step.
    var pageMargin: Double
    var uppercaseLabels: Bool
    var glowOn: Bool
    var glowColor: String

    /// The source's appearance when it follows the system setting; the draft then starts from `prefersDark`.
    let sourceScheme: ThemeScheme

    init(theme: Theme, prefersDark: Bool) {
        let dark: Bool
        switch theme.scheme {
        case .dark: dark = true
        case .light: dark = false
        case .system: dark = prefersDark
        }
        func pick(_ pair: ThemeColorPair) -> String { (dark ? pair.dark : pair.light).uppercased() }
        let c = theme.colors
        name = theme.name
        self.dark = dark
        accent = c.accent.map(pick)
        canvas = pick(c.canvas)
        surface = pick(c.surface)
        primaryText = pick(c.primaryText)
        secondaryText = pick(c.secondaryText)
        tertiaryText = pick(c.tertiaryText)
        charge = pick(theme.palette?.chargeLine ?? c.charge)
        effort = pick(theme.palette?.effortLine ?? c.effort)
        rest = pick(theme.palette?.restLine ?? c.rest)
        titleFamily = theme.fonts.title.family
        figureFamily = theme.fonts.figure.family
        textFamily = theme.fonts.body.family
        cornerRadius = theme.radii.card
        pageMargin = theme.spacing.gutter
        uppercaseLabels = (theme.sectionLabel ?? .standard).uppercase
        glowOn = theme.pageGlow != nil
        glowColor = theme.pageGlow.map { pick($0.color) } ?? accent ?? pick(c.rest)
        sourceScheme = theme.scheme
    }

    /// Writes every value that differs from `original` into `json`, a theme file's object, and leaves every other key
    /// as it is.
    func apply(to json: inout [String: Any], from original: ThemeDraft) {
        if name != original.name { json["name"] = name.trimmingCharacters(in: .whitespacesAndNewlines) }

        let coloursChanged = accent != original.accent || canvas != original.canvas || surface != original.surface
            || primaryText != original.primaryText || secondaryText != original.secondaryText
            || tertiaryText != original.tertiaryText || charge != original.charge || effort != original.effort
            || rest != original.rest
        // A theme that followed the system takes one appearance once its colours are set for one; a changed
        // appearance writes every colour, so the theme draws what the editor showed.
        let schemeWritten = dark != original.dark || (sourceScheme == .system && coloursChanged)
        if schemeWritten { json["scheme"] = dark ? ThemeScheme.dark.rawValue : ThemeScheme.light.rawValue }
        if dark != original.dark { Self.dropAppearanceGroups(from: &json) }
        func changed(_ new: String, _ old: String) -> Bool { schemeWritten || new != old }

        var colors = json["colors"] as? [String: Any] ?? [:]
        if schemeWritten || accent != original.accent {
            if let accent {
                colors["accent"] = accent
                let on = ThemeContrast.readableInk(on: accent)
                colors["onAccent"] = on
                if var chrome = json["chrome"] as? [String: Any], chrome["onAccentFixed"] != nil {
                    chrome["onAccentFixed"] = on
                    json["chrome"] = chrome
                }
            } else {
                colors["accent"] = NSNull()
                colors["onAccent"] = NSNull()
            }
        }
        if changed(canvas, original.canvas) {
            colors["canvas"] = canvas
            // A scene drawn in the canvas colour (a flat sky) follows the new canvas.
            if let scene = json["scene"] {
                json["scene"] = Self.replacingColour(original.canvas, with: canvas, in: scene)
            }
        }
        if changed(surface, original.surface) {
            colors["surface"] = surface
            colors["surfaceTop"] = ThemeContrast.mix(surface, toward: dark ? "#FFFFFF" : surface, amount: 0.02)
            colors["surfaceBottom"] = ThemeContrast.mix(surface, toward: "#000000", amount: dark ? 0.02 : 0.015)
            colors["inset"] = ThemeContrast.mix(surface, toward: primaryText, amount: 0.06)
        }
        if changed(primaryText, original.primaryText) { colors["primaryText"] = primaryText }
        if changed(secondaryText, original.secondaryText) { colors["secondaryText"] = secondaryText }
        if changed(tertiaryText, original.tertiaryText) { colors["tertiaryText"] = tertiaryText }

        var palette = json["palette"] as? [String: Any]
        func writeData(_ value: String, colour: String, ink: String, paletteKey: String, ring: String?) {
            colors[colour] = value
            // Words in the data colour on a card: the colour moved toward the text, so it stays readable.
            colors[ink] = ThemeContrast.mix(value, toward: dark ? "#FFFFFF" : "#000000", amount: 0.3)
            if palette?[paletteKey] != nil { palette?[paletteKey] = value }
            if let ring, palette?[ring] != nil { palette?[ring] = value }
        }
        if changed(charge, original.charge) {
            writeData(charge, colour: "charge", ink: "chargeInk", paletteKey: "chargeLine", ring: nil)
        }
        if changed(effort, original.effort) {
            writeData(effort, colour: "effort", ink: "effortInk", paletteKey: "effortLine", ring: "ringEffort")
        }
        if changed(rest, original.rest) {
            writeData(rest, colour: "rest", ink: "restInk", paletteKey: "restLine", ring: "ringRest")
        }
        json["colors"] = colors
        if let palette { json["palette"] = palette }

        var fonts = json["fonts"] as? [String: Any] ?? [:]
        func setFamily(_ family: String, roles: [String]) {
            for role in roles {
                var entry = fonts[role] as? [String: Any] ?? ["weight": ThemeFontWeight.regular.rawValue]
                entry["family"] = family
                fonts[role] = entry
            }
        }
        if titleFamily != original.titleFamily { setFamily(titleFamily, roles: ["title", "section"]) }
        if figureFamily != original.figureFamily { setFamily(figureFamily, roles: ["figure"]) }
        if textFamily != original.textFamily { setFamily(textFamily, roles: ["headline", "body", "label", "caption"]) }
        json["fonts"] = fonts

        // Every corner of the ladder is written, also the steps the file left to their defaults: scaling only the keys
        // a file happened to hold left the rings' card (`xxl`) and the other defaults where they were, and from square
        // cards (a card corner of 0) no corner but the card's came back.
        if cornerRadius != original.cornerRadius,
           let radiiObject = json["radii"] as? [String: Any],
           let radiiData = try? JSONSerialization.data(withJSONObject: radiiObject),
           let radii = try? JSONDecoder().decode(ThemeRadii.self, from: radiiData),
           let scaledData = try? JSONEncoder().encode(radii.scaled(toCard: cornerRadius)),
           let scaled = (try? JSONSerialization.jsonObject(with: scaledData)) as? [String: Any] {
            json["radii"] = radiiObject.merging(scaled) { _, new in new }
        }

        if pageMargin != original.pageMargin, var spacing = json["spacing"] as? [String: Any] {
            let limit = ThemeLimits.spacing, step = pageMargin - original.pageMargin
            for key in ["gutterToday", "gutterDetail"] {
                guard let number = (spacing[key] as? NSNumber)?.doubleValue else { continue }
                spacing[key] = Self.rounded(min(max(number + step, limit.lowerBound), limit.upperBound))
            }
            spacing["gutter"] = Self.rounded(pageMargin)
            json["spacing"] = spacing
        }

        if uppercaseLabels != original.uppercaseLabels {
            var label = json["sectionLabel"] as? [String: Any] ?? [:]
            label["uppercase"] = uppercaseLabels
            json["sectionLabel"] = label
        }

        if glowOn != original.glowOn || glowColor != original.glowColor {
            if glowOn {
                var glow = json["pageGlow"] as? [String: Any] ?? ["height": 0.5, "opacity": 0.35]
                if glowColor != original.glowColor || glow["color"] == nil {
                    glow["color"] = glowColor
                    // One colour for every page: a tab's own glow colour would hide the one just chosen.
                    glow["tabs"] = nil
                }
                json["pageGlow"] = glow
            } else {
                json["pageGlow"] = nil
            }
        }
    }

    /// Lets go of the groups tuned for the appearance the theme had before the editor switched it: the tab bar, the
    /// chrome, the washes, the sky and the area colours are dropped (the app draws its standard ones), the card takes
    /// the standard theme's edge and the rings their own track. What the editor sets itself is written afresh anyway.
    static func dropAppearanceGroups(from json: inout [String: Any]) {
        for key in ["tabBar", "chrome", "washes", "scene"] { json[key] = nil }
        if var palette = json["palette"] as? [String: Any] {
            palette["areas"] = nil
            json["palette"] = palette
        }
        let card = ThemeStore.fallback.card
        let glass: Any
        if let g = card.glass { glass = ["top": g.top, "bottom": g.bottom] } else { glass = NSNull() }
        json["card"] = [
            "borderWidth": card.borderWidth, "borderOpacity": card.borderOpacity, "shadow": card.shadow,
            "topHighlight": card.topHighlight, "glass": glass,
        ] as [String: Any]
        if var ring = json["ring"] as? [String: Any] {
            ring["trackOpacity"] = NSNull()
            json["ring"] = ring
        }
    }

    /// `value` with every colour equal to `old` (opaque part, case ignored) replaced by `new`.
    static func replacingColour(_ old: String, with new: String, in value: Any) -> Any {
        if let string = value as? String {
            return string.prefix(7).uppercased() == old.prefix(7).uppercased() ? new : string
        }
        if let dictionary = value as? [String: Any] {
            return dictionary.mapValues { replacingColour(old, with: new, in: $0) }
        }
        if let array = value as? [Any] { return array.map { replacingColour(old, with: new, in: $0) } }
        return value
    }

    /// A number as a theme file writes it: whole points stay whole, others keep two places.
    static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}

/// Text contrast the way the theme check measures it (WCAG relative luminance, a translucent colour laid over the
/// fill first), and the small colour sums the editor needs.
enum ThemeContrast {
    /// The readable minimum for text (WCAG AA for body text).
    static let minimum = 4.5

    /// The contrast of `foreground` drawn over `background` (an opaque fill), 1 to 21.
    static func ratio(_ foreground: String, on background: String) -> Double {
        let bg = rgba(background)
        let fg = rgba(foreground)
        let laid = (fg.r * fg.a + bg.r * (1 - fg.a), fg.g * fg.a + bg.g * (1 - fg.a), fg.b * fg.a + bg.b * (1 - fg.a))
        let l1 = luminance(laid), l2 = luminance((bg.r, bg.g, bg.b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// White or near-black, whichever reads better on `fill`.
    static func readableInk(on fill: String) -> String {
        ratio("#FFFFFF", on: fill) >= ratio("#0A0A0A", on: fill) ? "#FFFFFF" : "#0A0A0A"
    }

    /// `base` with `amount` of `toward` laid over it, opaque.
    static func mix(_ base: String, toward: String, amount: Double) -> String {
        let b = rgba(base), o = rgba(toward)
        func channel(_ x: Double, _ y: Double) -> Int { Int(((x * (1 - amount) + y * amount) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channel(b.r, o.r), channel(b.g, o.g), channel(b.b, o.b))
    }

    static func rgba(_ hex: String) -> (r: Double, g: Double, b: Double, a: Double) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let value = UInt64(digits, radix: 16) ?? 0
        if digits.count == 8 {
            return (Double((value >> 24) & 0xFF) / 255, Double((value >> 16) & 0xFF) / 255,
                    Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
        }
        return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255, 1)
    }

    private static func luminance(_ c: (Double, Double, Double)) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.0) + 0.7152 * linear(c.1) + 0.0722 * linear(c.2)
    }
}
#endif
