#if os(iOS)
import Foundation
import StrandCore
import StrandDesign

/// What the theme editor lets the wearer change, read from a theme (field mapping only) and written back into its file
/// by the core (`ThemeDraftRules` in StrandCore, which Android reaches as `theme.draft.apply`). Everything else in the
/// file stays as it was: only the keys of a value the wearer changed are written. Switching light or dark is the one
/// exception: the groups tuned for the old appearance give way to the standard look.
///
/// Colours are opaque or translucent hex strings for the one appearance the theme draws in (`dark`); a theme made for
/// one appearance writes one hex for both, as the bundled files do.
///
/// Analysis migration required: no. Themes change how the app looks, never a stored value.
/// A theme that follows the phone is edited as two drafts, one per appearance; `takeShared` carries what belongs to
/// neither from one to the other.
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
    /// The rings' own colours, nil while they take the scores' (`ringsAreOwn`): all three or none.
    var ringCharge: String?
    var ringEffort: String?
    var ringRest: String?
    /// The rings' own colours (Recovery, Strain, Sleep) while they are switched off; nil while they are on or were never
    /// other than the scores'.
    var keptRings: [String]?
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
    /// The card preset, nil while the theme's own card matches none and no preset was picked (`ThemeCardPreset`).
    var cardStyle: ThemeCardPreset?
    /// The kind of score ring the theme brings, nil while it names none (the wearer's setting then holds).
    var ringStyle: ScoreRingStyle?
    /// The rings' thickness against the standard one.
    var ringThickness: Double
    /// How the charts' lines are drawn: their colour, thickness, the newest reading's dot and the grid.
    var chartLine: ThemeLineInk
    var chartLineWidth: Double
    var chartDot: Bool
    var chartGrid: Bool
    /// What tells the sleep stages apart beside their colour.
    var stageMark: ThemeStageMark

    /// The source's appearance when it follows the system setting; the draft then starts from `prefersDark`.
    let sourceScheme: ThemeScheme

    init(theme: Theme, prefersDark: Bool) {
        let dark: Bool
        switch theme.scheme {
        case .dark: dark = true
        case .light: dark = false
        case .system: dark = prefersDark
        }
        func pick(_ pair: ThemeColorPair) -> String { Self.hex(pair, dark: dark) }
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
        if Self.ringsAreOwn(in: theme, dark: dark) {
            ringCharge = theme.palette?.chargePrimed.map(pick) ?? charge
            ringEffort = theme.palette?.ringEffort.map(pick) ?? effort
            ringRest = theme.palette?.ringRest.map(pick) ?? rest
        } else if let kept = theme.ring.kept.map({ [pick($0.charge), pick($0.effort), pick($0.rest)] }), kept != [charge, effort, rest] {
            keptRings = kept
        }
        titleFamily = theme.fonts.title.family
        figureFamily = theme.fonts.figure.family
        textFamily = theme.fonts.body.family
        cornerRadius = theme.radii.card
        pageMargin = theme.spacing.gutter
        uppercaseLabels = (theme.sectionLabel ?? .standard).uppercase
        glowOn = theme.pageGlow != nil
        glowColor = theme.pageGlow.map { pick($0.color) } ?? accent ?? pick(c.rest)
        sourceScheme = theme.scheme
        let card = theme.card
        cardStyle = ThemeCardPreset.matching(borderWidth: card.borderWidth, borderOpacity: card.borderOpacity,
                                             shadow: card.shadow, topHighlight: card.topHighlight,
                                             glassTop: card.glass?.top, glassBottom: card.glass?.bottom)
        ringStyle = theme.ring.style
        ringThickness = theme.ring.thickness
        let charts = theme.charts ?? .standard
        chartLine = charts.line
        chartLineWidth = charts.lineWidth
        chartDot = charts.endPoint
        chartGrid = charts.gridWidth > 0
        stageMark = (theme.sleepStages ?? .standard).mark
    }

    var ringsAreOwn: Bool { ringCharge != nil }

    private static func hex(_ pair: ThemeColorPair, dark: Bool) -> String { (dark ? pair.dark : pair.light).uppercased() }

    /// Whether the rings have colours of their own, in every appearance the theme has or in none (the core's
    /// `ThemeDraftRules.ringsAreOwn`).
    private static func ringsAreOwn(in theme: Theme, dark: Bool) -> Bool {
        let p = theme.palette, c = theme.colors
        let sides = (theme.scheme == .system ? [true, false] : [dark]).map { dark in
            func pick(_ pair: ThemeColorPair?) -> String? { pair.map { hex($0, dark: dark) } }
            return ThemeRingSide(charge: hex(p?.chargeLine ?? c.charge, dark: dark), effort: hex(p?.effortLine ?? c.effort, dark: dark),
                                 rest: hex(p?.restLine ?? c.rest, dark: dark), chargeModerate: pick(p?.chargeModerate),
                                 chargePrimed: pick(p?.chargePrimed), chargePeak: pick(p?.chargePeak),
                                 ringEffort: pick(p?.ringEffort), ringRest: pick(p?.ringRest))
        }
        return ThemeDraftRules.ringsAreOwn(sides, written: theme.ring.own)
    }

    /// Gives the rings colours of their own, the ones they had before or else the scores', or takes them back and keeps
    /// them for the next time.
    mutating func setOwnRings(_ on: Bool) {
        guard on != ringsAreOwn else { return }
        let scores = [charge, effort, rest]
        if on {
            let own = keptRings ?? scores
            ringCharge = own[0]
            ringEffort = own[1]
            ringRest = own[2]
            keptRings = nil
        } else {
            let own = [ringCharge ?? charge, ringEffort ?? effort, ringRest ?? rest]
            keptRings = own == scores ? nil : own
            ringCharge = nil
            ringEffort = nil
            ringRest = nil
        }
    }

    /// Takes from `other`, the theme's other appearance, everything that belongs to neither: name, fonts, shapes, the
    /// kind of rings and charts. The colours stay.
    mutating func takeShared(from other: ThemeDraft) {
        name = other.name
        titleFamily = other.titleFamily
        figureFamily = other.figureFamily
        textFamily = other.textFamily
        cornerRadius = other.cornerRadius
        pageMargin = other.pageMargin
        uppercaseLabels = other.uppercaseLabels
        glowOn = other.glowOn
        cardStyle = other.cardStyle
        ringStyle = other.ringStyle
        ringThickness = other.ringThickness
        chartLine = other.chartLine
        chartLineWidth = other.chartLineWidth
        chartDot = other.chartDot
        chartGrid = other.chartGrid
        stageMark = other.stageMark
    }

    /// Whether any colour differs from `original`'s, so the editor's colour reset has something to do (the core's
    /// `ThemeDraftValues.coloursDiffer`).
    func coloursDiffer(from original: ThemeDraft) -> Bool { values.coloursDiffer(from: original.values) }

    /// Takes every colour back from `original` (`ThemeDraftValues.withColours`); nothing else changes.
    mutating func resetColours(to original: ThemeDraft) {
        let v = values.withColours(of: original.values)
        accent = v.accent
        canvas = v.canvas
        surface = v.surface
        primaryText = v.primaryText
        secondaryText = v.secondaryText
        tertiaryText = v.tertiaryText
        charge = v.charge
        effort = v.effort
        rest = v.rest
        glowColor = v.glowColor
        ringCharge = v.ringCharge
        ringEffort = v.ringEffort
        ringRest = v.ringRest
        keptRings = v.keptRings
    }

    /// These values as the core's write-back rules read them.
    var values: ThemeDraftValues {
        ThemeDraftValues(name: name, dark: dark, accent: accent, canvas: canvas, surface: surface,
                         primaryText: primaryText, secondaryText: secondaryText, tertiaryText: tertiaryText,
                         charge: charge, effort: effort, rest: rest, titleFamily: titleFamily,
                         figureFamily: figureFamily, textFamily: textFamily, cornerRadius: cornerRadius,
                         pageMargin: pageMargin, uppercaseLabels: uppercaseLabels, glowOn: glowOn,
                         glowColor: glowColor, sourceScheme: sourceScheme.rawValue, cardStyle: cardStyle?.rawValue,
                         ringStyle: ringStyle?.rawValue, ringThickness: ringThickness,
                         chartLine: chartLine.rawValue, chartLineWidth: chartLineWidth, chartDot: chartDot,
                         chartGrid: chartGrid, stageMark: stageMark.rawValue, ringCharge: ringCharge,
                         ringEffort: ringEffort, ringRest: ringRest, keptRings: keptRings)
    }

    /// Writes every value that differs from `original` into `json`, a theme file's object, and leaves every other key
    /// as it is: the core's rules (`ThemeDraftRules.apply`), the same ones Android runs. `json` stays as it was when
    /// it cannot be written out as a theme file, which the check then refuses.
    /// `fixesAppearance` holds a theme that followed the phone in this draft's appearance.
    func apply(to json: inout [String: Any], from original: ThemeDraft, fixesAppearance: Bool = false) {
        var values = values
        values.fixesAppearance = fixesAppearance ? true : nil
        Self.rewrite(&json) { ThemeDraftRules.apply(values, from: original.values, to: $0) }
    }

    /// Writes both appearances of a theme that follows the phone, each into its own side (`ThemeDraftRules.applySides`).
    static func apply(_ sides: [(draft: ThemeDraft, original: ThemeDraft)], to json: inout [String: Any]) {
        rewrite(&json) { ThemeDraftRules.applySides(sides.map { ($0.draft.values, $0.original.values) }, to: $0) }
    }

    private static func rewrite(_ json: inout [String: Any], _ rules: (Data) -> Data?) {
        guard JSONSerialization.isValidJSONObject(json), let data = try? JSONSerialization.data(withJSONObject: json),
              let out = rules(data),
              let object = (try? JSONSerialization.jsonObject(with: out)) as? [String: Any] else { return }
        json = object
    }
}

/// The editor's live contrast hint, by the theme check's own maths (the core's `ThemeColours`).
enum ThemeContrast {
    /// The readable minimum for text (WCAG AA for body text).
    static let minimum = ThemeColours.readableMinimum

    /// The contrast of `foreground` drawn over `background` (an opaque fill), 1 to 21.
    static func ratio(_ foreground: String, on background: String) -> Double {
        ThemeColours.contrast(foreground, on: background)
    }
}
#endif
