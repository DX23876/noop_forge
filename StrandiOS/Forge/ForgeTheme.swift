#if os(iOS)
import SwiftUI
import UIKit
import StrandDesign
import StrandAnalytics

/// Tokens for the redesigned iPhone UI (2026-11, "New design (preview)"). A separate set on purpose: the
/// shipped design keeps reading `StrandPalette` untouched while both run side by side. Light is the warm
/// "Schmiede" world (stone, copper), dark is "Nacht" (slate, gold). Charge, Effort and Rest keep their
/// meaning (green, orange, violet) in both.
enum ForgeColor {
    static func dyn(_ light: UInt32, _ dark: UInt32, light la: CGFloat = 1, dark da: CGFloat = 1) -> Color {
        Color(UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            let alpha = trait.userInterfaceStyle == .dark ? da : la
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        })
    }

    static let canvas = NoopVisualStyle.canvas
    /// A warm brown for light-mode shadows, so depth on sand is not grey.
    static let shadowTint = NoopVisualStyle.shadowTint
    static let card = NoopVisualStyle.surface
    static let raised = NoopVisualStyle.inset
    /// The theme's text colours (`primaryText`, `secondaryText`, `tertiaryText` in its JSON). For the five calm and
    /// colourful profiles they are the shared `ForgeHex` values (secondary D8/B8, tertiary C4/94), which Android's
    /// `ForgeColors` draws too. `Tools/gen_themes.py` and `ChromeContrastTests` hold them to 4.5:1 on every theme's
    /// canvas, card and inset; `Tools/test_forge_text_contrast.py` checks that these read the theme.
    static let text = NoopVisualStyle.themed(\.primaryText)
    static let secondary = NoopVisualStyle.themed(\.secondaryText)
    /// Secondary text on a see-through surface: the picture behind it takes contrast the plain tone cannot spare.
    static let secondaryOnPicture = dyn(0x000000, 0xFFFFFF, light: 0.72, dark: 0.78)
    /// Text over a photo that is dark in both appearances (the Food score's still life).
    static let onDarkPhoto = Color.white
    static let onDarkPhotoSecondary = Color.white.opacity(0.78)
    static let tertiary = NoopVisualStyle.themed(\.tertiaryText)
    /// The guided session's stage: black in both appearances, so the step and the pulse read from a distance.
    static let guidedStage = Color.black
    static let fill = dyn(0x767680, 0x767680, light: 0.13, dark: 0.26)
    static let separator = dyn(0x3C3C43, 0x545458, light: 0.18, dark: 0.55)
    static let hairline = dyn(0xFFFFFF, 0xFFFFFF, light: 0.9, dark: 0.12)
    static var accent: Color { StrandPalette.forgeAccent }
    static var onAccent: Color { StrandPalette.forgeOnAccent }
    /// The Training area's one accent, a strong orange (#F05A00 light, #FF7A00 dark; trial 2026-12-05, was OpenGym's
    /// green #248A3D / #30D158): everything to press in Training wears it, on neutral cards. It matches the tab's own
    /// colour, and it is more saturated than Effort's orange so the two are not mistaken.
    /// A theme may recolour it as the training area's chrome (`palette.areas.training`); every older theme keeps it.
    static var trainingAccent: Color { ThemeArea.training.accent(or: trainingOrange) }
    private static let trainingOrange = dyn(0xF05A00, 0xFF7A00)
    /// Text on the training accent: white on the light-mode orange, black on the bright dark-mode one.
    static var onTrainingAccent: Color { ThemeArea.training.onAccent(or: onTrainingOrange) }
    private static let onTrainingOrange = dyn(0xFFFFFF, 0x000000)
    /// A destructive action's word or symbol (remove, delete): Apple's accessible system red, never a fill.
    static let destructive = dyn(0xD70015, 0xFF6961)
    /// Nutrition's action colour, a warm sand like the oats and almonds of its picture: the app's blue read as
    /// foreign on the page, and yellow is the fat ring's (owner, 2026-11-28). Text on it is dark in both
    /// appearances. Android's Forge palette (`FoodInk.actionSand`) carries the same values.
    /// A theme may recolour the three as the nutrition area's chrome (`palette.areas.nutrition`).
    static var nutritionAccent: Color { ThemeArea.nutrition.accent(or: nutritionSand) }
    private static let nutritionSand = dyn(0xE6D5B8, 0xE3CFA8)
    static var onNutritionAccent: Color { ThemeArea.nutrition.onAccent(or: onNutritionSand) }
    private static let onNutritionSand = dyn(0x3A2A14, 0x2A1E0C)
    /// The same sand as text or tint on a card, dark enough to read on white.
    static var nutritionInk: Color { ThemeArea.nutrition.ink(or: nutritionSandInk) }
    private static let nutritionSandInk = dyn(0x7A5A2A, 0xE3CFA8)
    /// Training's data colour beside the orange: graphite for strength (volume, muscles, routines).
    /// Controls stay orange; data and pictures take their own matched colours, Effort and energy orange.
    static let trainingData = dyn(0x3A3A3F, 0xC7C7CC)

    /// Charge, Effort and Rest and their inks, from the active theme.
    static let charge = NoopVisualStyle.themed(\.charge)
    static let effort = NoopVisualStyle.themed(\.effort)
    static let rest = NoopVisualStyle.themed(\.rest)
    static let chargeInk = NoopVisualStyle.themed(\.chargeInk)
    static let effortInk = NoopVisualStyle.themed(\.effortInk)
    static let restInk = NoopVisualStyle.themed(\.restInk)

    /// Cycle phases. The luteal half reads in Rest violet; the others have their own hues so a phase is
    /// never mistaken for a score.
    static let cyclePeriod = dyn(0xC94A63, 0xFF7A93)
    static let cycleFollicular = dyn(0x21877B, 0x5FD3C4)
    static let cycleShift = dyn(0xB07A0C, 0xE8B64A)
    static let cycleFertile = dyn(0x4E9F2E, 0x9BDB6B)
    /// Text on a period-red fill, the cycle page's primary button: white on the light red (4.5:1), black on the
    /// bright dark-mode pink (8.5:1).
    static let onCyclePeriod = dyn(0xFFFFFF, 0x000000)

    /// Food: calories in ember red, the three macronutrients in their own luminous hues (magenta, azure, yellow), so
    /// the four rings of the Food page never blur into each other and a ring is never mistaken for a score. Android's `ForgePalette` carries the same values.
    static let food = dyn(0xD42A1C, 0xFF4B33)
    static let protein = dyn(0x7C3AED, 0xB173FF)
    static let carbs = dyn(0x0A6FD1, 0x3DB8FF)
    static let fat = dyn(0xB58900, 0xFFD60A)

    /// Nutrient marks: each nutrient its own hue, chosen by what it is found in or known for (fish in sea
    /// blue, iron in red, vitamin D in sun yellow), so a long list can be read by colour. Android's
    /// `ForgePalette` carries the same values.
    static let nutrientSea = dyn(0x0E7490, 0x22D3EE)
    static let nutrientOlive = dyn(0x4D7C0F, 0xA3E635)
    static let nutrientLeaf = dyn(0x15803D, 0x4ADE80)
    static let nutrientRed = dyn(0xB91C1C, 0xF87171)
    static let nutrientSun = dyn(0xA16207, 0xFDE047)
    static let nutrientCitrus = dyn(0xC2410C, 0xFB923C)
    static let nutrientSlate = dyn(0x475569, 0xA5B4C8)
    static let nutrientSky = dyn(0x0369A1, 0x7DD3FC)
    static let nutrientIndigo = dyn(0x4338CA, 0xA5B4FC)
    static let nutrientRose = dyn(0xBE185D, 0xFB7185)
    static let nutrientCopper = dyn(0x9A3412, 0xF0A07A)

    /// The per-tab wash at the top of a plain screen, from the active theme (`washes` in its JSON). Colorful gives
    /// each area its own colour; the calm profiles stay close to their canvas and differ only slightly from tab to tab.
    static func wash(_ tab: ForgeTab) -> Color {
        let washes = ThemeStore.current.resolvedWashes
        switch tab {
        case .today: return washes.today.color
        case .training: return washes.training.color
        case .sleep: return washes.sleep.color
        case .health: return washes.health.color
        case .nutrition: return washes.nutrition.color
        }
    }

    /// The Energy page's wash: a warm amber glow in Colorful, the Health wash in the calm profiles.
    static var energyWash: Color { ThemeStore.current.resolvedWashes.energy.color }

    /// The tab bar's colour for the open tab: each area its own, as Apple's apps do, under a theme whose tab tint is
    /// `areas` (`ThemeTabBar.tint`, Colorful); the accent on every tab otherwise.
    static func tabTint(_ tab: ForgeTab?) -> Color {
        guard ThemeStore.current.resolvedTabBar.tint == .areas else { return accent }
        switch tab {
        case .today: return ThemeStore.current.resolvedChrome.tabToday.color
        // The page's own orange (calm-chrome round, 2026-12-14): the bar was green while the page spoke orange.
        case .training: return trainingAccent
        // The theme's chrome tokens (`ThemeChrome.tabSleep` ...), the same values as before themes by default.
        case .sleep: return ThemeStore.current.resolvedChrome.tabSleep.color
        case .health: return ThemeStore.current.resolvedChrome.tabHealth.color
        case .nutrition: return food
        case nil: return ThemeStore.current.resolvedChrome.tabOther.color
        }
    }

    /// The colour of a measure's trend line on a tile of `tab`: the page's one colour (owner, 2026-12-18), or the
    /// measure's own under a theme that colours its lines (`ThemeLineColor.measure`).
    static func line(_ key: String, on tab: ForgeTab) -> Color {
        ThemeControls.active.lines == .measure ? ForgeMeasureWidget.tint(key) : tabTint(tab)
    }
}

/// The primary areas of the redesign; Nutrition joined on 2026-11-21 (owner).
enum ForgeTab: Int, CaseIterable {
    case today, training, sleep, health, nutrition
}

enum ForgeFont {
    /// SF Rounded at `size`, grown with the reader's text size. Figures under 34 points follow Dynamic Type
    /// up to half again their size; larger ones sit inside rings of a fixed diameter and keep their size.
    /// A theme that sets the figure role draws it in its face at the figure weight for the size.
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        guard !ThemeFonts.isDefault(.figure) else { return .system(size: scaled(size), weight: weight, design: .rounded) }
        return ThemeFonts.font(.figure, size: scaled(size), weight: ThemeFonts.figureWeight(size: size).fontWeight)
    }

    /// The point size for the current text size. Read per body evaluation, so a change of text size reaches
    /// every figure the next time its view draws.
    static func scaled(_ size: CGFloat, category: UIContentSizeCategory = UIApplication.shared.preferredContentSizeCategory) -> CGFloat {
        guard size < 34 else { return size }
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let grown = UIFontMetrics(forTextStyle: .body).scaledValue(for: size, compatibleWith: traits)
        return min(grown, size * 1.5)
    }
    // Every role below resolves through the active theme (`ThemeFonts`). A role the theme leaves at its default
    // draws exactly what it drew before themes; a themed role takes the theme's family and weight, and a family
    // that is not installed falls back to the system face.

    /// Titles in SF Rounded, the face of the ring figures, so the words and the numbers belong together.
    static var largeTitle: Font {
        ThemeFonts.isDefault(.title) ? StrandFont.title1 : ThemeFonts.font(.title, style: .title, defaultWeight: .bold)
    }
    /// A tab's title in its one-row header: small, the picture and the rings are the page. A theme's
    /// `ThemeTypography.headerTitleScale` grows it (Lumen's large title); at 1 it is the title3 it always was. The
    /// grown title is relative to title3, so it follows the text size and the app's cap on it (`.dynamicTypeSize`) live.
    static var headerTitle: Font {
        let scale = ThemeTypography.active.headerTitleScale
        return ThemeFonts.font(.title, style: .title3, scale: CGFloat(scale), defaultWeight: .bold,
                               defaultDesign: .rounded)
    }
    static var section: Font { ThemeFonts.font(.section, style: .title3, defaultWeight: .bold) }
    static var cardTitle: Font { ThemeFonts.font(.headline, style: .headline, defaultWeight: .semibold) }
    /// A value in a card: SF Rounded at medium weight, so the figure is large without shouting; its unit
    /// sits beside it in footnote grey.
    /// The large head figures (40 pt and up) are light: a big thin number reads calmer than a heavy one.
    static func figure(_ size: CGFloat) -> Font {
        ThemeFonts.font(.figure, size: scaled(size), weight: ThemeFonts.figureWeight(size: size).fontWeight,
                        defaultDesign: .rounded).monospacedDigit()
    }
    static var body: Font { ThemeFonts.font(.body, style: .subheadline, defaultWeight: .regular) }
    /// A row's name and figures in a card (a stage, its share and length): body size at semibold.
    static var rowLabel: Font { ThemeFonts.font(.label, style: .subheadline, defaultWeight: .semibold) }
    /// The clock marks under a timeline.
    static var axis: Font { ThemeFonts.font(.caption, style: .caption2, defaultWeight: .medium) }
    static var caption: Font { ThemeFonts.font(.caption, style: .footnote, defaultWeight: .regular) }
    static var overDate: Font { ThemeFonts.font(.label, style: .footnote, defaultWeight: .semibold) }
    /// Longer editorial text (a note, a coach line): the system serif unless the theme names a face.
    static var editorial: Font { ThemeFonts.font(.editorial, style: .body, defaultWeight: .regular, defaultDesign: .serif) }

    // Text at any text style, themed by rule (`ThemeFonts.role(style:weight:design:)`): exactly the literal
    // `.system(style, design:, weight:)` it replaces while the theme leaves that role alone. The mapping from every
    // literal is in docs/fork/design/THEME_TOKEN_MAP.md; the names below are its most frequent combinations.

    /// Interface text at `style`; a nil weight is the style's own (semibold for `.headline`).
    static func text(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        ThemeFonts.text(style, weight: weight)
    }
    /// SF Rounded text at `style`: a title from `.title3` up, a figure below (a value, a count, a score word).
    static func roundedText(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        ThemeFonts.text(style, weight: weight, design: .rounded)
    }
    /// Text at a fixed point size that does not follow Dynamic Type (a label inside a drawn mark, a fixed tile).
    static func fixed(_ size: CGFloat, _ weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        ThemeFonts.fixed(size, weight: weight, design: design)
    }

    /// A button's word, an emphasised line in a card: callout at semibold.
    static var calloutStrong: Font { text(.callout, .semibold) }
    /// A row's title or an emphasised paragraph: body at semibold.
    static var bodyStrong: Font { text(.body, .semibold) }
    /// A small emphasised label (a column head, a value under a chart): footnote at semibold.
    static var footnoteStrong: Font { text(.footnote, .semibold) }
    /// A tag, a chip's word, a legend's name: caption at semibold.
    static var captionStrong: Font { text(.caption, .semibold) }
    /// The smallest text (a unit under a figure, a footnote mark): caption2 at its own weight.
    static var micro: Font { text(.caption2) }
    /// The smallest emphasised text (a badge, a day letter): caption2 at semibold.
    static var microStrong: Font { text(.caption2, .semibold) }
    /// A card's headline figure or short title in SF Rounded: headline at bold.
    static var headlineFigure: Font { roundedText(.headline, .bold) }

    /// A figure's unit (ms, bpm, h) beside a figure of `size` points (as passed to `figure(_:)`): half its size in
    /// every theme (`ThemeTypography.unitSize`).
    static func unit(figure size: CGFloat) -> Font { ThemeTypography.active.unitFont(figureSize: scaled(size)) }
}

extension Text {
    /// A figure that carries its units ("7 h 21 min", "82 bpm"): the digits at `size`, the units at half of it and in
    /// secondary grey. A text that does not begin with a figure is drawn whole.
    static func forgeFigure(_ value: String, _ size: CGFloat) -> Text {
        .figure(value, font: ForgeFont.figure(size), unitFont: ForgeFont.unit(figure: size),
                unitColor: ForgeColor.secondary.forgeUnit)
    }
}

/// The three spacing tokens of the active theme; every other spacing stays a number at its call site.
enum ForgeSpacing {
    /// The page's side margin.
    static var gutter: CGFloat { CGFloat(ThemeStore.current.spacing.gutter) }
    /// Inside a card.
    static var cardPadding: CGFloat { CGFloat(ThemeStore.current.spacing.cardPadding) }
    /// Between two cards.
    static var cardGap: CGFloat { CGFloat(ThemeStore.current.spacing.cardGap) }
    /// Today's side margin: the page margin of every other page (owner, 2026-12-26: one margin everywhere). The theme's
    /// own `gutterToday` step (22 in Colorful) moved the cards sideways between Today and the page behind a card.
    static var gutterToday: CGFloat { gutter }
    /// Where a page's header controls end: the circle sits in a 44 pt target, so the target reaches past the margin and
    /// the circle ends on the cards' edge.
    static var headerTrailing: CGFloat { max(0, gutter - (44 - ForgeHeaderIcon.circle) / 2) }
    /// A pushed page's side margin; a shared screen takes the same one (`NoopMetrics.pageMargin`).
    static var gutterDetail: CGFloat { CGFloat(ThemeStore.current.spacing.gutterDetail) }
    /// The gap between the cards of a page's stack where it was 14 (the tabs, Trends).
    static var cardGapTab: CGFloat { CGFloat(ThemeStore.current.spacing.cardGapTab) }
    /// The gap between the cards of a page's stack where it was 16 (Energy, AgeLess, Cycle, Nutrition).
    static var cardGapDetail: CGFloat { CGFloat(ThemeStore.current.spacing.cardGapDetail) }
}

// MARK: - Background

/// The header's way to the coach. Any two are equal: a bare closure in the environment never compares equal, so
/// each pass of the tab shell redrew every page that reads it.
struct ForgeCoachOpener: Equatable {
    let open: (CoachEntryPage) -> Void
    static func == (lhs: Self, rhs: Self) -> Bool { true }
    func callAsFunction(_ page: CoachEntryPage) { open(page) }
}

extension EnvironmentValues {
    /// The tab a page was pushed from, so a shared screen takes its tab's wash under the new design.
    @Entry var forgeTab: ForgeTab = .today
    /// Opens the coach from a main page's header (`ForgeCoachButton`); nil while the coach is off, which hides
    /// the button. Set once by the tab shell.
    @Entry var forgeOpenCoach: ForgeCoachOpener? = nil
    /// Today sets how solid its surfaces are over the picture; nil leaves a card to Card transparency.
    @Entry var forgeSurfaceOpacity: Double? = nil
    /// Set by the tab shell on its sheets (`forgeSheetChrome()`): a page's backdrop draws the theme's glow fainter
    /// there, so every sheet has one look.
    @Entry var forgeSheet: Bool = false
}

/// `ForgeBackground` for shared screens: the tab comes from the environment.
struct ForgeSharedScreenBackground: View {
    @Environment(\.forgeTab) private var tab
    var body: some View { ForgeBackground(tab: tab) }
}

/// `ForgeStatusBarScrim` in the colour of the area a shared screen was opened from.
struct ForgeSharedStatusBarScrim: View {
    @Environment(\.forgeTab) private var tab
    var body: some View { ForgeStatusBarScrim(tab: tab) }
}

/// The page backdrop. Precedence follows the shipped app: the custom photo, then the day-cycle sky, then
/// the plain canvas with a faint per-tab wash. The sky reads the SAME switch the shipped design uses, but
/// defaults it off here (see `ForgeDesignPrefs.skyDefaultInNewDesign`).
struct ForgeBackground: View {
    let tab: ForgeTab
    /// A page's own wash in place of its tab's (Energy's amber).
    var wash: Color? = nil
    /// Only Today's own page carries the motif; everything pushed from it takes the area's colour.
    var showsMotif = false
    @AppStorage(SceneBackgroundPrefs.enabledKey) private var sky = ForgeDesignPrefs.skyDefaultInNewDesign
    @AppStorage(SkyBehindCardsPrefs.enabledKey) private var behindCards = false
    @ObservedObject private var photo = BackgroundImageStore.shared
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue
    @Environment(\.forgeSheet) private var inSheet

    var body: some View {
        ZStack(alignment: .top) {
            ForgeColor.canvas
            // A theme with an atmosphere (`ThemeScene.atmosphere`) is not one flat tone: morning light
            // from the top, a deeper sand toward the bottom.
            if NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.drawsAtmosphere && !photo.isActive {
                ForgeEmberAtmosphere()
            }
            // A theme's glow at the top of the page (`ThemePageGlow`); none for a theme without one.
            if !photo.isActive, let glow = NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.pageGlow {
                ForgePageGlow(glow: glow, tab: tab, strength: inSheet ? ForgePageGlow.sheetStrength : 1,
                              onFlatCanvas: !NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.drawsAtmosphere)
            }
            if photo.isActive {
                // Today's own page keeps the photo clear; every other page veils it for its text.
                BackgroundImageBackdrop(veil: !showsMotif)
            } else if sky && showsMotif && behindCards {
                // Behind every card the scene stays put; at its default height it scrolls with the page
                // instead (`ForgeScrollingMotif`), so the timeline below the rings sits on the quiet canvas.
                ForgeTodayMotif()
            }
            // Otherwise the plain system canvas, Apple's grouped grey or black: the colour belongs to the
            // content, not to a wash behind every page. A photo or the sky is the opt-in backdrop.
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A theme's tinted wash from the top of a page (`ThemePageGlow`): the tab's colour at the glow's opacity at the top
/// edge, fading out by the glow's share of the screen's height. It carries no information.
///
/// The fade to the canvas is vertical and reaches nothing exactly at the glow's height. The elliptical gradient alone
/// did not: its radius is a share of its frame's full size, so it was still lit where the frame was clipped and the
/// glow ended in a hard line across the page (photo round 2026-12-23, about 45 % down).
///
/// The page scrolls over this, so it must stay cheap: on a flat canvas the fade is the canvas colour laid over the
/// glow, which gives the same pixels as a mask without its extra pass on every frame.
struct ForgePageGlow: View {
    let glow: ThemePageGlow
    let tab: ForgeTab
    /// A share of the glow's own opacity: 1 on a page, `sheetStrength` on a sheet.
    var strength: Double = 1
    /// Whether the glow stands on the plain canvas. Over anything else (`ForgeEmberAtmosphere`) it is masked instead.
    var onFlatCanvas = true

    /// How strong the glow is on a sheet: a faint version of the page's.
    static let sheetStrength = 0.5

    var body: some View {
        let color = glow.color(forTab: Self.key(tab)).color
        let top = glow.opacity * strength
        GeometryReader { proxy in
            let height = proxy.size.height * glow.height
            let light = EllipticalGradient(colors: [color.opacity(top), color.opacity(top * 0.6), color.opacity(top * 0.25)],
                                           center: .top, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: proxy.size.width * 1.6, height: height * 2)
                .frame(width: proxy.size.width, height: height, alignment: .top)
            if onFlatCanvas {
                light.clipped().overlay { Self.fade(ForgeColor.canvas) { 1 - $0 } }
            } else {
                light.mask { Self.fade(.black) { $0 } }.clipped()
            }
        }
    }

    /// `color` from the top to the bottom at `opacity` of the glow's share left there: an eased fall (smoothstep), so
    /// no step can be seen where it ends.
    private static func fade(_ color: Color, _ opacity: (Double) -> Double) -> LinearGradient {
        LinearGradient(stops: zip([0, 0.25, 0.5, 0.75, 1], [1, 0.84, 0.5, 0.16, 0]).map { at, left in
            .init(color: color.opacity(opacity(left)), location: at)
        }, startPoint: .top, endPoint: .bottom)
    }

    private static func key(_ tab: ForgeTab) -> KeyPath<ThemePageGlowTabs, ThemeColorPair?> {
        switch tab {
        case .today: return \.today
        case .training: return \.training
        case .sleep: return \.sleep
        case .health: return \.health
        case .nutrition: return \.nutrition
        }
    }
}

/// Depth for a theme with an atmosphere (`ThemeScene.atmosphere`): a soft warm glow at the top edge and a slow
/// fade to a deeper sand at the bottom, in the theme's `atmosphereGlow` and `atmosphereFoot` (#FFC77A and #DBBD8F by
/// default, warm sand). It carries no information and stays quiet behind every card.
struct ForgeEmberAtmosphere: View {
    var body: some View {
        let scene = ThemeStore.current.resolvedScene
        ZStack {
            LinearGradient(colors: [.clear, scene.atmosphereFoot.color.opacity(0.38)],
                           startPoint: .center, endPoint: .bottom)
            RadialGradient(colors: [scene.atmosphereGlow.color.opacity(0.34), .clear],
                           center: UnitPoint(x: 0.5, y: 0.0), startRadius: 0, endRadius: 420)
        }
    }
}

/// The band under the status bar on a tab's own page: the page's own backdrop again, shown over the status
/// bar's height and fading out just under it, so cards scrolled up stop under the clock instead of running
/// through it. Today keeps its own edges (`ForgeTodayEdges`), drawn the same way.
struct ForgeStatusBarScrim: View {
    let tab: ForgeTab
    /// How far below the status bar the backdrop fades out.
    private static let fade: CGFloat = 10

    var body: some View {
        // The status bar's height comes from the window: a view that ignores the safe area, as this one must
        // to reach the top edge, is told an inset of zero.
        let top = Self.statusBarHeight
        // The backdrop is laid out at the page's full size, so it lines up with the one behind the page, then cut to
        // the band before it is masked: the page scrolls under this, and a mask over the whole screen costs a
        // screenful of extra drawing on every frame.
        GeometryReader { proxy in
            ForgeBackground(tab: tab)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .frame(height: top + Self.fade, alignment: .top)
                .clipped()
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0),
                                           .init(color: .black, location: top / max(top + Self.fade, 1)),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
        }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    static var statusBarHeight: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        return window?.safeAreaInsets.top ?? 0
    }
}

/// Today's day-cycle picture, whole: no fade and no veil, the day's sheet ends it. A light page takes no night
/// sky, which would leave the status bar's dark clock unreadable, so its evening stays at sunset and its small
/// hours at dawn. On a dark page the night keeps its moon, raised past the title.
/// Today's scene as part of the page: drawn at the top of the scroll content, so it leaves with the rings and
/// the timeline below never reads over clouds. Nothing when a photo is the backdrop, the sky is off, or the
/// scene is set to stand behind every card (then `ForgeBackground` keeps it fixed).
struct ForgeScrollingMotif: View {
    @AppStorage(SceneBackgroundPrefs.enabledKey) private var sky = ForgeDesignPrefs.skyDefaultInNewDesign
    @AppStorage(SkyBehindCardsPrefs.enabledKey) private var behindCards = false
    @ObservedObject private var photo = BackgroundImageStore.shared

    var body: some View {
        if sky && !behindCards && !photo.isActive {
            // Scroll content starts under the status bar and `ignoresSafeArea` does not carry a background of
            // it above that, so the picture is raised over the bar itself; without that a black band stood
            // under the clock wherever the scene was not already raised (every hour but the night's).
            ForgeTodayMotif(raise: ForgeStatusBarScrim.statusBarHeight)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct ForgeTodayMotif: View {
    @Environment(\.colorScheme) private var colorScheme
    /// On: the scene fills the page behind every card. Off: as in the shipped design, it stands behind the
    /// rings and fades into the canvas, so the cards below rest on a quiet ground.
    @AppStorage(SkyBehindCardsPrefs.enabledKey) private var behindCards = false
    /// How far above its frame the picture must reach: the status bar's height when the frame starts below it
    /// (the scroll content), zero when the frame already covers the whole screen (`ForgeBackground`).
    var raise: CGFloat = 0

    var body: some View {
        scene
            // Calmer than the painting itself (calm-chrome round, owner 2026-12-14): the rings are the colour on
            // this page, the morning behind them is atmosphere. A little darker since 2026-12-18, so only the rings glow.
            .saturation(Self.saturation)
            .brightness(colorScheme == .dark ? -0.1 : -0.03)
    }

    @ViewBuilder private var scene: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let height = behindCards ? Self.height : Self.heroHeight
        let fades = !behindCards
        if colorScheme == .light {
            SceneScreenBackground(hour: ForgeToday.lightPageSceneHour(hour), height: height + raise, fades: fades)
                .offset(y: -raise)
        } else if hour >= 21 || hour <= 4 {
            // The night is raised past the title already, further than any status bar is tall.
            let lift = max(110, raise)
            SceneScreenBackground(hour: hour, height: height + lift, fades: fades).offset(y: -lift)
        } else {
            SceneScreenBackground(hour: hour, height: height + raise, fades: fades).offset(y: -raise)
        }
    }

    /// Taller than any iPhone, so the picture always reaches the sheet.
    private static let height: CGFloat = 960
    /// Down to just under the rings card, where the scene has faded out.
    private static let heroHeight: CGFloat = 384
    /// How much of the painting's colour the page keeps.
    private static let saturation: Double = 0.6
}

// MARK: - Glass cards

/// A card's plain surface for content laid out by hand (routines, focus areas, a night's figures): the same
/// fill and the same transparency as `forgeCard` (Today's own over its picture, Card transparency elsewhere), so a
/// fully clear setting leaves no stray box behind.
struct ForgeCardSurface: View {
    var radius: CGFloat = ForgeRadius.inner
    /// The card's own tone, or the warm inset for a block laid inside a card (a note's factors).
    var tone: Color = ForgeColor.card
    @AppStorage(CardAppearancePrefs.opacityKey) private var opacityPercent = ForgeCardModifier.defaultGlassPercent
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.forgeSurfaceOpacity) private var surfaceOpacity

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let style = ThemeStore.current.card
        shape
            .fill(tone.opacity(reduceTransparency ? 1 : surfaceOpacity ?? Double(opacityPercent) / 100))
            // The theme's flat rim on a card's own tone, as `forgeCard` draws it (none for the calm and colourful
            // profiles); a block laid inside a card keeps none.
            .overlay {
                if style.borderWidth > 0 && tone == ForgeColor.card {
                    shape.strokeBorder(ThemeStore.current.resolvedChrome.cardHighlight.color.opacity(style.borderOpacity),
                                       lineWidth: style.borderWidth)
                }
            }
    }
}


/// A redesign card: a clear, unblurred fill that follows the existing Card transparency setting, with a soft
/// shadow in light mode. When the person never set a transparency, the redesign uses its
/// own glass default (the prototype's look) instead of the shipped design's solid 100 %.
struct ForgeCardModifier: ViewModifier {
    var radius: CGFloat = 26
    var padding: CGFloat = 16
    /// A wash of this colour from the top edge, drawn in the card's own shape so it reaches every edge and follows
    /// the corners (the Today card's advice colour, owner 2026-11-28).
    var wash: Color? = nil
    /// The redesign's glass when no Card transparency was ever chosen.
    static let defaultGlassPercent = CardAppearancePrefs.forgeDefaultPercent
    @AppStorage(CardAppearancePrefs.opacityKey) private var opacityPercent = ForgeCardModifier.defaultGlassPercent
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.forgeSurfaceOpacity) private var surfaceOpacity
    @Environment(\.forgeTab) private var tab

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let opacity = reduceTransparency ? 1 : surfaceOpacity ?? Double(opacityPercent) / 100
        // The card's own colour, or its tab's, under a theme with tinted cards (`ThemeCardTint`).
        let tint: Color? = ThemeCardTint.isDrawn ? wash ?? ForgeColor.tabTint(tab) : nil
        let light = colorScheme == .light
        let style = ThemeStore.current.card
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(shape)
            .background {
                ZStack {
                    shape.fill(ForgeColor.card.opacity(opacity))
                    // A theme's glass: a faint white from the top edge down, over the fill.
                    if let glass = style.glass {
                        shape.fill(LinearGradient(colors: [.white.opacity(glass.top), .white.opacity(glass.bottom)],
                                                  startPoint: .top, endPoint: .bottom))
                    }
                    // Off in the calm themes (calm-chrome round, owner 2026-12-14); a theme with tinted cards
                    // (`ThemeCardTint`) lays each card's colour over its surface, or its tab's, fainter.
                    if let tint {
                        let strength = ThemeCardTint.strength(dark: !light)
                        let share = (wash == nil ? ThemeCardTint.pageShare : 1) * opacity
                        shape.fill(LinearGradient(colors: [tint.opacity(strength.top * share), tint.opacity(strength.foot * share)],
                                                  startPoint: .top, endPoint: .bottom))
                    }
                }
                // Depth: the card catches light from above, and rests on two shadows, a tight one that
                // seats it and a wide one that lifts it.
                .overlay {
                    if style.topHighlight {
                        shape.strokeBorder(
                            LinearGradient(colors: [.white.opacity(light ? 0.9 : 0.10), .white.opacity(0)],
                                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.35)),
                            lineWidth: 1)
                    }
                }
                // A theme's flat rim (none for the calm and colourful profiles).
                .overlay {
                    if style.borderWidth > 0 {
                        shape.strokeBorder((tint ?? ThemeStore.current.resolvedChrome.cardHighlight.color)
                                               .opacity(style.borderOpacity),
                                           lineWidth: style.borderWidth)
                    }
                }
                .modifier(ForgeCardShadow(drawn: light && style.shadow))
            }
    }
}

/// A card's two shadows. Not attached at all where they would be clear (a dark page, a theme without shadows): each is
/// a blur of the card's shape on every card of a scrolling page.
private struct ForgeCardShadow: ViewModifier {
    let drawn: Bool

    func body(content: Content) -> some View {
        if drawn {
            content
                .shadow(color: ForgeColor.shadowTint.opacity(0.10), radius: 3, x: 0, y: 1)
                .shadow(color: ForgeColor.shadowTint.opacity(0.12), radius: 18, x: 0, y: 8)
        } else {
            content
        }
    }
}

/// Corner radii of the redesign: one for every card, one for a filled block inside a card. Small marks (bars,
/// ticks) keep their own few-point rounding.
enum ForgeRadius {
    // From the active theme. The calm and colourful profiles keep Apple's tight grouped cards, 14 and 10, where 22
    // and 16 read as soft and bubbly.
    static var card: CGFloat { CGFloat(ThemeStore.current.radii.card) }
    static var inner: CGFloat { CGFloat(ThemeStore.current.radii.inner) }
    /// A field, a segmented control, a menu.
    static var control: CGFloat { CGFloat(ThemeStore.current.radii.control) }
    /// A button that is not a capsule.
    static var button: CGFloat { CGFloat(ThemeStore.current.radii.button) }
    /// A large panel or sheet.
    static var panel: CGFloat { CGFloat(ThemeStore.current.radii.panel) }

    // The ladder for every other corner (docs/fork/design/THEME_TOKEN_MAP.md), each step the number the screens drew
    // before themes. Hairline marks of 3 points and less and drawings keep their literal.
    /// 4: a small mark or fill inside a card (a bar, a lane, a swatch).
    static var xs: CGFloat { CGFloat(ThemeStore.current.radii.xs) }
    /// 6: a small block (a stage lane's well, a badge, a thumbnail).
    static var s: CGFloat { CGFloat(ThemeStore.current.radii.s) }
    /// 8: a chip or a small tile.
    static var m: CGFloat { CGFloat(ThemeStore.current.radii.m) }
    /// 16: a large tile or a row block.
    static var l: CGFloat { CGFloat(ThemeStore.current.radii.l) }
    /// 18: a board tile.
    static var tile: CGFloat { CGFloat(ThemeStore.current.radii.tile) }
    /// 20: a dialog or a sheet drawn by hand.
    static var sheet: CGFloat { CGFloat(ThemeStore.current.radii.sheet) }
    /// 22: a soft card (an explainer, a highlighted block).
    static var xl: CGFloat { CGFloat(ThemeStore.current.radii.xl) }
    /// 24: a large picture or feature card.
    static var feature: CGFloat { CGFloat(ThemeStore.current.radii.feature) }
    /// 28: the largest stage (a hero card, a full-width picture).
    static var xxl: CGFloat { CGFloat(ThemeStore.current.radii.xxl) }
}

/// Opacities of the redesign, by role, instead of a dozen near-equal literals.
enum ForgeOpacity {
    /// A domain colour washed behind an icon or a small figure.
    static let wash: Double = 0.16
    /// A band or range drawn behind marks (a target, a zone).
    static let band: Double = 0.24
    /// A kind colour laid faintly over a whole surface (a session card), so a week reads by colour without shouting.
    static let veil: Double = 0.08
}

extension View {
    /// Lets a control be touched `beyond` its drawn edge without taking more room, so one drawn smaller than 44 pt
    /// still answers over 44 pt. Goes on the button's label. Inside a horizontal scroll row a touch outside the row's
    /// own bounds is cut off, so there the height itself has to be 44 pt.
    func tapArea(_ beyond: CGFloat) -> some View { contentShape(Rectangle().inset(by: -beyond)) }

    func forgeCard(radius: CGFloat = ForgeRadius.card, padding: CGFloat = ForgeSpacing.cardPadding, wash: Color? = nil) -> some View {
        modifier(ForgeCardModifier(radius: radius, padding: padding, wash: wash))
    }

    /// Small round or capsule glass control (header buttons, chips over a sky).
    func forgeGlassCapsule() -> some View {
        self.liquidGlass(in: Capsule())
    }
}

// MARK: - Header

/// The strap's ring in a page header, on the same glass as its neighbours, and only while it needs attention or charges (owner
/// 2026-11-28 and 2026-12-03: `StrapBatteryDisplayState.needsAttention`). Otherwise it takes no room at all.
struct ForgeHeaderBattery: View {
    @WatchedStrap(.battery, .link) private var live: LiveState

    var body: some View {
        if DashboardBatteryButton.state(live).needsAttention(hoursRemaining: live.batteryEstimate?.hoursRemaining) {
            DashboardBatteryButton(size: ForgeHeaderIcon.circle, plainGround: true, showsPercent: false, percentInside: true)
                .forgeGlassCapsule()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }
}

/// The round control of a page header (owner 2026-11-28: one style for all of them): a symbol on the glass circle the
/// other controls use, or on the accent for the one control that leads (the coach).
/// 34 points with a 15-point symbol, inside a 44-point target.
/// Something new behind it (the bell with unread notifications) shows as a small dot on the circle: the calm-chrome round
/// (owner 2026-12-14) took away the amber fill, the glow and the pulse it had before.
struct ForgeHeaderIcon: View {
    /// Every round control of a header is this wide, the strap's ring too.
    static let circle: CGFloat = 34

    let symbol: String
    var prominent = false
    /// Marks the control while there is something new behind it.
    var glowing = false

    var body: some View {
        // Smaller and all the same glass (owner, 2026-12-18): the filled blue plus was the loudest thing in the
        // header. The prominent one keeps its place by its glyph's colour.
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(prominent ? ForgeColor.accent : ForgeColor.text)
            .frame(width: Self.circle, height: Self.circle)
            .modifier(ForgeHeaderGlass(enabled: true))
            .overlay(alignment: .topTrailing) {
                if glowing {
                    Circle().fill(Self.glow)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(ForgeColor.canvas, lineWidth: 1.5))
                        .offset(x: 1, y: -1)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    /// The colour of the new-items dot: the theme's warning chrome (`palette.status.warning`), else the amber.
    static var glow: Color { ThemePalette.warning(or: StrandPalette.metricAmber) }
}

private struct ForgeHeaderGlass: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.forgeGlassCapsule() } else { content }
    }
}

/// A tab's header in one row: the title with the date beside it, the strap's ring, optional extra buttons and
/// the gear that opens the You page. One row leaves the height to the page. The date gives way first when space runs out.
struct ForgeLargeHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    var subtitle: String? = nil
    /// Today's header (owner 2026-11-28): the date and the wearer's status on a line of their own under the title,
    /// the status tappable (`ForgeStatusChip`).
    var showsStatus = false
    let onProfile: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topRow
            // Today's date and status take a row of their own, so the chip keeps its words when the
            // header carries four buttons beside the title.
            if showsStatus { statusRow }
        }
    }

    private var topRow: some View {
        HStack(alignment: .center, spacing: 0) {
            if showsStatus {
                titleText.legibleOnPhoto()
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        titleText
                        dateText
                    }
                    titleText
                }
                .legibleOnPhoto()
            }
            Spacer(minLength: 8)
            // Only while it needs attention (owner 2026-11-28): a strap that is not connected or will not last the
            // night. The level inside the ring, the size of the other controls.
            ForgeHeaderBattery()
            trailing()
            // A gear rather than the wearer's picture (owner 2026-12-06): the page it opens holds the settings, and
            // a gear is where people look for them.
            Button(action: onProfile) {
                ForgeHeaderIcon(symbol: "gearshape")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Profile and settings"))
        }
        .padding(.leading, ForgeSpacing.gutter)
        .padding(.trailing, ForgeSpacing.headerTrailing)
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            ForgeTodayDate(text: dateLine).legibleOnPhoto()
            ForgeStatusChip()
            Spacer(minLength: 0)
        }
        .padding(.leading, ForgeSpacing.gutter)
        .padding(.trailing, ForgeSpacing.headerTrailing)
        .padding(.top, -6)
    }

    private var dateLine: String {
        subtitle ?? Repository.logicalDay(Date()).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale))
    }

    private var dateText: some View {
        Text(dateLine)
            .font(ForgeFont.roundedText(.footnote, .medium))
            .foregroundStyle(ForgeColor.text.opacity(0.75))
            .lineLimit(1)
    }

    private var titleText: some View {
        Text(title)
            .font(ForgeFont.headerTitle)
            .foregroundStyle(ForgeColor.text)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}

extension ForgeLargeHeader where Trailing == EmptyView {
    init(title: LocalizedStringKey, subtitle: String? = nil, onProfile: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, showsStatus: false, onProfile: onProfile, trailing: { EmptyView() })
    }
}

extension Color {
    /// A figure's unit colour: the theme's unit tone (`ThemeTypography.unitTone`) when it sets one, else this colour.
    var forgeUnit: Color { ThemeTypography.active.unitColor(otherwise: self) }
}

/// A section title in the redesign: bold, with an optional trailing link in the accent colour.
struct ForgeSectionTitle: View {
    let title: LocalizedStringKey
    var action: (label: LocalizedStringKey, run: () -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            // The theme's section label (`ThemeSectionLabel`): the bold title3 in primary text unless the theme sets
            // its own case, tracking, size and tone.
            let label = ThemeSectionLabel.active
            Text(title).font(label.font).tracking(label.tracking)
                .textCase(label.uppercase ? .uppercase : nil)
                .foregroundStyle(label.isStandard ? ForgeColor.text : label.color).legibleOnPhoto()
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let action {
                Button(action: action.run) {
                    Text(action.label).font(ForgeFont.body).foregroundStyle(ForgeColor.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 12)
        .legibleOnPhoto()
    }
}

/// Capsule chip in the redesign (reply chips, quick actions).
struct ForgeChip: View {
    let title: String
    var systemImage: String? = nil
    var prominent = false
    /// A prominent chip's colour; the app accent unless the page has its own action colour (Nutrition).
    var tint: Color = ForgeColor.accent
    let action: () -> Void

    /// A prominent chip under a theme with filled buttons (`ThemeButtonFill.filledPill`): the tint fills the capsule.
    private var filled: Bool { prominent && ThemeControls.active.buttons == .filledPill }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.system(.subheadline, weight: .semibold)) }
                Text(title).font(.system(.subheadline, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(filled ? ForgeColor.onAccent : prominent ? tint : ForgeColor.text)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Capsule().fill(filled ? tint : ForgeColor.fill))
        }
        .buttonStyle(.plain)
    }
}
#endif

#if os(iOS)
extension ForgeDesignPrefs {
    /// System lists (`List`, `Form`) paint their own grouped grey, which reads cool against the redesign's
    /// warm canvas. Under the redesign they draw clear, so the canvas behind every pushed screen shows
    /// through and their rows keep the system card fill. The standard design never sets the proxy, so its
    /// lists are untouched; turning the redesign off takes full effect at the next launch.
    static func applyListChrome() {
        guard NoopVisualStyle.skin == .forge else { return }
        UICollectionView.appearance().backgroundColor = .clear
    }
}
#endif

extension View {
    /// `--demo-anchor <0…1>` in a DEBUG build opens a Forge tab scrolled to that height of its page, for screenshots of
    /// the lower page without driving the simulator. Analysis migration required: no; nothing outside DEBUG changes.
    func forgeDemoScrollAnchor() -> some View {
        #if DEBUG
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--demo-anchor"), i + 1 < args.count, let y = Double(args[i + 1]) {
            return AnyView(self.defaultScrollAnchor(UnitPoint(x: 0.5, y: min(max(y, 0), 1))))
        }
        #endif
        return AnyView(self)
    }
}
