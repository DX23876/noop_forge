import Foundation

/// What the theme editor lets the wearer change, as plain values: read from a theme by each app (field mapping only)
/// and written back into the theme file by `ThemeDraftRules.apply`, the same on both phones.
///
/// Colours are `#RRGGBB` or `#RRGGBBAA` for the one appearance the theme draws in (`dark`).
public struct ThemeDraftValues: Codable, Equatable, Sendable {
    public var name: String
    /// The appearance the theme forces: dark or light.
    public var dark: Bool
    /// The theme's own accent; nil follows the wearer's accent choice.
    public var accent: String?
    public var canvas: String
    public var surface: String
    public var primaryText: String
    public var secondaryText: String
    public var tertiaryText: String
    public var charge: String
    public var effort: String
    public var rest: String
    /// The title role's family (with the section titles).
    public var titleFamily: String
    /// The figure role's family.
    public var figureFamily: String
    /// The running text's family: card titles, text, labels and captions.
    public var textFamily: String
    /// A card's corner, in points; every other corner moves with it in proportion.
    public var cornerRadius: Double
    /// A tab's side margin, in points; Today's and a pushed page's margin move by the same step.
    public var pageMargin: Double
    public var uppercaseLabels: Bool
    public var glowOn: Bool
    public var glowColor: String
    /// The source theme's `scheme` (`light`, `dark` or `system`).
    public var sourceScheme: String

    public init(name: String, dark: Bool, accent: String?, canvas: String, surface: String, primaryText: String,
                secondaryText: String, tertiaryText: String, charge: String, effort: String, rest: String,
                titleFamily: String, figureFamily: String, textFamily: String, cornerRadius: Double,
                pageMargin: Double, uppercaseLabels: Bool, glowOn: Bool, glowColor: String, sourceScheme: String) {
        self.name = name
        self.dark = dark
        self.accent = accent
        self.canvas = canvas
        self.surface = surface
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.tertiaryText = tertiaryText
        self.charge = charge
        self.effort = effort
        self.rest = rest
        self.titleFamily = titleFamily
        self.figureFamily = figureFamily
        self.textFamily = textFamily
        self.cornerRadius = cornerRadius
        self.pageMargin = pageMargin
        self.uppercaseLabels = uppercaseLabels
        self.glowOn = glowOn
        self.glowColor = glowColor
        self.sourceScheme = sourceScheme
    }
}

/// The theme editor's write-back rules, in the core so both phones write a draft into a theme file alike.
///
/// Everything else in the file stays as it was: only the keys of a value the wearer changed are written, and a value
/// never touched keeps the file's own value. Switching light or dark is the one exception: the groups tuned for the
/// old appearance give way to the standard look (`dropAppearanceGroups`). The input is read by the bounded parser
/// (`ThemeJSON`), so nothing here traps on any file.
///
/// Analysis migration required: no. Themes change how the app looks, never a stored value.
public enum ThemeDraftRules {
    /// `file`, a theme file's JSON, with every value of `draft` that differs from `original` written into it, in the
    /// canonical spelling. Nil when the file is larger than `ThemeDocument.maxBytes`, too deep, not JSON or not an
    /// object.
    public static func apply(_ draft: ThemeDraftValues, from original: ThemeDraftValues, to file: Data) -> Data? {
        guard file.count <= ThemeDocument.maxBytes,
              let root = try? ThemeJSON.parse(file, maxDepth: ThemeDocumentRules.maxDepth),
              var json = EditableObject(root) else { return nil }
        write(draft, from: original, into: &json)
        return Data(json.value.canonicalText.utf8)
    }

    static func write(_ d: ThemeDraftValues, from o: ThemeDraftValues, into json: inout EditableObject) {
        if d.name != o.name { json["name"] = .string(d.name.trimmingCharacters(in: .whitespacesAndNewlines)) }

        let coloursChanged = d.accent != o.accent || d.canvas != o.canvas || d.surface != o.surface
            || d.primaryText != o.primaryText || d.secondaryText != o.secondaryText
            || d.tertiaryText != o.tertiaryText || d.charge != o.charge || d.effort != o.effort || d.rest != o.rest
        // A theme that followed the system takes one appearance once its colours are set for one; a changed
        // appearance writes every colour, so the theme draws what the editor showed.
        let schemeWritten = d.dark != o.dark || (d.sourceScheme == "system" && coloursChanged)
        if schemeWritten { json["scheme"] = .string(d.dark ? "dark" : "light") }
        if d.dark != o.dark { dropAppearanceGroups(from: &json) }
        func changed(_ new: String, _ old: String) -> Bool { schemeWritten || new != old }

        var colors = EditableObject(json["colors"]) ?? EditableObject()
        if schemeWritten || d.accent != o.accent {
            if let accent = d.accent {
                colors["accent"] = .string(accent)
                let on = ThemeColours.readableInk(on: accent)
                colors["onAccent"] = .string(on)
                if var chrome = EditableObject(json["chrome"]), chrome["onAccentFixed"] != nil {
                    chrome["onAccentFixed"] = .string(on)
                    json["chrome"] = chrome.value
                }
            } else {
                colors["accent"] = .null
                colors["onAccent"] = .null
            }
        }
        if changed(d.canvas, o.canvas) {
            colors["canvas"] = .string(d.canvas)
            // A scene drawn in the canvas colour (a flat sky) follows the new canvas.
            if let scene = json["scene"] { json["scene"] = replacingColour(o.canvas, with: d.canvas, in: scene) }
        }
        if changed(d.surface, o.surface) {
            colors["surface"] = .string(d.surface)
            colors["surfaceTop"] = .string(ThemeColours.mix(d.surface, toward: d.dark ? "#FFFFFF" : d.surface, amount: 0.02))
            colors["surfaceBottom"] = .string(ThemeColours.mix(d.surface, toward: "#000000", amount: d.dark ? 0.02 : 0.015))
            colors["inset"] = .string(ThemeColours.mix(d.surface, toward: d.primaryText, amount: 0.06))
        }
        if changed(d.primaryText, o.primaryText) { colors["primaryText"] = .string(d.primaryText) }
        if changed(d.secondaryText, o.secondaryText) { colors["secondaryText"] = .string(d.secondaryText) }
        if changed(d.tertiaryText, o.tertiaryText) { colors["tertiaryText"] = .string(d.tertiaryText) }

        var palette = EditableObject(json["palette"])
        func writeData(_ value: String, colour: String, ink: String, paletteKey: String, ring: String?) {
            colors[colour] = .string(value)
            // Words in the data colour on a card: the colour moved toward the text, so it stays readable.
            colors[ink] = .string(ThemeColours.mix(value, toward: d.dark ? "#FFFFFF" : "#000000", amount: 0.3))
            if palette?[paletteKey] != nil { palette?[paletteKey] = .string(value) }
            if let ring, palette?[ring] != nil { palette?[ring] = .string(value) }
        }
        if changed(d.charge, o.charge) {
            writeData(d.charge, colour: "charge", ink: "chargeInk", paletteKey: "chargeLine", ring: nil)
        }
        if changed(d.effort, o.effort) {
            writeData(d.effort, colour: "effort", ink: "effortInk", paletteKey: "effortLine", ring: "ringEffort")
        }
        if changed(d.rest, o.rest) {
            writeData(d.rest, colour: "rest", ink: "restInk", paletteKey: "restLine", ring: "ringRest")
        }
        json["colors"] = colors.value
        if let palette { json["palette"] = palette.value }

        var fonts = EditableObject(json["fonts"]) ?? EditableObject()
        func setFamily(_ family: String, roles: [String]) {
            for role in roles {
                var entry = EditableObject(fonts[role]) ?? EditableObject([("weight", .string("regular"))])
                entry["family"] = .string(family)
                fonts[role] = entry.value
            }
        }
        if d.titleFamily != o.titleFamily { setFamily(d.titleFamily, roles: ["title", "section"]) }
        if d.figureFamily != o.figureFamily { setFamily(d.figureFamily, roles: ["figure"]) }
        if d.textFamily != o.textFamily { setFamily(d.textFamily, roles: ["headline", "body", "label", "caption"]) }
        json["fonts"] = fonts.value

        if d.cornerRadius != o.cornerRadius, var radii = EditableObject(json["radii"]),
           let scaled = scaledRadii(radii, toCard: d.cornerRadius) {
            for (key, value) in scaled { radii[key] = .number(value) }
            json["radii"] = radii.value
        }

        if d.pageMargin != o.pageMargin, var spacing = EditableObject(json["spacing"]) {
            let limit = ThemeDocumentRules.limits["spacing"] ?? 0...40, step = d.pageMargin - o.pageMargin
            for key in ["gutterToday", "gutterDetail"] {
                guard let number = spacing[key]?.numberValue else { continue }
                spacing[key] = .number(rounded(min(max(number + step, limit.lowerBound), limit.upperBound)))
            }
            spacing["gutter"] = .number(rounded(d.pageMargin))
            json["spacing"] = spacing.value
        }

        if d.uppercaseLabels != o.uppercaseLabels {
            var label = EditableObject(json["sectionLabel"]) ?? EditableObject()
            label["uppercase"] = .bool(d.uppercaseLabels)
            json["sectionLabel"] = label.value
        }

        if d.glowOn != o.glowOn || d.glowColor != o.glowColor {
            if d.glowOn {
                var glow = EditableObject(json["pageGlow"]) ?? EditableObject([("height", .number(0.5)), ("opacity", .number(0.35))])
                if d.glowColor != o.glowColor || glow["color"] == nil {
                    glow["color"] = .string(d.glowColor)
                    // One colour for every page: a tab's own glow colour would hide the one just chosen.
                    glow["tabs"] = nil
                }
                json["pageGlow"] = glow.value
            } else {
                json["pageGlow"] = nil
            }
        }
    }

    /// Every corner of the ladder for a card corner of `newCard`, also the steps the file left to their defaults:
    /// each in the same proportion to the card as in the file, rounded to whole points and held in the radius limit.
    /// Square cards (a card corner of 0) say nothing about proportions, so then the corners take the fallback
    /// theme's (`ThemeDocumentRules.standardRadii`). Nil when the file's corners cannot be read (a required role
    /// missing or any corner not a number), as the app would not read them either.
    static func scaledRadii(_ radii: EditableObject, toCard newCard: Double) -> [(String, Double)]? {
        var file: [(String, Double)] = []
        for key in ThemeDocumentRules.radii {
            guard let v = radii[key]?.numberValue else { return nil }
            file.append((key, v))
        }
        for (key, fallback) in ThemeDocumentRules.radiusLadder {
            switch radii[key] {
            case nil, .null?: file.append((key, fallback))
            case let .number(v, _)?: file.append((key, v))
            default: return nil
            }
        }
        let fileCard = file.first { $0.0 == "card" }?.1 ?? 0
        let base = fileCard > 0 ? file : ThemeDocumentRules.standardRadii
        let baseCard = base.first { $0.0 == "card" }?.1 ?? 1
        let factor = newCard / baseCard
        let limit = ThemeDocumentRules.limits["radius"] ?? 0...32
        func held(_ v: Double) -> Double { min(max(v, limit.lowerBound), limit.upperBound) }
        return base.map { key, value in
            key == "card" ? (key, rounded(held(newCard))) : (key, held((value * factor).rounded()))
        }
    }

    /// Lets go of the groups tuned for the appearance the theme had before the editor switched it: the tab bar, the
    /// chrome, the washes, the sky and the area colours are dropped (the app draws its standard ones), the card takes
    /// the fallback theme's edge and the rings their own track. What the editor sets itself is written afresh anyway.
    static func dropAppearanceGroups(from json: inout EditableObject) {
        for key in ["tabBar", "chrome", "washes", "scene"] { json[key] = nil }
        if var palette = EditableObject(json["palette"]) {
            palette["areas"] = nil
            json["palette"] = palette.value
        }
        json["card"] = .object(ThemeDocumentRules.standardCard)
        if var ring = EditableObject(json["ring"]) {
            ring["trackOpacity"] = .null
            json["ring"] = ring.value
        }
    }

    /// `value` with every colour equal to `old` (opaque part, case ignored) replaced by `new`.
    static func replacingColour(_ old: String, with new: String, in value: ThemeJSON) -> ThemeJSON {
        switch value {
        case let .string(s): return s.prefix(7).uppercased() == old.prefix(7).uppercased() ? .string(new) : value
        case let .object(members): return .object(members.map { ($0.0, replacingColour(old, with: new, in: $0.1)) })
        case let .array(items): return .array(items.map { replacingColour(old, with: new, in: $0) })
        default: return value
        }
    }

    /// A number as a theme file writes it: whole points stay whole, others keep two places.
    static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}

/// The small colour sums the theme editor needs, by the contrast maths of the theme check (`Contrast`).
public enum ThemeColours {
    /// The readable minimum for text (WCAG AA for body text), the floor the theme check warns below.
    public static let readableMinimum = ThemeDocumentRules.contrastFloor

    /// The contrast of `foreground` (a translucent colour laid over the fill first) drawn over `background`, 1 to 21.
    public static func contrast(_ foreground: String, on background: String) -> Double {
        Contrast.ratio(foreground, on: background)
    }

    /// White or near-black, whichever reads better on `fill`.
    public static func readableInk(on fill: String) -> String {
        contrast("#FFFFFF", on: fill) >= contrast("#0A0A0A", on: fill) ? "#FFFFFF" : "#0A0A0A"
    }

    /// `base` with `amount` of `toward` laid over it, opaque.
    public static func mix(_ base: String, toward: String, amount: Double) -> String {
        let b = Contrast.rgba(base), o = Contrast.rgba(toward)
        func channel(_ x: Double, _ y: Double) -> Int {
            min(max(Int(((x * (1 - amount) + y * amount) * 255).rounded()), 0), 255)
        }
        return String(format: "#%02X%02X%02X", channel(b.0, o.0), channel(b.1, o.1), channel(b.2, o.2))
    }
}

/// A theme file's object being edited: members in file order, a key set in place (its repeats dropped), a key set to
/// nil removed, a new key added at the end.
struct EditableObject {
    private(set) var members: [(String, ThemeJSON)]

    init(_ members: [(String, ThemeJSON)] = []) { self.members = members }

    /// Nil unless `value` is an object.
    init?(_ value: ThemeJSON?) {
        guard case let .object(members)? = value else { return nil }
        self.members = members
    }

    var value: ThemeJSON { .object(members) }

    subscript(key: String) -> ThemeJSON? {
        get { members.last { $0.0 == key }?.1 }
        set {
            guard let newValue else {
                members.removeAll { $0.0 == key }
                return
            }
            if let i = members.firstIndex(where: { $0.0 == key }) {
                members[i].1 = newValue
                members = members.enumerated().filter { $0.offset <= i || $0.element.0 != key }.map(\.element)
            } else {
                members.append((key, newValue))
            }
        }
    }
}
