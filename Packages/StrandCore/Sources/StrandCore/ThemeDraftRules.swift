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
    /// The card preset (`ThemeCardPreset` raw value), nil while the theme's card matches none and no preset was picked.
    public var cardStyle: String?
    /// The kind of score ring the theme brings (`ring.style`), nil while it names none and none was picked.
    public var ringStyle: String?
    /// The score rings' thickness (`ring.thickness`); nil in a draft from before the editor had it, which writes
    /// nothing.
    public var ringThickness: Double?
    /// The colour of a chart's main line (`charts.line`: `data` or `neutral`). This and the four below are nil in a draft
    /// from before the editor had them, which writes nothing.
    public var chartLine: String?
    /// The main line's thickness (`charts.lineWidth`).
    public var chartLineWidth: Double?
    /// Whether the newest reading has a dot (`charts.endPoint`).
    public var chartDot: Bool?
    /// Whether a chart draws its grid (`charts.gridWidth` above 0).
    public var chartGrid: Bool?
    /// The second mark of the sleep stages (`sleepStages.mark`: `plain`, `height` or `pattern`).
    public var stageMark: String?
    /// The three rings' own colours, apart from the colours their scores have everywhere else; nil while the rings take
    /// those.
    public var ringCharge: String?
    public var ringEffort: String?
    public var ringRest: String?
    /// The rings' own colours (Recovery, Strain, Sleep) while they are switched off, so switching them on again brings
    /// them back (`ring.kept`); nil while they are on, or were never other than the scores'.
    public var keptRings: [String]?
    /// Holds a theme that follows the phone in the draft's appearance, also when no colour changed.
    public var fixesAppearance: Bool?

    public init(name: String, dark: Bool, accent: String?, canvas: String, surface: String, primaryText: String,
                secondaryText: String, tertiaryText: String, charge: String, effort: String, rest: String,
                titleFamily: String, figureFamily: String, textFamily: String, cornerRadius: Double,
                pageMargin: Double, uppercaseLabels: Bool, glowOn: Bool, glowColor: String, sourceScheme: String,
                cardStyle: String? = nil, ringStyle: String? = nil, ringThickness: Double? = nil,
                chartLine: String? = nil, chartLineWidth: Double? = nil, chartDot: Bool? = nil, chartGrid: Bool? = nil,
                stageMark: String? = nil, ringCharge: String? = nil, ringEffort: String? = nil,
                ringRest: String? = nil, keptRings: [String]? = nil, fixesAppearance: Bool? = nil) {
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
        self.cardStyle = cardStyle
        self.ringStyle = ringStyle
        self.ringThickness = ringThickness
        self.chartLine = chartLine
        self.chartLineWidth = chartLineWidth
        self.chartDot = chartDot
        self.chartGrid = chartGrid
        self.stageMark = stageMark
        self.ringCharge = ringCharge
        self.ringEffort = ringEffort
        self.ringRest = ringRest
        self.keptRings = keptRings
        self.fixesAppearance = fixesAppearance
    }

    /// These values with every colour taken from `original` (the editor's reset): accent, canvas, surface, the three
    /// text colours, the three score colours, the rings' own and the page glow's colour. Nothing else changes.
    public func withColours(of original: ThemeDraftValues) -> ThemeDraftValues {
        var out = self
        out.accent = original.accent
        out.canvas = original.canvas
        out.surface = original.surface
        out.primaryText = original.primaryText
        out.secondaryText = original.secondaryText
        out.tertiaryText = original.tertiaryText
        out.charge = original.charge
        out.effort = original.effort
        out.rest = original.rest
        out.glowColor = original.glowColor
        out.ringCharge = original.ringCharge
        out.ringEffort = original.ringEffort
        out.ringRest = original.ringRest
        out.keptRings = original.keptRings
        return out
    }

    /// Whether any colour differs from `original`'s (the reset has something to do).
    public func coloursDiffer(from original: ThemeDraftValues) -> Bool {
        withColours(of: original) != self
    }

    /// Whether the rings have colours of their own.
    public var ringsAreOwn: Bool { ringCharge != nil || ringEffort != nil || ringRest != nil }

    /// Whether the rings' own colours, or those kept while they are off, differ from `original`'s.
    func ringsDiffer(from original: ThemeDraftValues) -> Bool {
        ringCharge != original.ringCharge || ringEffort != original.ringEffort || ringRest != original.ringRest
            || keptRings != original.keptRings
    }
}

/// One appearance's ring colours as a theme file holds them, each beside its score's, for `ThemeDraftRules.ringsAreOwn`.
/// A key the file leaves out is nil.
public struct ThemeRingSide: Codable, Equatable, Sendable {
    public var charge: String
    public var effort: String
    public var rest: String
    public var chargeModerate: String?
    public var chargePrimed: String?
    public var chargePeak: String?
    public var ringEffort: String?
    public var ringRest: String?

    public init(charge: String, effort: String, rest: String, chargeModerate: String?, chargePrimed: String?,
                chargePeak: String?, ringEffort: String?, ringRest: String?) {
        self.charge = charge
        self.effort = effort
        self.rest = rest
        self.chargeModerate = chargeModerate
        self.chargePrimed = chargePrimed
        self.chargePeak = chargePeak
        self.ringEffort = ringEffort
        self.ringRest = ringRest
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

    /// `file`, a theme that follows the phone, with what the wearer changed in its light version, its dark version or
    /// both written into that side alone, so the theme goes on following the phone. Each draft holds one appearance and
    /// came from the file as it was. What belongs to no appearance (name, fonts, shapes) is written once, from the first
    /// draft. Nil as `apply` is, or for a draft that changed its own appearance.
    public static func applySides(_ sides: [(draft: ThemeDraftValues, original: ThemeDraftValues)], to file: Data) -> Data? {
        guard file.count <= ThemeDocument.maxBytes, sides.allSatisfy({ $0.draft.dark == $0.original.dark }),
              var root = try? ThemeJSON.parse(file, maxDepth: ThemeDocumentRules.maxDepth),
              EditableObject(root) != nil else { return nil }
        // The switch for the rings' own colours belongs to both appearances, so both write what it changed.
        let ringsChanged = sides.contains { $0.draft.ringsDiffer(from: $0.original) }
        let keepsRings = sides.contains { !$0.draft.ringsAreOwn && $0.draft.keptRings != nil }
        for (index, pair) in sides.enumerated() {
            var (draft, original) = pair
            if index > 0 {
                // Only the colours of a second draft: a corner or margin written twice would move twice.
                let glowOn = sides[0].draft.glowOn
                draft = original.withColours(of: draft)
                draft.glowOn = glowOn
            }
            let side = ThemeSide(dark: draft.dark), before = side.projected(root)
            guard var json = EditableObject(before) else { return nil }
            // One side read as a theme of that appearance alone, so the ordinary rules write it.
            draft.sourceScheme = draft.dark ? "dark" : "light"
            original.sourceScheme = draft.sourceScheme
            draft.fixesAppearance = nil
            if keepsRings, !draft.ringsAreOwn, draft.keptRings == nil { draft.keptRings = [draft.charge, draft.effort, draft.rest] }
            write(draft, from: original, into: &json, writesRings: ringsChanged)
            root = side.merged(json.value, projectedFrom: before, into: root, other: otherSide(of: root, dark: !draft.dark))
        }
        return Data(root.canonicalText.utf8)
    }

    /// The colours the side that was not edited takes for a key the edit added: that side's own ring and band colours.
    private static func otherSide(of file: ThemeJSON, dark: Bool) -> [String: String] {
        let colors = EditableObject(EditableObject(ThemeSide(dark: dark).projected(file))?["colors"])
        func colour(_ key: String) -> String? { if case let .string(s)? = colors?[key] { return s }; return nil }
        var out: [String: String] = [:]
        out["ringEffort"] = colour("effort")
        out["ringRest"] = colour("rest")
        if let charge = colour("charge") { for (key, value) in freshChargeBands(for: charge) { out[key] = value } }
        return out
    }

    /// Whether a theme's rings have colours of their own. `written` is the file's own word for it (`ring.own`) and
    /// decides. A file without it, from before the key, is read from its colours, one side per appearance the theme
    /// has: a ring clearly off its score's colour counts, and the Recovery ring only where its bands are the shades the
    /// editor writes for a picked colour. The themes that ship tune a ring a little against its score, and some give
    /// the Recovery bands a ramp of their own; neither is a colour the wearer picked.
    public static func ringsAreOwn(_ sides: [ThemeRingSide], written: Bool?) -> Bool {
        if let written { return written }
        func apart(_ ring: String?, _ score: String) -> Bool {
            guard let ring else { return false }
            let a = Contrast.rgba(ring), b = Contrast.rgba(score)
            return max(abs(a.0 - b.0), abs(a.1 - b.1), abs(a.2 - b.2)) > ringShade
        }
        return sides.contains { side in
            if apart(side.ringEffort, side.effort) || apart(side.ringRest, side.rest) { return true }
            guard let primed = side.chargePrimed, apart(primed, side.charge) else { return false }
            let bands = [side.chargeModerate, primed, side.chargePeak].map { $0?.uppercased() }
            return bands == freshChargeBands(for: primed).map { $0.1.uppercased() }
        }
    }

    /// The widest step of one colour channel (0 to 1) at which a ring still counts as its score's colour.
    static let ringShade = 0.16

    /// `writesRings`: the other appearance changed the switch for the rings' own colours or a colour of theirs, so this
    /// one writes its own too.
    static func write(_ d: ThemeDraftValues, from o: ThemeDraftValues, into json: inout EditableObject, writesRings: Bool = false) {
        if d.name != o.name { json["name"] = .string(d.name.trimmingCharacters(in: .whitespacesAndNewlines)) }

        let coloursChanged = d.accent != o.accent || d.canvas != o.canvas || d.surface != o.surface
            || d.primaryText != o.primaryText || d.secondaryText != o.secondaryText
            || d.tertiaryText != o.tertiaryText || d.charge != o.charge || d.effort != o.effort || d.rest != o.rest
        // A theme that followed the system takes one appearance once its colours are set for one; a changed
        // appearance writes every colour, so the theme draws what the editor showed.
        let schemeWritten = d.dark != o.dark || (d.sourceScheme == "system" && (coloursChanged || d.fixesAppearance == true))
        if schemeWritten { json["scheme"] = .string(d.dark ? "dark" : "light") }
        if d.dark != o.dark { dropAppearanceGroups(from: &json, dark: d.dark) }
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
        // Rings with colours of their own stay as they are while the scores' colours change.
        let ringsAreOwn = d.ringsAreOwn
        /// `ring` names the palette key the score's ring draws in; `picked` is a colour the wearer chose, which the
        /// ring takes even where the theme left it to the chart style.
        func writeData(_ value: String, colour: String, ink: String, paletteKey: String, ring: String?, picked: Bool) {
            colors[colour] = .string(value)
            // Words in the data colour on a card: the colour moved toward the text, so it stays readable.
            colors[ink] = .string(ThemeColours.mix(value, toward: d.dark ? "#FFFFFF" : "#000000", amount: 0.3))
            if palette?[paletteKey] != nil { palette?[paletteKey] = .string(value) }
            if let ring, !ringsAreOwn, picked || palette?[ring] != nil {
                if palette == nil { palette = EditableObject() }
                palette?[ring] = .string(value)
            }
        }
        if changed(d.charge, o.charge) {
            writeData(d.charge, colour: "charge", ink: "chargeInk", paletteKey: "chargeLine", ring: nil, picked: false)
            // The Charge ring draws from the bands, not from `charge`: bands drawn as shades of the old colour keep
            // their steps on the new one, any others (a traffic light, or none) become shades of it. The two lowest
            // bands carry the warning and stay.
            if d.charge != o.charge, !ringsAreOwn {
                let bands = shadedChargeBands(in: palette ?? EditableObject(), from: o.charge, to: d.charge)
                    ?? freshChargeBands(for: d.charge)
                if palette == nil { palette = EditableObject() }
                for (key, value) in bands { palette?[key] = .string(value) }
            }
        }
        if changed(d.effort, o.effort) {
            writeData(d.effort, colour: "effort", ink: "effortInk", paletteKey: "effortLine", ring: "ringEffort",
                      picked: d.effort != o.effort)
        }
        if changed(d.rest, o.rest) {
            writeData(d.rest, colour: "rest", ink: "restInk", paletteKey: "restLine", ring: "ringRest",
                      picked: d.rest != o.rest)
        }
        func setPalette(_ members: [(String, String)]) {
            if palette == nil { palette = EditableObject() }
            for (key, value) in members { palette?[key] = .string(value) }
        }
        // Back to nil, a ring takes its score's colour again.
        if d.ringCharge != o.ringCharge { setPalette(freshChargeBands(for: d.ringCharge ?? d.charge)) }
        if d.ringEffort != o.ringEffort { setPalette([("ringEffort", d.ringEffort ?? d.effort)]) }
        if d.ringRest != o.ringRest { setPalette([("ringRest", d.ringRest ?? d.rest)]) }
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
        if d.figureFamily != o.figureFamily {
            setFamily(d.figureFamily, roles: ["figure"])
            // The figure size was set for the face that just went, and no field of the editor could take it back.
            if var typography = EditableObject(json["typography"]), typography["figureScale"] != nil {
                typography["figureScale"] = .number(1)
                json["typography"] = typography.value
            }
        }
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

        // A picked preset writes the whole card; a changed appearance (which reset the card above) writes it again.
        if d.cardStyle != o.cardStyle || d.dark != o.dark,
           let preset = d.cardStyle.flatMap(ThemeCardPreset.init(rawValue:)) {
            json["card"] = .object(preset.card)
        }

        // Rings of their own are named as such, whatever their colours: one close to its score's is still the wearer's.
        let writesOwnRings = writesRings || d.ringsDiffer(from: o)
            || (ringsAreOwn && (d.charge != o.charge || d.effort != o.effort || d.rest != o.rest))
        if d.ringStyle != o.ringStyle || d.ringThickness != o.ringThickness || writesOwnRings {
            var ring = EditableObject(json["ring"])
                ?? EditableObject([("trackOpacity", .null), ("cap", .string("round")), ("thickness", .number(1))])
            if d.ringStyle != o.ringStyle { ring["style"] = d.ringStyle.map { .string($0) } }
            if let thickness = d.ringThickness, thickness != o.ringThickness {
                let limit = ThemeDocumentRules.limits["ringThickness"] ?? 0.5...2
                ring["thickness"] = .number(rounded(min(max(thickness, limit.lowerBound), limit.upperBound)))
            }
            if writesOwnRings {
                let kept = ringsAreOwn ? nil : d.keptRings.flatMap { $0.count == ThemeDocumentRules.keptRings.count ? $0 : nil }
                ring["own"] = ringsAreOwn ? .bool(true) : kept.map { _ in .bool(false) }
                ring["kept"] = kept.map { .object(Array(zip(ThemeDocumentRules.keptRings, $0.map(ThemeJSON.string)))) }
            }
            json["ring"] = ring.value
        }

        if d.chartLine != o.chartLine || d.chartLineWidth != o.chartLineWidth || d.chartDot != o.chartDot
            || d.chartGrid != o.chartGrid {
            var charts = EditableObject(json["charts"]) ?? EditableObject()
            if let line = d.chartLine, line != o.chartLine { charts["line"] = .string(line) }
            if let width = d.chartLineWidth, width != o.chartLineWidth {
                let limit = ThemeDocumentRules.limits["chartLineWidth"] ?? 1...5
                charts["lineWidth"] = .number(rounded(min(max(width, limit.lowerBound), limit.upperBound)))
            }
            if let dot = d.chartDot, dot != o.chartDot { charts["endPoint"] = .bool(dot) }
            // Back on, the grid has its ordinary width again.
            if let grid = d.chartGrid, grid != o.chartGrid { charts["gridWidth"] = grid ? nil : .number(0) }
            json["charts"] = charts.value
        }

        // The mark belongs to no appearance, so it stays when a changed one reset the stage colours above.
        if let mark = d.stageMark, mark != o.stageMark || (d.dark != o.dark && mark != "plain") {
            var stages = EditableObject(json["sleepStages"]) ?? EditableObject()
            stages["mark"] = .string(mark)
            json["sleepStages"] = stages.value
        }

        if d.glowOn != o.glowOn || d.glowColor != o.glowColor {
            if d.glowOn {
                var glow = EditableObject(json["pageGlow"]) ?? EditableObject([("height", .number(0.5)), ("opacity", .number(0.35))])
                // Switched on, a glow has this appearance's colour also where the other one wrote its own first.
                if d.glowColor != o.glowColor || !o.glowOn || glow["color"] == nil {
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

    /// The Charge bands the ring shows as shades of the Recovery colour, re-derived for `new`.
    static let shadedBandKeys = ["chargeModerate", "chargePrimed", "chargePeak"]

    /// The upper Charge bands (`chargeModerate`, `chargePrimed`, `chargePeak`) of `palette` moved from `old` to `new`,
    /// when all three are shades of `old`: each keeps its hue step, its saturation in proportion and its lightness
    /// step from the Recovery colour. `chargeDepleted` and `chargeLow` carry the warning and stay as they are. Nil
    /// when the colour did not change, a band is missing or not a plain colour, or the bands are a ramp of different
    /// hues (a traffic light).
    static func shadedChargeBands(in palette: EditableObject, from old: String, to new: String) -> [(String, String)]? {
        guard ThemeColours.isColour(old), ThemeColours.isColour(new),
              old.prefix(7).uppercased() != new.prefix(7).uppercased() else { return nil }
        let base = ThemeColours.hsl(old)
        guard base.s >= ThemeColours.shadeMinimumSaturation else { return nil }
        var bands: [(String, (h: Double, s: Double, l: Double))] = []
        for key in shadedBandKeys {
            guard case let .string(value)? = palette[key], ThemeColours.isColour(value) else { return nil }
            let band = ThemeColours.hsl(value)
            guard band.s >= ThemeColours.shadeMinimumSaturation,
                  abs(ThemeColours.hueStep(from: base.h, to: band.h)) <= ThemeColours.shadeHueTolerance else { return nil }
            bands.append((key, band))
        }
        let target = ThemeColours.hsl(new)
        return bands.map { key, band in
            let hue = target.h + ThemeColours.hueStep(from: base.h, to: band.h)
            let saturation = min(max(target.s * band.s / base.s, 0), 1)
            let lightness = min(max(target.l + band.l - base.l, 0.05), 0.95)
            return (key, ThemeColours.hex(h: hue, s: saturation, l: lightness))
        }
    }

    /// The upper bands as shades of a Recovery colour the wearer picked, for a theme whose bands were not shades of its
    /// own: a step darker, the colour itself, a step lighter.
    static func freshChargeBands(for new: String) -> [(String, String)] {
        let c = ThemeColours.hsl(new)
        return zip(shadedBandKeys, [-0.08, 0, 0.08]).map { key, step in
            (key, step == 0 ? String(new.prefix(7)) : ThemeColours.hex(h: c.h, s: c.s, l: min(max(c.l + step, 0.05), 0.95)))
        }
    }

    /// Lets go of the groups tuned for the appearance the theme had before the editor switched it: the tab bar, the
    /// chrome, the washes, the sky, the area colours and the colours of pulse, energy, age and food are dropped (the app
    /// draws its standard ones), the card takes the fallback theme's edge and the rings their own track. A theme made
    /// light also leaves the place it stood on: its picture is dark at night and under the cards, where a light theme's
    /// words are dark too. What the editor sets itself is written afresh anyway.
    static func dropAppearanceGroups(from json: inout EditableObject, dark: Bool) {
        for key in ["tabBar", "chrome", "washes", "scene", "sleepStages", "rating", "pulse", "burn", "age", "intake"] { json[key] = nil }
        if var trail = EditableObject(json["trail"]) {
            trail["asleep"] = nil
            json["trail"] = trail.value
        }
        if !dark, case let .string(name)? = json["background"], name.hasPrefix("scene:") { json["background"] = nil }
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

/// One appearance of a theme file that has two.
struct ThemeSide {
    let dark: Bool
    private var key: String { dark ? "dark" : "light" }
    private var otherKey: String { dark ? "light" : "dark" }

    /// `value` with every colour of two sides replaced by this one's.
    func projected(_ value: ThemeJSON) -> ThemeJSON {
        switch value {
        case let .object(members):
            if ThemeAdjustment.isPair(value), let own = members.first(where: { $0.0 == key }) { return own.1 }
            return .object(members.map { ($0.0, projected($0.1)) })
        case let .array(items): return .array(items.map(projected))
        default: return value
        }
    }

    /// `edited`, this side after an edit, written back into `file`; `before` is this side as it was. A colour that
    /// changed keeps the file's other side. `other` holds that side's colour for a key the file did not have.
    func merged(_ edited: ThemeJSON, projectedFrom before: ThemeJSON?, into file: ThemeJSON?, other: [String: String],
                key name: String = "") -> ThemeJSON {
        if let before, let file, edited == before { return file }
        switch edited {
        case let .object(members):
            let was = EditableObject(before), full = file.flatMap { ThemeAdjustment.isPair($0) ? nil : EditableObject($0) }
            return .object(members.map { key, value in
                (key, merged(value, projectedFrom: was?[key], into: full?[key], other: other, key: key))
            })
        case let .array(items):
            guard case let .array(was)? = before, case let .array(full)? = file, was.count == items.count, full.count == items.count
            else { return edited }
            return .array(items.indices.map { merged(items[$0], projectedFrom: was[$0], into: full[$0], other: other) })
        case let .string(new) where ThemeColours.isColour(new):
            var rest = other[name].map(ThemeJSON.string)
            if case let .object(pair)? = file, let side = pair.first(where: { $0.0 == otherKey }) { rest = side.1 }
            if case let .string(old)? = file, ThemeColours.isColour(old) { rest = .string(old) }
            guard let rest, rest != edited else { return edited }
            return .object([(key, edited), (otherKey, rest)])
        default: return edited
        }
    }
}

/// The theme editor's three ready card looks, each a whole `card` group. A theme whose card is none of them keeps its
/// own until one is picked (`matching` answers nil for it).
public enum ThemeCardPreset: String, CaseIterable, Codable, Sendable {
    /// The fill alone: no rim, no shadow, no top light, no glass.
    case flat
    /// The fill with a thin white rim.
    case outlined
    /// A faint white gradient over the fill, a hairline rim and the top light.
    case glass

    /// The `card` group this preset writes, in the canonical key order.
    var card: [(String, ThemeJSON)] {
        let v = values
        return [("borderOpacity", .number(v.borderOpacity)), ("borderWidth", .number(v.borderWidth)),
                ("glass", v.glass.map { .object([("bottom", .number($0.bottom)), ("top", .number($0.top))]) } ?? .null),
                ("shadow", .bool(v.shadow)), ("topHighlight", .bool(v.topHighlight))]
    }

    /// The preset's card values.
    public var values: (borderWidth: Double, borderOpacity: Double, shadow: Bool, topHighlight: Bool,
                        glass: (top: Double, bottom: Double)?) {
        switch self {
        case .flat: return (0, 0, false, false, nil)
        case .outlined: return (1, 0.14, false, false, nil)
        case .glass: return (0.75, 0.1, false, true, (0.06, 0.01))
        }
    }

    /// The preset a card's values are, nil when they match none (compared to a hundredth of a point or a percent).
    public static func matching(borderWidth: Double, borderOpacity: Double, shadow: Bool, topHighlight: Bool,
                                glassTop: Double?, glassBottom: Double?) -> ThemeCardPreset? {
        func same(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.005 }
        return allCases.first { preset in
            let v = preset.values
            guard same(v.borderWidth, borderWidth), same(v.borderOpacity, borderOpacity), v.shadow == shadow,
                  v.topHighlight == topHighlight else { return false }
            switch (v.glass, glassTop, glassBottom) {
            case (nil, nil, _): return true
            case let (g?, top?, bottom): return same(g.top, top) && same(g.bottom, bottom ?? 0)
            default: return false
            }
        }
    }

    /// The preset of the `card` group in `file`, a theme file's JSON; nil when it matches none or cannot be read.
    public static func matching(file: Data) -> ThemeCardPreset? {
        guard file.count <= ThemeDocument.maxBytes,
              let root = try? ThemeJSON.parse(file, maxDepth: ThemeDocumentRules.maxDepth),
              let card = EditableObject(EditableObject(root)?["card"]) else { return nil }
        func number(_ key: String) -> Double? { card[key]?.numberValue }
        func flag(_ key: String) -> Bool? { if case let .bool(b)? = card[key] { return b }; return nil }
        let glass = EditableObject(card["glass"])
        guard let width = number("borderWidth"), let opacity = number("borderOpacity"), let shadow = flag("shadow"),
              let highlight = flag("topHighlight") else { return nil }
        return matching(borderWidth: width, borderOpacity: opacity, shadow: shadow, topHighlight: highlight,
                        glassTop: glass?["top"]?.numberValue, glassBottom: glass?["bottom"]?.numberValue)
    }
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

    /// The widest hue step, in degrees, at which a band still counts as a shade of the Recovery colour.
    static let shadeHueTolerance = 20.0
    /// Below this saturation a colour has no hue to speak of, so a band cannot be called its shade.
    static let shadeMinimumSaturation = 0.15

    /// Whether `value` is a `#RRGGBB` or `#RRGGBBAA` colour.
    static func isColour(_ value: String) -> Bool {
        guard value.hasPrefix("#") else { return false }
        let digits = value.dropFirst()
        return (digits.count == 6 || digits.count == 8) && digits.allSatisfy(\.isHexDigit)
    }

    /// `hex`'s opaque part as hue (degrees, 0 to 360), saturation and lightness (0 to 1).
    static func hsl(_ hex: String) -> (h: Double, s: Double, l: Double) {
        let c = Contrast.rgba(hex)
        let high = max(c.0, c.1, c.2), low = min(c.0, c.1, c.2), l = (high + low) / 2
        guard high > low else { return (0, 0, l) }
        let span = high - low
        let s = l > 0.5 ? span / (2 - high - low) : span / (high + low)
        var h: Double
        if high == c.0 { h = (c.1 - c.2) / span + (c.1 < c.2 ? 6 : 0) }
        else if high == c.1 { h = (c.2 - c.0) / span + 2 }
        else { h = (c.0 - c.1) / span + 4 }
        h *= 60
        return (h, s, l)
    }

    /// The signed hue step from `a` to `b`, the short way round: -180 to 180 degrees.
    static func hueStep(from a: Double, to b: Double) -> Double {
        var step = (b - a).truncatingRemainder(dividingBy: 360)
        if step > 180 { step -= 360 }
        if step < -180 { step += 360 }
        return step
    }

    /// The opaque `#RRGGBB` of hue `h` (degrees, any turn), saturation `s` and lightness `l` (0 to 1).
    static func hex(h: Double, s: Double, l: Double) -> String {
        let hue = ((h.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) / 360
        func channel(_ t0: Double) -> Int {
            var t = t0
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            let q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q
            let v: Double
            if t < 1.0 / 6 { v = p + (q - p) * 6 * t }
            else if t < 0.5 { v = q }
            else if t < 2.0 / 3 { v = p + (q - p) * (2.0 / 3 - t) * 6 }
            else { v = p }
            return min(max(Int((v * 255).rounded()), 0), 255)
        }
        return String(format: "#%02X%02X%02X", channel(hue + 1.0 / 3), channel(hue), channel(hue - 1.0 / 3))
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
