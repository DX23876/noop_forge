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
                         chartGrid: chartGrid, stageMark: stageMark.rawValue)
    }

    /// Writes every value that differs from `original` into `json`, a theme file's object, and leaves every other key
    /// as it is: the core's rules (`ThemeDraftRules.apply`), the same ones Android runs. `json` stays as it was when
    /// it cannot be written out as a theme file, which the check then refuses.
    func apply(to json: inout [String: Any], from original: ThemeDraft) {
        guard JSONSerialization.isValidJSONObject(json), let data = try? JSONSerialization.data(withJSONObject: json),
              let out = ThemeDraftRules.apply(values, from: original.values, to: data),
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
