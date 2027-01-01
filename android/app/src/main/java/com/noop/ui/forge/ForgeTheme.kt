package com.noop.ui.forge

import com.noop.ui.AppearancePrefs
import com.noop.ui.AppearanceMode
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import com.noop.ui.forge.ForgeTokens.NoopVisualStyle as Chrome
import com.noop.ui.forge.ForgeTokens.StrandPalette as P

/**
 * Fork (DX23876), Android plan E-3: the colours and type of the Forge screens, resolved from [ForgeTokens] (the
 * Apple design system) for the light or the dark appearance. Screens read [Forge.colors] and [Forge.type]; no
 * colour or size is written in a screen.
 */
@Immutable
data class ForgeColors(
    val dark: Boolean,
    val canvas: Color, val surface: Color, val surfaceTop: Color, val inset: Color,
    val border: Color, val divider: Color,
    val text: Color, val textSecondary: Color, val textTertiary: Color,
    val onDark: Color, val onDarkSecondary: Color, val onDarkTertiary: Color,
    val heroFill: Color, val heroBorder: Color,
    val accent: Color,
    val charge: Color, val effort: Color, val rest: Color, val missing: Color,
    val recoveryStops: List<Pair<Float, Color>>,
    /** One colour per Charge band, low to high (`chargeRing`). */
    val chargeBands: List<Color>,
    val sleepDeep: Color, val sleepLight: Color, val sleepRem: Color, val sleepAwake: Color,
    val heart: Color,
    // The food log's colours, the values of iOS `ForgeColor.food`/`protein`/`carbs`/`fat`.
    val food: Color, val protein: Color, val carbs: Color, val fat: Color,
    // Nutrition's action sand, the values of iOS `ForgeColor.nutritionAccent`/`onNutritionAccent`/`nutritionInk`.
    val nutritionAccent: Color, val onNutritionAccent: Color, val nutritionInk: Color,
    // The cycle page's phase colours, the values of iOS `ForgeColor.cyclePeriod`/`cycleFollicular`/`cycleShift`/`cycleFertile`.
    val cyclePeriod: Color, val cycleFollicular: Color, val cycleShift: Color, val cycleFertile: Color,
    // The Sleep history's measure colours, the values of iOS `ForgeColor.nutrientIndigo`/`nutrientRose`/`nutrientSea`/`nutrientSky`.
    val trendIndigo: Color, val trendRose: Color, val trendSea: Color, val trendSky: Color,
    /** Text and icons on an accent fill (iOS `forgeOnAccent`): white, or the calm profile's own dark ink. */
    val onAccent: Color = Color.White,
    /** Charge's ink for words and small marks on a pale charge wash (iOS `ForgeColor.chargeInk`). */
    val chargeInk: Color = Color(0xFF0E5C4A),
    /** Effort's ink for words on a card (iOS `ForgeColor.effortInk`). */
    val effortInk: Color = Color(0xFF8C3911),
    /** A good verdict (in range, "helps", on goal, younger than the calendar), as a fill or mark and as words (iOS
     *  `ForgeColor.good`, `goodInk`): the theme's `palette.status.good`, else Charge's colour and its ink. */
    val good: Color = charge, val goodInk: Color = chargeInk,
    /** Text on a period-red fill, the cycle page's primary button (iOS `ForgeColor.onCyclePeriod`). */
    val onCyclePeriod: Color = Color.White,
    /**
     * Training's one accent and the text on it (iOS `ForgeColor.trainingAccent`, `onTrainingAccent`): the orange, or
     * the theme's `palette.areas.training` in the new design.
     */
    val trainingAccent: Color = Color(0xFFF05A00), val onTrainingAccent: Color = Color.White,
    // The scene and chrome tokens (iOS `Theme.resolvedScene` and `resolvedChrome`): the active theme's in the new
    // design, the defaults in the shipped design, each default the colour the screens drew before themes. A call site
    // multiplies its own opacity by the token's alpha (`it.copy(alpha = it.alpha * 0.24f)`).
    /** The warm card shadow (iOS `NoopVisualStyle.shadowTint`). */
    val shadowTint: Color,
    /** A card's glass gradient, flat rim and top-lit rim. */
    val cardHighlight: Color,
    val switchThumb: Color,
    /** A hand-drawn segmented control's chosen thumb: white in light, the raised surface in dark by default. */
    val segmentThumb: Color,
    /** The floating tab bar's hairline. */
    val tabBarBorder: Color,
    /** A menu tile's light from above and its hairline edge. */
    val tileGloss: Color, val tileEdge: Color,
    /** The organic ring's lit edge in the dark appearance. */
    val ringHighlight: Color,
    /** Text and symbols on an accent fill that stayed white in the older themes (Lumen: its own dark ink). */
    val onAccentFixed: Color,
    /** The tab tints of a theme whose tabs carry their area's colour (iOS `ForgeColor.tabTint`). */
    val tabToday: Color, val tabSleep: Color, val tabHealth: Color, val tabOther: Color,
    /** The time-of-day sky's keyframes (both appearances), the colour it settles into, Ember's glow and foot. */
    val sceneSky: List<ThemeSkyKeyframe>, val sceneSettle: Color, val atmosphereGlow: Color, val atmosphereFoot: Color,
    /** The app's own accent, kept inside an area whose [accent] is its own ([forTraining]): the shared header's plus. */
    val appAccent: Color = accent,
) {
    /** These colours with Training's orange as the accent, as iOS tints every control of the tab. */
    fun forTraining(): ForgeColors = copy(accent = trainingAccent, onAccent = onTrainingAccent)


    /** The accent and Training's orange as a solid button's fill, deep enough for [onAccent] and [onTrainingAccent]
     *  (iOS `accentFill`, `trainingFill`). Symbols, lines and rings keep the colour itself. */
    val accentFill: Color = com.noop.ui.LegibleText.fill(accent, onAccent)
    val trainingFill: Color = com.noop.ui.LegibleText.fill(trainingAccent, onTrainingAccent)
}

@Immutable
data class ForgeType(
    val title1: TextStyle, val title2: TextStyle, val headline: TextStyle, val body: TextStyle,
    val bodyNumber: TextStyle, val subhead: TextStyle, val caption: TextStyle, val captionNumber: TextStyle,
    val footnote: TextStyle, val overline: TextStyle, val heroNumber: TextStyle,
)

private fun ForgeColor.pick(dark: Boolean) = Color(if (dark) this.dark else this.light)

/**
 * A theme, iOS's `Theme` (StrandDesign): colours, fonts, radii, spacing, card and ring style, nothing about layout.
 * The bundled themes are JSON in `Packages/StrandDesign/Themes/` and reach Android through the generated
 * [ThemeCatalog] (`Tools/gen_themes.py`), so both apps read the same values.
 */
enum class ThemeScheme { LIGHT, DARK, SYSTEM }

enum class ThemeFontWeight(val value: Int) {
    ULTRA_LIGHT(100), THIN(200), LIGHT(300), REGULAR(400), MEDIUM(500), SEMIBOLD(600), BOLD(700), HEAVY(800), BLACK(900);

    /** This weight [steps] names heavier (negative: lighter), held inside the scale. */
    fun stepped(steps: Int): ThemeFontWeight =
        ThemeFontWeight.entries[(ordinal + steps).coerceIn(0, ThemeFontWeight.entries.size - 1)]
}

@Immutable
data class ThemeFontRole(val family: String, val weight: ThemeFontWeight)

@Immutable
data class ThemeFontSet(
    val figure: ThemeFontRole, val title: ThemeFontRole, val section: ThemeFontRole, val headline: ThemeFontRole,
    val body: ThemeFontRole, val label: ThemeFontRole, val caption: ThemeFontRole, val editorial: ThemeFontRole,
)

@Immutable
data class ThemeColors(
    val canvas: ForgeColor, val surface: ForgeColor, val surfaceTop: ForgeColor, val surfaceBottom: ForgeColor,
    val inset: ForgeColor, val border: ForgeColor, val borderHighlight: ForgeColor, val divider: ForgeColor,
    /** Null follows the wearer's accent choice, as the colourful profile always has. */
    val accent: ForgeColor?, val onAccent: ForgeColor?,
    val primaryText: ForgeColor, val secondaryText: ForgeColor, val tertiaryText: ForgeColor,
    val charge: ForgeColor, val effort: ForgeColor, val rest: ForgeColor,
    val chargeInk: ForgeColor, val effortInk: ForgeColor, val restInk: ForgeColor,
)

/**
 * Corner radii in dp (iOS `ThemeRadii`): five roles and the ladder of steps for every other corner a screen draws
 * (`docs/fork/design/THEME_TOKEN_MAP.md`). Each step defaults to the number the screens drew before themes.
 */
@Immutable
data class ThemeRadii(
    val card: Float, val inner: Float, val control: Float, val button: Float, val panel: Float,
    val xs: Float = ThemeDefaults.RADIUS_XS, val s: Float = ThemeDefaults.RADIUS_S, val m: Float = ThemeDefaults.RADIUS_M,
    val l: Float = ThemeDefaults.RADIUS_L, val tile: Float = ThemeDefaults.RADIUS_TILE,
    val sheet: Float = ThemeDefaults.RADIUS_SHEET, val xl: Float = ThemeDefaults.RADIUS_XL,
    val feature: Float = ThemeDefaults.RADIUS_FEATURE, val xxl: Float = ThemeDefaults.RADIUS_XXL,
)

/**
 * The spacing tokens (iOS `ThemeSpacing`). The per-page steps default to the numbers the pages drew before themes:
 * Today's margin 22, a pushed page's 16, the stack of cards 14 on a tab and 16 on a pushed page.
 */
@Immutable
data class ThemeSpacing(
    val gutter: Float, val cardPadding: Float, val cardGap: Float,
    val gutterToday: Float = ThemeDefaults.SPACING_GUTTER_TODAY, val gutterDetail: Float = ThemeDefaults.SPACING_GUTTER_DETAIL,
    val cardGapTab: Float = ThemeDefaults.SPACING_CARD_GAP_TAB, val cardGapDetail: Float = ThemeDefaults.SPACING_CARD_GAP_DETAIL,
)

@Immutable
data class ThemeGlass(val top: Float, val bottom: Float)

@Immutable
data class ThemeCardStyle(val borderWidth: Float, val borderOpacity: Float, val shadow: Boolean, val topHighlight: Boolean,
                          val glass: ThemeGlass?)

enum class ThemeRingCap { ROUND, BUTT }

/** The three rings' own colours, kept while a theme's rings take their scores' (iOS `ThemeKeptRings`). */
@Immutable
data class ThemeKeptRings(val charge: ForgeColor, val effort: ForgeColor, val rest: ForgeColor)

@Immutable
data class ThemeRingStyle(
    val trackOpacity: Float?, val cap: ThemeRingCap, val thickness: Float,
    /** The kind of score ring the theme brings; null leaves it to the wearer's setting ([ScoreRingStyle.resolve]). */
    val style: ScoreRingStyle? = null,
    /** Whether the wearer gave the rings colours of their own; only the editor reads it. Null from before the key. */
    val own: Boolean? = null,
    /** The rings' own colours while they are switched off, so the editor brings them back. */
    val kept: ThemeKeptRings? = null,
) {
    /**
     * True for the rings as each call site drew them before themes (iOS `ThemeRingStyle.isStandard`). The kind of ring
     * says nothing about a line's track, ends or width, so [style] does not count.
     */
    val isStandard: Boolean
        get() = trackOpacity == STANDARD.trackOpacity && cap == STANDARD.cap && thickness == STANDARD.thickness

    /** The stroke for a ring whose call site asks for [base]. */
    fun lineWidth(base: Float): Float = base * thickness
    fun lineWidth(base: Dp): Dp = base * thickness

    /** The ends of a ring whose call site draws [own]: kept under the standard style, the theme's otherwise. */
    fun cap(own: androidx.compose.ui.graphics.StrokeCap = androidx.compose.ui.graphics.StrokeCap.Round): androidx.compose.ui.graphics.StrokeCap =
        if (isStandard) own else if (cap == ThemeRingCap.ROUND) androidx.compose.ui.graphics.StrokeCap.Round
        else androidx.compose.ui.graphics.StrokeCap.Butt

    /** The track behind a ring whose call site draws [own]: kept unless the theme sets a white track. */
    fun track(own: Color): Color = trackOpacity?.let { Color.White.copy(alpha = it) } ?: own

    companion object {
        /** The standard rings (Colorful): the call site's own track, ends and stroke. */
        val STANDARD = ThemeRingStyle(null, ThemeRingCap.ROUND, 1f)

        /** The rings' style now: the active theme's in the new design, the standard one otherwise (iOS `.active`). */
        val active: ThemeRingStyle get() = if (ForgeDesign.preview) ForgeColorProfile.current.theme.ring else STANDARD
    }
}

/** The faint colour at the top of a plain page per area, and the Energy page's own (iOS `ThemeWashes`). */
@Immutable
data class ThemeWashes(
    val today: ForgeColor, val training: ForgeColor, val sleep: ForgeColor, val health: ForgeColor,
    val nutrition: ForgeColor, val energy: ForgeColor,
)

/** One keyframe of the time-of-day sky (iOS `ThemeSkyKeyframe`): its top, middle and horizon at [hour] (0 to 24). */
@Immutable
data class ThemeSkyKeyframe(val hour: Double, val top: ForgeColor, val middle: ForgeColor, val horizon: ForgeColor)

/**
 * The scene behind a page (iOS `ThemeScene`): the time-of-day sky, the colour it settles into at its foot, and Ember's
 * atmosphere. A key left null takes [ThemeCatalog.defaultScene], the colours drawn before themes; a colour's alpha
 * multiplies the opacity its call site draws it at.
 */
@Immutable
data class ThemeScene(
    val sky: List<ThemeSkyKeyframe>? = null, val settle: ForgeColor? = null,
    val atmosphereGlow: ForgeColor? = null, val atmosphereFoot: ForgeColor? = null,
    /** Whether choosing the theme turns the day-cycle sky on (Colorful); null is [ThemeDefaults.SCENE_DAY_SKY]. */
    val daySky: Boolean? = null,
    /** Whether a plain page draws the warm atmosphere (Ember); null is [ThemeDefaults.SCENE_ATMOSPHERE]. */
    val atmosphere: Boolean? = null,
)

/**
 * The chrome's small colours (iOS `ThemeChrome`). A key left null takes [ThemeCatalog.defaultChrome]; a colour's alpha
 * multiplies the opacity its call site draws it at, so `#FFFFFF00` turns a gloss off. [segmentThumb] has no default:
 * white in light, the raised surface in dark.
 */
@Immutable
data class ThemeChrome(
    val shadowTint: ForgeColor? = null, val cardHighlight: ForgeColor? = null, val switchThumb: ForgeColor? = null,
    val segmentThumb: ForgeColor? = null, val tabBarBorder: ForgeColor? = null, val tileGloss: ForgeColor? = null,
    val tileEdge: ForgeColor? = null, val ringHighlight: ForgeColor? = null, val onAccentFixed: ForgeColor? = null,
    val tabToday: ForgeColor? = null, val tabSleep: ForgeColor? = null, val tabHealth: ForgeColor? = null, val tabOther: ForgeColor? = null,
)

/** Per-tab colours of the page glow (iOS `ThemePageGlowTabs`); a tab left null takes the glow's own colour. */
@Immutable
data class ThemePageGlowTabs(
    val today: ForgeColor? = null, val training: ForgeColor? = null, val sleep: ForgeColor? = null,
    val health: ForgeColor? = null, val nutrition: ForgeColor? = null,
)

/**
 * A soft tinted wash from the top edge of a page (iOS `ThemePageGlow`): [color] at [opacity] there, gone at [height]
 * (a share of the screen's height).
 */
@Immutable
data class ThemePageGlow(
    val color: ForgeColor, val height: Float, val opacity: Float, val tabs: ThemePageGlowTabs = ThemePageGlowTabs(),
)

/** How the chosen tab is marked: the platform's own way, or a filled accent pill with onAccent ink. */

/** The open tab's colour (iOS `ThemeTabTint`): the accent on every tab, or each area its own (Colorful). */
enum class ThemeTabTint { ACCENT, AREAS }

/**
 * The tab bar's look (iOS `ThemeTabBar`). A null opacity keeps the bar's own fill or hairline; [contentFade] is how far
 * above the bar a page fades into its canvas, in dp, 0 for none; [tint] colours the open tab.
 */
@Immutable
data class ThemeTabBar(
    val fillOpacity: Float? = ThemeDefaults.TAB_BAR_FILL_OPACITY, val strokeOpacity: Float? = ThemeDefaults.TAB_BAR_STROKE_OPACITY,
    val contentFade: Float = ThemeDefaults.TAB_BAR_CONTENT_FADE, val tint: ThemeTabTint = ThemeDefaults.TAB_BAR_TINT,
) {
    companion object {
        /** The bar as it was drawn before themes. */
        val STANDARD = ThemeTabBar()
    }
}

/**
 * The data palette beside Charge, Effort and Rest (iOS `ThemePalette`): the scores' chart and tile colours, the living
 * rings, Charge's ring per band and the per-measure accents. A key left null keeps the chart style's own colour, so a
 * theme without a palette draws as before. Colours with a fixed meaning (food macronutrients, heart-rate zones, the
 * coloured ring style, cycle phases) are not themed; sleep stages have a group of their own ([ThemeSleepStages]).
 */
@Immutable
data class ThemePalette(
    val chargeLine: ForgeColor? = null, val effortLine: ForgeColor? = null, val restLine: ForgeColor? = null,
    val ringEffort: ForgeColor? = null, val ringRest: ForgeColor? = null,
    val chargeDepleted: ForgeColor? = null, val chargeLow: ForgeColor? = null, val chargeModerate: ForgeColor? = null,
    val chargePrimed: ForgeColor? = null, val chargePeak: ForgeColor? = null,
    val metricCyan: ForgeColor? = null, val metricPurple: ForgeColor? = null, val metricAmber: ForgeColor? = null,
    val metricRose: ForgeColor? = null,
    /** A screen area's chrome colour per area (iOS `ThemeAreas`); null keeps each call site's colour. */
    val areas: ThemeAreas? = null,
    /** A warning's, an alert's and a good verdict's colour (iOS `ThemeStatusColors`). */
    val status: ThemeStatusColors? = null,
    /** The normal-range band behind a chart line. */
    val chartRange: ForgeColor? = null,
    /** The accent and the food colour where they fill a shape and carry no words. */
    val accentFill: ForgeColor? = null,
)

/** One area's chrome colours (iOS `ThemeAreaColor`): `accent` for fills, `ink` for words (else `accent`), `on` on it. */
@Immutable
data class ThemeAreaColor(val accent: ForgeColor? = null, val ink: ForgeColor? = null, val on: ForgeColor? = null)

/** The areas a theme may recolour (iOS `ThemeAreas`); meaning colours (zones, stages, macros, phases) are not here. */
@Immutable
data class ThemeAreas(
    val weight: ThemeAreaColor? = null, val training: ThemeAreaColor? = null, val nutrition: ThemeAreaColor? = null,
    val stress: ThemeAreaColor? = null, val energy: ThemeAreaColor? = null, val insights: ThemeAreaColor? = null,
    val cycle: ThemeAreaColor? = null, val health: ThemeAreaColor? = null,
)

/** A warning's, an alert's and a good verdict's colour (iOS `ThemeStatusColors`). */
@Immutable
data class ThemeStatusColors(val warning: ForgeColor? = null, val alert: ForgeColor? = null, val good: ForgeColor? = null)

/** How a screen's main button is filled (iOS `ThemeButtonFill`): tinted as before themes, or a filled accent capsule. */
enum class ThemeButtonFill { TINTED, FILLED_PILL }

/** How a menu row's symbol is drawn (iOS `ThemeIconStyle`): on its coloured tile, or a plain line symbol in the accent. */
enum class ThemeIconStyle { TILE, PLAIN, COLORED }

/** What colours the trend lines of the metric tiles: the page's one tint or each measure's own (iOS `ThemeLineColor`). */
enum class ThemeLineColor { PAGE, MEASURE }

/**
 * What a card with a colour of its own does with it: nothing, or lays it over its surface and rim (iOS `ThemeCardTint`).
 * OPEN: no card, a group stands on the page itself, for a theme whose page is a place.
 */
enum class ThemeCardTint { SURFACE, TINTED, OPEN }

/** How controls and menu symbols are drawn (iOS `ThemeControls`). */
@Immutable
data class ThemeControls(
    val buttons: ThemeButtonFill = ThemeDefaults.CONTROLS_BUTTONS, val icons: ThemeIconStyle = ThemeDefaults.CONTROLS_ICONS,
    val lines: ThemeLineColor = ThemeDefaults.CONTROLS_LINES, val cards: ThemeCardTint = ThemeDefaults.CONTROLS_CARDS,
) {
    companion object {
        /** The drawing before themes. */
        val STANDARD = ThemeControls()
    }
}

/**
 * A section's title (iOS `ThemeSectionLabel`): case, tracking (sp), text style, font role and tone (`primary`,
 * `secondary`, `tertiary`) by their schema names. The standard label is the bold title3 in primary text.
 */
@Immutable
data class ThemeSectionLabel(
    val uppercase: Boolean = ThemeDefaults.SECTION_UPPERCASE, val tracking: Float = ThemeDefaults.SECTION_TRACKING,
    val style: String = ThemeDefaults.SECTION_STYLE, val role: String = ThemeDefaults.SECTION_ROLE,
    val tone: String = ThemeDefaults.SECTION_TONE,
) {
    companion object {
        val STANDARD = ThemeSectionLabel()
    }
}

/**
 * Figure weights, a figure's unit and the header title's size (iOS `ThemeTypography`): the header title against its
 * own size, the unit as a share of the figure (null keeps the call site's), its weight and tone by schema name, and
 * how many weights heavier a figure draws per size step. The standard values are the drawing before themes. Read by
 * [forgeHeaderTitleStyle], [forgeUnitStyle] and [forgeTypeFor].
 */
@Immutable
data class ThemeTypography(
    val headerTitleScale: Float = ThemeDefaults.TYPOGRAPHY_HEADER_TITLE_SCALE,
    val unitScale: Float? = ThemeDefaults.TYPOGRAPHY_UNIT_SCALE, val unitWeight: String? = ThemeDefaults.TYPOGRAPHY_UNIT_WEIGHT,
    val unitTone: String? = ThemeDefaults.TYPOGRAPHY_UNIT_TONE, val figureWeightStep: Int = ThemeDefaults.TYPOGRAPHY_FIGURE_WEIGHT_STEP,
    /** A themed figure's size against the call site's, over 1 for a condensed face (see [forgeFigureScale]). */
    val figureScale: Float = ThemeDefaults.TYPOGRAPHY_FIGURE_SCALE,
) {
    companion object {
        val STANDARD = ThemeTypography()
    }
}

@Immutable
data class Theme(
    val id: String, val name: String, val scheme: ThemeScheme,
    val colors: ThemeColors, val fonts: ThemeFontSet, val radii: ThemeRadii, val spacing: ThemeSpacing,
    val card: ThemeCardStyle, val ring: ThemeRingStyle,
    /** The page washes; null in a theme file without them. Android draws no page wash yet; the data rides along. */
    val washes: ThemeWashes? = null,
    /** The scene's colours; null, or a key left null, takes [ThemeCatalog.defaultScene]. */
    val scene: ThemeScene? = null,
    /** The chrome's small colours; null, or a key left null, takes [ThemeCatalog.defaultChrome]. */
    val chrome: ThemeChrome? = null,
    /** A tinted wash at the top of a page (iOS `ThemePageGlow`); null draws none. */
    val pageGlow: ThemePageGlow? = null,
    /** The tab bar's look (iOS `ThemeTabBar`); null is [ThemeTabBar.STANDARD]. */
    val tabBar: ThemeTabBar? = null,
    /** The data palette (iOS `ThemePalette`); null, or a key left null, keeps the chart style's colour. */
    val palette: ThemePalette? = null,
    /** How controls and menu symbols are drawn (iOS `ThemeControls`); null is [ThemeControls.STANDARD]. */
    val controls: ThemeControls? = null,
    /** A section's title (iOS `ThemeSectionLabel`); null is [ThemeSectionLabel.STANDARD]. */
    val sectionLabel: ThemeSectionLabel? = null,
    /**
     * A bundled family per script (`cyrillic` to `Onest`), drawn instead of a role's family when the app language
     * needs that script and the role's family lacks it ([themeFontChoice]; iOS `Theme.scriptFallbacks`).
     */
    val scriptFallbacks: Map<String, String> = emptyMap(),
    /** Figure weights, a figure's unit and the header title's size; null is [ThemeTypography.STANDARD]. */
    val typography: ThemeTypography? = null,
    /**
     * The extra set of Today widgets this theme offers while it is chosen (`widgetSet`, "lumen"; iOS
     * `Theme.widgetSet`); null for none. Android reads it once it draws that set.
     */
    val widgetSet: String? = null,
    /**
     * How charts, sleep stages, ratings, the main figure and the top of the Sleep page are drawn (`ThemeRoles.kt`); each
     * null is the drawing before the group.
     */
    val charts: ThemeCharts? = null, val sleepStages: ThemeSleepStages? = null, val rating: ThemeRating? = null,
    val header: ThemeHeader? = null, val night: ThemeNight? = null,
    val pulse: ThemePulse? = null, val burn: ThemeBurn? = null, val age: ThemeAge? = null, val intake: ThemeIntake? = null, val trail: ThemeTrail? = null,
    /** What a page stands on, by name ([ThemeBackdropKind]); null is `none`. */
    val background: String? = null,
    /**
     * True when Charge, Effort and Rest are the iPhone's defaults. Android then keeps its own design-system data
     * colours ([ForgeTokens.StrandPalette]), as before themes; a theme with its own data colours draws them.
     */
    val dataColorsAreDefault: Boolean,
) {
    /** Whether choosing this theme turns the day-cycle sky on (`scene.daySky`, Colorful; iOS `Theme.daySky`). */
    val daySky: Boolean get() = scene?.daySky ?: ThemeDefaults.SCENE_DAY_SKY

    /** Whether a plain page draws the warm atmosphere (`scene.atmosphere`, Ember; iOS `Theme.drawsAtmosphere`). */
    val drawsAtmosphere: Boolean get() = scene?.atmosphere ?: ThemeDefaults.SCENE_ATMOSPHERE

    /** Whether the wearer's accent choice applies: the theme brings no accent of its own (iOS `followsWearerAccent`). */
    val followsWearerAccent: Boolean get() = colors.accent == null

    /** The tab bar this theme draws, the standard one when it has none. */
    val resolvedTabBar: ThemeTabBar get() = tabBar ?: ThemeTabBar.STANDARD

    /** The scene this theme draws, its own keys over the defaults (iOS `Theme.resolvedScene`): no key is null. */
    val resolvedScene: ThemeScene get() {
        val d = ThemeCatalog.defaultScene
        return ThemeScene(sky = scene?.sky ?: d.sky, settle = scene?.settle ?: d.settle,
                          atmosphereGlow = scene?.atmosphereGlow ?: d.atmosphereGlow,
                          atmosphereFoot = scene?.atmosphereFoot ?: d.atmosphereFoot, daySky = daySky, atmosphere = drawsAtmosphere)
    }

    /**
     * The chrome colours this theme draws, its own keys over the defaults (iOS `Theme.resolvedChrome`): no key is null.
     * The segment thumb without one is white in light and this theme's raised surface in dark.
     */
    val resolvedChrome: ThemeChrome get() {
        val d = ThemeCatalog.defaultChrome
        return ThemeChrome(
            shadowTint = chrome?.shadowTint ?: d.shadowTint, cardHighlight = chrome?.cardHighlight ?: d.cardHighlight,
            switchThumb = chrome?.switchThumb ?: d.switchThumb,
            segmentThumb = chrome?.segmentThumb ?: ForgeColor(light = 0xFFFFFFFF, dark = colors.surfaceTop.dark),
            tabBarBorder = chrome?.tabBarBorder ?: d.tabBarBorder, tileGloss = chrome?.tileGloss ?: d.tileGloss,
            tileEdge = chrome?.tileEdge ?: d.tileEdge, ringHighlight = chrome?.ringHighlight ?: d.ringHighlight,
            onAccentFixed = chrome?.onAccentFixed ?: d.onAccentFixed, tabToday = chrome?.tabToday ?: d.tabToday,
            tabSleep = chrome?.tabSleep ?: d.tabSleep, tabHealth = chrome?.tabHealth ?: d.tabHealth,
            tabOther = chrome?.tabOther ?: d.tabOther)
    }
}

/**
 * The themes the app can draw, by id (iOS `ThemeStore`): the bundled ones ([ThemeCatalog.all]) and any registered at
 * runtime (an import, an editor draft). A bundled id cannot be registered, only [adjust]ed: the theme is then drawn as
 * the wearer changed it until [reset]. An unknown id resolves to the fallback.
 * Every change bumps [version], a Compose state, so a screen that read a theme redraws when a registered one changes.
 */
object ThemeRegistry {
    private val bundled: Map<String, Theme> = ThemeCatalog.all.associateBy { it.id }
    private val registered = java.util.concurrent.ConcurrentHashMap<String, Theme>()
    private val adjusted = java.util.concurrent.ConcurrentHashMap<String, Theme>()
    private val order = java.util.concurrent.CopyOnWriteArrayList<String>()
    private val idPattern = Regex("^[a-z][a-z0-9-]{1,31}$")

    /** Bumped on every registration change; read by [ForgeColorProfile.current]. */
    var version by mutableStateOf(0)
        private set

    /** Every theme in picker order: the bundled ones, then the registered ones in the order first registered. */
    val all: List<Theme> get() = ThemeCatalog.all.map { adjusted[it.id] ?: it } + order.mapNotNull { registered[it] }

    fun byId(id: String?): Theme? = id?.let { adjusted[it] ?: bundled[it] ?: registered[it] }

    /** The bundled theme as it ships, whatever the wearer changed on it. */
    fun shipped(id: String): Theme? = bundled[id]

    /** Whether the wearer changed the bundled theme [id] in place. */
    fun isAdjusted(id: String): Boolean {
        version
        return adjusted.containsKey(id)
    }

    /** Draws the bundled theme of this id as the wearer changed it, until [reset]; false for any other id. */
    fun adjust(theme: Theme): Boolean {
        if (!isBundled(theme.id)) return false
        if (adjusted.put(theme.id, theme) != theme) version++
        return true
    }

    /** Puts the bundled theme [id] back to the one that ships; it stays chosen if it was. */
    fun reset(id: String) {
        if (adjusted.remove(id) != null) version++
    }

    fun isBundled(id: String): Boolean = bundled.containsKey(id)

    fun isValidId(id: String): Boolean = idPattern.matches(id)

    /** Adds or replaces a theme that does not ship with the app; false for a bundled or malformed id. */
    fun register(theme: Theme): Boolean {
        if (isBundled(theme.id) || !isValidId(theme.id)) return false
        if (registered.put(theme.id, theme) == null) order.add(theme.id)
        version++
        return true
    }

    /** Removes a registered theme; a bundled one stays. */
    fun unregister(id: String): Boolean {
        if (registered.remove(id) == null) return false
        order.remove(id)
        version++
        return true
    }
}

/**
 * The new design's colour profile, as iOS's `NoopVisualStyle.ForgeColorProfile`: a theme, by its id. Colorful (Apple's
 * neutral greys and white cards) is the default; the bundled ones are named below, and any id registered in
 * [ThemeRegistry] is a profile too. Same key and values as iOS. Two profiles of one id are equal.
 */
class ForgeColorProfile private constructor(val raw: String, private val pinned: Theme? = null) {
    internal class Chrome(val canvas: ForgeColor, val surface: ForgeColor, val surfaceTop: ForgeColor, val inset: ForgeColor,
                          val border: ForgeColor, val divider: ForgeColor, val accent: ForgeColor?,
                          val onAccent: ForgeColor? = null)

    /** The theme behind the profile; the fallback theme while no theme of its id is known. */
    val theme: Theme get() = pinned ?: ThemeRegistry.byId(raw) ?: ThemeCatalog.colorful

    internal val chrome: Chrome get() = theme.colors.let { c ->
        Chrome(c.canvas, c.surface, c.surfaceTop, c.inset, c.border, c.divider, c.accent, c.onAccent)
    }

    override fun equals(other: Any?): Boolean = other is ForgeColorProfile && other.raw == raw
    override fun hashCode(): Int = raw.hashCode()
    override fun toString(): String = raw

    companion object {
        const val KEY = "noop.forgeDesign.colorProfile"

        val Colorful = ForgeColorProfile("colorful")
        val Lumen = ForgeColorProfile("lumen")
        val ForgeHeat = ForgeColorProfile("forge-heat")
        val Anvil = ForgeColorProfile("anvil")
        val Tarn = ForgeColorProfile("tarn")
        val Alpine = ForgeColorProfile("alpine")
        val OldTown = ForgeColorProfile("oldtown")

        /** Every theme the picker offers, in its order ([ThemeRegistry.all]). */
        val entries: List<ForgeColorProfile> get() = ThemeRegistry.all.map { ForgeColorProfile(it.id) }

        /** The stored id's profile; a missing or unknown id is Colorful. */
        fun resolve(raw: String?): ForgeColorProfile =
            raw?.takeIf { ThemeRegistry.byId(it) != null }?.let { ForgeColorProfile(it) } ?: Colorful

        /** The chosen id as it was stored, kept while no theme of it is known (it draws the fallback until then). */
        var selectedId by mutableStateOf(Colorful.raw)
            private set

        /**
         * The profile drawn now, observed by [ForgeTheme], so a new profile, or a registered theme replaced, redraws
         * every screen at once.
         */
        val current: ForgeColorProfile get() {
            previewTheme?.let { return ForgeColorProfile(it.id, it) }
            ThemeRegistry.version
            return resolve(selectedId)
        }

        /** The draft the theme editor's preview draws while it composes, measures and draws its page (main thread). */
        private var previewTheme: Theme? = null

        /** Whether [current] is the editor's draft now ([drawingPreview]). */
        internal val drawsPreview: Boolean get() = previewTheme != null

        /**
         * Runs [block] with [theme] as [current], then puts back what was there (iOS `ThemeStore.drawingPreview`): the
         * theme editor's preview composes, measures and draws the app's own components of a draft inside it, so every
         * token they read is the draft's. The selection is left alone and nothing outside the preview redraws. Main
         * thread only, and only around work done inside [block].
         */
        internal fun <T> drawingPreview(theme: Theme, block: () -> T): T {
            val saved = beginPreview(theme)
            try {
                return block()
            } finally {
                endPreview(saved)
            }
        }

        /** [drawingPreview] in two halves, for a composition, which cannot run inside a try: returns what to put back. */
        internal fun beginPreview(theme: Theme): Theme? = previewTheme.also { previewTheme = theme }

        /** Puts back what [beginPreview] returned. */
        internal fun endPreview(saved: Theme?) {
            previewTheme = saved
        }

        fun load(context: android.content.Context) {
            ThemeFontFiles.init(context)
            val stored = context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE)
                .getString(KEY, null)
            selectedId = stored ?: Colorful.raw
            // A theme this build no longer has: the fallback is chosen as the wearer would, with the day sky it brings
            // (iOS `ForgeDesignPrefs.applyStoredProfile`).
            if (stored != null && ThemeRegistry.byId(stored) == null) {
                set(context, Colorful)
                ForgeBackground.setDayCycle(context, Colorful.theme.daySky)
            }
        }

        fun set(context: android.content.Context, profile: ForgeColorProfile) {
            context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE).edit()
                .putString(KEY, profile.raw).apply()
            selectedId = profile.raw
        }
    }
}

/**
 * The accent the colourful profile wears, as iOS's `StrandPalette.accentChoice` under the forge skin: System Blue
 * by default, or Mint, WHOOP Blue or the custom colour, under the same key as iOS (`accent.color`). The calm
 * profiles keep their own accent.
 */
object ForgeAccent {
    var raw by mutableStateOf("systemBlue")
        private set

    fun load(context: android.content.Context) {
        raw = context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE)
            .getString("accent.color", null) ?: "systemBlue"
    }

    fun set(context: android.content.Context, value: String) {
        context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE).edit()
            .putString("accent.color", value).apply()
        raw = value
        com.noop.ui.AccentPrefs.load(context)
    }

    internal fun pair(): ForgeColor = when (raw) {
        "mint" -> ForgeColor(light = 0xFF149A78, dark = 0xFF69DDB8)
        "whoopBlue" -> ForgeColor(light = 0xFF234F9E, dark = 0xFF60A0E0)
        "custom" -> com.noop.ui.AccentPrefs.customHex.let { hex ->
            val c = com.noop.ui.AccentColor.parseHex(hex, androidx.compose.ui.graphics.Color(0xFF149A78))
            val argb = c.toArgb().toLong() and 0xFFFFFFFFL
            ForgeColor(light = argb, dark = argb)
        }
        else -> ForgeTokens.Color.systemBlue
    }
}

/** Light sleep: blue instead of teal in the new design's standard ramp, so a night is blues and violets (iOS `StrandPalette.sleepLight`). */
private fun forgeSleepLight(dark: Boolean, newDesign: Boolean): Color =
    if (newDesign && com.noop.ui.ChartStylePrefs.style == com.noop.ui.ChartStyle.HEALTH)
        ForgeTokens.StrandPalette.cSleepLight.pick(dark)
    else styleRamp(dark).sleepLight

/** One appearance's data colours under the chosen chart style: the sleep stages and the Charge bands. */
private fun styleRamp(dark: Boolean) = com.noop.ui.ChartStyleTable.of(com.noop.ui.ChartStylePrefs.style, light = !dark)

/**
 * The palette for one appearance. The new design ([newDesign]) wears the chosen colour profile and iOS's forge text,
 * as iOS's tokens resolve under the forge skin; the shipped design keeps the standard chrome.
 */
fun forgeColors(dark: Boolean, newDesign: Boolean = ForgeDesign.preview,
                profile: ForgeColorProfile = ForgeColorProfile.current): ForgeColors {
    val c = profile.chrome
    val theme = profile.theme
    fun chrome(standard: ForgeColor, forge: ForgeColor) = (if (newDesign) forge else standard).pick(dark)
    // Data colours: Android's own tokens unless the theme brings its own (`Theme.dataColorsAreDefault`).
    val ownData = newDesign && !theme.dataColorsAreDefault
    val ownStages = theme.sleepStages?.colors.takeIf { newDesign }
    // Scene and chrome tokens: the theme's keys over the defaults in the new design, the defaults alone otherwise.
    val small = if (newDesign) theme.resolvedChrome else ThemeCatalog.defaultChrome
    val scene = if (newDesign) theme.resolvedScene else ThemeCatalog.defaultScene
    fun token(own: ForgeColor?): Color = requireNotNull(own) { "ThemeCatalog lost a default scene or chrome colour" }.pick(dark)
    val raised = chrome(Chrome.surfaceTop, c.surfaceTop)
    // Area chrome (iOS `ThemeArea`): the theme's `palette.areas` in the new design, each area's own colour otherwise.
    val areas = theme.palette?.areas.takeIf { newDesign }
    fun area(own: ForgeColor?, fallback: ForgeColor): Color = (own ?: fallback).pick(dark)
    val charge = (if (ownData) theme.colors.charge else P.chargeColor).pick(dark)
    val chargeInk = if (ownData) theme.colors.chargeInk.pick(dark) else if (dark) Color(0xFF7FE3B4) else Color(0xFF0E5C4A)
    val ownGood = theme.palette?.status?.good.takeIf { newDesign }?.pick(dark)
    return ForgeColors(
    dark = dark,
    canvas = chrome(Chrome.canvas, c.canvas), surface = chrome(Chrome.surface, c.surface), surfaceTop = chrome(Chrome.surfaceTop, c.surfaceTop),
    inset = chrome(Chrome.inset, c.inset), border = chrome(Chrome.border, c.border), divider = chrome(Chrome.divider, c.divider),
    text = chrome(Chrome.primaryText, theme.colors.primaryText), textSecondary = chrome(Chrome.secondaryText, theme.colors.secondaryText),
    textTertiary = chrome(Chrome.tertiaryText, theme.colors.tertiaryText),
    onDark = P.onDarkPrimary.pick(dark), onDarkSecondary = P.onDarkSecondary.pick(dark),
    onDarkTertiary = P.onDarkTertiary.pick(dark),
    heroFill = P.heroFill.pick(dark), heroBorder = P.heroBorder.pick(dark),
    accent = (c.accent?.takeIf { newDesign } ?: (if (newDesign) ForgeAccent.pair() else ForgeTokens.Color.systemBlue)).pick(dark),
    charge = charge,
    effort = (if (ownData) theme.colors.effort else P.organicEffort).pick(dark),
    rest = (if (ownData) theme.colors.rest else P.organicRest).pick(dark),
    missing = P.organicMissing.pick(dark),
    // Follows the chart style, as iOS's `StrandPalette.recoveryStops` and `chargeBandColor` do. Fixed to Signature
    // before, so a Charge of 27 was red-orange here and the default style's orange on the iPhone.
    // A theme's own band colours win in the new design (iOS `ThemePalette.activeCharge` in `chargeBandColor`), band by band.
    recoveryStops = styleRamp(dark).recoveryStops,
    chargeBands = styleRamp(dark).chargeBands.let { ramp ->
        val p = theme.palette.takeIf { newDesign }
        listOf(p?.chargeDepleted, p?.chargeLow, p?.chargeModerate, p?.chargePrimed, p?.chargePeak)
            .mapIndexed { i, own -> own?.pick(dark) ?: ramp[i] }
    },
    // The theme's own set of sleep stages in the new design, else the chart style's, as iOS's Forge pages read
    // `StrandPalette.sleepStageColor`.
    sleepDeep = ownStages?.deep?.pick(dark) ?: styleRamp(dark).sleepDeep,
    sleepLight = ownStages?.light?.pick(dark) ?: forgeSleepLight(dark, newDesign),
    sleepRem = ownStages?.rem?.pick(dark) ?: styleRamp(dark).sleepREM,
    sleepAwake = ownStages?.awake?.pick(dark) ?: styleRamp(dark).sleepAwake,
    heart = P.liquidHeart.pick(dark),
    food = ThemeIntake.food.pick(dark), protein = ThemeIntake.protein.pick(dark), carbs = ThemeIntake.carbs.pick(dark),
    fat = ThemeIntake.fat.pick(dark),
    nutritionAccent = area(areas?.nutrition?.accent, FoodInk.actionSand),
    onNutritionAccent = area(areas?.nutrition?.on, FoodInk.onActionSand),
    nutritionInk = area(areas?.nutrition?.ink ?: areas?.nutrition?.accent, FoodInk.sandInk),
    trainingAccent = area(areas?.training?.accent, P.forgeTrainingAccent),
    onTrainingAccent = area(areas?.training?.on, P.forgeOnTrainingAccent),
    cyclePeriod = CycleInk.period.pick(dark), cycleFollicular = CycleInk.follicular.pick(dark),
    cycleShift = CycleInk.shift.pick(dark), cycleFertile = CycleInk.fertile.pick(dark),
    trendIndigo = TrendInk.indigo.pick(dark), trendRose = TrendInk.rose.pick(dark), trendSea = TrendInk.sea.pick(dark),
    trendSky = TrendInk.sky.pick(dark),
    onAccent = c.onAccent?.takeIf { newDesign }?.pick(dark) ?: Color.White,
    chargeInk = chargeInk,
    effortInk = if (ownData) theme.colors.effortInk.pick(dark) else if (dark) Color(0xFFFFB07A) else Color(0xFF8C3911),
    good = ownGood ?: charge, goodInk = ownGood ?: chargeInk,
    onCyclePeriod = CycleInk.onPeriod.pick(dark),
    shadowTint = token(small.shadowTint), cardHighlight = token(small.cardHighlight),
    switchThumb = token(small.switchThumb),
    segmentThumb = small.segmentThumb?.pick(dark) ?: if (dark) raised else Color.White,
    tabBarBorder = token(small.tabBarBorder),
    tileGloss = token(small.tileGloss), tileEdge = token(small.tileEdge),
    ringHighlight = token(small.ringHighlight),
    onAccentFixed = token(small.onAccentFixed),
    tabToday = token(small.tabToday), tabSleep = token(small.tabSleep), tabHealth = token(small.tabHealth),
    tabOther = token(small.tabOther),
    sceneSky = scene.sky.orEmpty(), sceneSettle = token(scene.settle),
    atmosphereGlow = token(scene.atmosphereGlow),
    atmosphereFoot = token(scene.atmosphereFoot),
    )
}

/** The Sleep history's measure hues (iOS `ForgeTheme.swift` nutrient tones); hand-set there too, not design-system tokens. */
private object TrendInk {
    val indigo = ForgeColor(light = 0xFF4338CA, dark = 0xFFA5B4FC)
    val rose = ForgeColor(light = 0xFFBE185D, dark = 0xFFFB7185)
    val sea = ForgeColor(light = 0xFF0E7490, dark = 0xFF22D3EE)
    val sky = ForgeColor(light = 0xFF0369A1, dark = 0xFF7DD3FC)
}

/** The cycle phases' hues (iOS `ForgeTheme.swift`); hand-set there too, not design-system tokens. */
private object CycleInk {
    val period = ForgeColor(light = 0xFFC94A63, dark = 0xFFFF7A93)
    val follicular = ForgeColor(light = 0xFF21877B, dark = 0xFF5FD3C4)
    val shift = ForgeColor(light = 0xFFB07A0C, dark = 0xFFE8B64A)
    val fertile = ForgeColor(light = 0xFF4E9F2E, dark = 0xFF9BDB6B)
    /** Text on the period red: white on the light red, black on the bright dark-mode pink (iOS `onCyclePeriod`). */
    val onPeriod = ForgeColor(light = 0xFFFFFFFF, dark = 0xFF000000)
}

/** The food log's hues (iOS `ForgeTheme.swift`, decision 2026-11-08); hand-set there too, not design-system tokens. */
internal object FoodInk {
    val food = ForgeColor(light = 0xFFD42A1C, dark = 0xFFFF4B33)
    val protein = ForgeColor(light = 0xFF7C3AED, dark = 0xFFB173FF)
    val carbs = ForgeColor(light = 0xFF0A6FD1, dark = 0xFF3DB8FF)
    val fat = ForgeColor(light = 0xFFB58900, dark = 0xFFFFD60A)
    // Nutrition's action colour (iOS `ForgeColor.nutritionAccent`, owner 2026-11-28): a warm sand like the oats and
    // almonds of its picture, dark text on it; the ink is the same sand dark enough to read on a light card.
    val actionSand = ForgeColor(light = 0xFFE6D5B8, dark = 0xFFE3CFA8)
    val onActionSand = ForgeColor(light = 0xFF3A2A14, dark = 0xFF2A1E0C)
    val sandInk = ForgeColor(light = 0xFF7A5A2A, dark = 0xFFE3CFA8)
    // Nutrient marks (iOS `ForgeColor.nutrient…`): each nutrient its own hue by what it is found in or known for.
    val sea = ForgeColor(light = 0xFF0E7490, dark = 0xFF22D3EE)
    val olive = ForgeColor(light = 0xFF4D7C0F, dark = 0xFFA3E635)
    val leaf = ForgeColor(light = 0xFF15803D, dark = 0xFF4ADE80)
    val red = ForgeColor(light = 0xFFB91C1C, dark = 0xFFF87171)
    val sun = ForgeColor(light = 0xFFA16207, dark = 0xFFFDE047)
    val citrus = ForgeColor(light = 0xFFC2410C, dark = 0xFFFB923C)
    val slate = ForgeColor(light = 0xFF475569, dark = 0xFFA5B4C8)
    val sky = ForgeColor(light = 0xFF0369A1, dark = 0xFF7DD3FC)
    val indigo = ForgeColor(light = 0xFF4338CA, dark = 0xFFA5B4FC)
    val rose = ForgeColor(light = 0xFFBE185D, dark = 0xFFFB7185)
    val copper = ForgeColor(light = 0xFF9A3412, dark = 0xFFF0A07A)
    val teal = ForgeColor(light = 0xFF21877B, dark = 0xFF5FD3C4)
    val violet = ForgeColor(light = 0xFF5B4DBF, dark = 0xFFA996FF)
}

/**
 * A nutrient's colour, as iOS `FoodNutrientBadge.tint`. Only related nutrients share one (salt and sodium, the B
 * vitamins).
 */
internal fun nutrientTint(key: String, dark: Boolean): Color = when (key) {
    "energy_kcal" -> ThemeIntake.food
    "protein_g" -> ThemeIntake.protein
    "carbs_g" -> ThemeIntake.carbs
    "fat_g", "sat_fat_g" -> ThemeIntake.fat
    "fiber_g", "magnesium_mg", "vitamin_k_ug" -> FoodInk.leaf
    "sugar_g" -> FoodInk.rose
    "mono_fat_g", "vitamin_e_mg" -> FoodInk.olive
    "poly_fat_g", "calcium_mg" -> FoodInk.sky
    "omega3_g" -> FoodInk.teal
    "epa_g", "dha_g", "iodine_ug" -> FoodInk.sea
    "cholesterol_mg", "iron_mg" -> FoodInk.red
    "salt_g", "sodium_mg", "zinc_mg" -> FoodInk.slate
    "potassium_mg", "vitamin_d_ug" -> FoodInk.sun
    "phosphorus_mg", "thiamin_mg", "riboflavin_mg", "niacin_mg", "pantothenic_mg", "vitamin_b6_mg", "biotin_ug",
    "folate_ug", "vitamin_b12_ug" -> FoodInk.indigo
    "copper_mg" -> FoodInk.copper
    "manganese_mg" -> FoodInk.violet
    "vitamin_a_ug", "vitamin_c_mg" -> FoodInk.citrus
    else -> FoodInk.slate
}.pick(dark)

/**
 * The faces standing in for Apple's, which may not ship outside Apple's platforms: Nunito where iOS uses SF Pro
 * Rounded (titles, the hero numbers, tile values) and Inter where it uses SF Pro (everything else). Both are under
 * the SIL Open Font License (`assets/licenses/`), each one variable file set to every weight.
 */
@OptIn(ExperimentalTextApi::class)
private fun variable(res: Int) = FontFamily((100..900 step 100).map { w ->
    Font(res, FontWeight(w), variationSettings = FontVariation.Settings(FontVariation.weight(w)))
})

internal val roundedFamily = variable(R.font.nunito)
private val textFamily = variable(R.font.inter)

private fun ForgeFont.style(color: Color = Color.Unspecified) = TextStyle(
    fontSize = size.sp, fontWeight = FontWeight(weight), color = color,
    fontFamily = if (rounded) roundedFamily else textFamily,
)

/** The type before themes, and of every theme that leaves its roles at [ThemeCatalog.defaultFonts]. */
val forgeType = ForgeType(
    title1 = ForgeTokens.StrandFont.title1.style(), title2 = ForgeTokens.StrandFont.title2.style(),
    headline = ForgeTokens.StrandFont.headline.style(), body = ForgeTokens.StrandFont.body.style(),
    bodyNumber = ForgeTokens.StrandFont.bodyNumber.style(), subhead = ForgeTokens.StrandFont.subhead.style(),
    caption = ForgeTokens.StrandFont.caption.style(), captionNumber = ForgeTokens.StrandFont.captionNumber.style(),
    footnote = ForgeTokens.StrandFont.footnote.style(),
    // A section label in sentence case, 13 sp semibold with no tracking (calm-chrome round, owner 2026-12-14): the Forge
    // pages on iOS name sections this way; the small tracked capitals read as dated.
    overline = ForgeTokens.StrandFont.footnote.style().copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold),
    heroNumber = ForgeTokens.StrandFont.heroNumber.style(),
)

/** One font file of a bundled family; [weight] is null for a variable file (iOS `ThemeFontFile`). */
@Immutable
data class ThemeFontFile(val name: String, val weight: Int?)

/**
 * A family bundled in `assets/fonts/<directory>/` with its `OFL.txt`, as the manifest lists it (iOS
 * `ThemeFontFamily`): the scripts it covers (`latin`, `latin-ext`, `cyrillic`, `greek`, `vietnamese`), whether it
 * has tabular figures, whether it is one variable file, and its weight range.
 */
@Immutable
data class ThemeFontFamily(
    val family: String, val directory: String, val files: List<ThemeFontFile>, val scripts: List<String>,
    val tabularFigures: Boolean, val variable: Boolean, val weightMin: Int, val weightMax: Int,
) {
    /** The weights it draws, 100 to 900: every step of a variable range, a static family's files. */
    val weights: List<Int> get() =
        if (variable) (100..900 step 100).filter { it in weightMin..weightMax } else files.mapNotNull { it.weight }.sorted()

    /** The weight of [weights] nearest to [weight] (the lighter one on a tie); [weight] itself when it draws it. */
    fun nearestWeight(weight: ThemeFontWeight): ThemeFontWeight {
        val available = weights
        if (available.isEmpty() || weight.value in available) return weight
        val nearest = available.minByOrNull { kotlin.math.abs(it - weight.value) } ?: return weight
        return ThemeFontWeight.entries.firstOrNull { it.value == nearest } ?: weight
    }
}

/** The scripts a bundled font covers, in the manifest's order, and those an app language needs (iOS `ThemeFontScript`). */
object ThemeFontScripts {
    val all = listOf("latin", "latin-ext", "cyrillic", "greek", "vietnamese")

    /**
     * By language code ("pl", "ru", "pt-BR"): Latin always, plus what [ThemeDefaults.LANGUAGE_SCRIPTS] (generated from
     * `LANGUAGE_SCRIPTS` in `Tools/gen_themes.py`, the table iOS reads too) lists for it.
     */
    fun required(language: String): Set<String> =
        setOf("latin") + (ThemeDefaults.LANGUAGE_SCRIPTS[language.lowercase().split('-', '_').firstOrNull().orEmpty()] ?: emptySet())
}

/** The family and weight a themed role draws in (iOS `ThemeFontChoice`). */
@Immutable
data class ThemeFontChoice(val family: String, val weight: ThemeFontWeight)

/**
 * The family and weight a themed [role] draws in for an app [language], the rule of iOS `ThemeFonts.choice`: its own,
 * unless the language needs a script its bundled family lacks and the theme names a bundled fallback covering that
 * script (the first such script in [ThemeFontScripts.all]); then the fallback at the same weight, moved to the nearest
 * weight it has. A system face, an unbundled family and a role at its [default] keep their own family.
 */
fun themeFontChoice(theme: Theme, role: ThemeFontRole, default: ThemeFontRole, language: String,
                    weight: ThemeFontWeight = role.weight): ThemeFontChoice {
    val own = ThemeFontChoice(role.family, weight)
    if (role == default || theme.scriptFallbacks.isEmpty()) return own
    val family = ThemeFontCatalog.byFamily(role.family) ?: return own
    val missing = ThemeFontScripts.required(language) - family.scripts.toSet()
    for (script in ThemeFontScripts.all) {
        if (script !in missing) continue
        val fallback = theme.scriptFallbacks[script]?.let { ThemeFontCatalog.byFamily(it) } ?: continue
        if (script in fallback.scripts) return ThemeFontChoice(fallback.family, fallback.nearestWeight(weight))
    }
    return own
}

/** The app's text language: the default locale, which `AppLanguagePrefs` sets to the chosen UI language. */
internal fun appFontLanguage(): String = java.util.Locale.getDefault().toLanguageTag()

/**
 * The bundled fonts as Compose families, loaded from the assets on first use (iOS `ThemeFonts.registerBundled`).
 * [init] keeps the application's asset manager; until it ran, every named family falls back to the role's default.
 */
object ThemeFontFiles {
    @Volatile private var assets: android.content.res.AssetManager? = null
    private val cache = java.util.concurrent.ConcurrentHashMap<String, FontFamily>()

    val ready: Boolean get() = assets != null

    fun init(context: android.content.Context) {
        if (assets == null) assets = context.applicationContext.assets
        UserFontStore.init(context)
    }

    /**
     * The Compose family a theme names (case and spaces ignored): a bundled one, else one the wearer imported
     * ([UserFontStore]); null for a system face or an unknown name.
     */
    fun family(name: String): FontFamily? {
        val entry = ThemeFontCatalog.byFamily(name) ?: return UserFontStore.family(name)
        val manager = assets ?: return null
        return cache.getOrPut(entry.family) { build(entry, manager) }
    }

    @OptIn(ExperimentalTextApi::class)
    private fun build(entry: ThemeFontFamily, manager: android.content.res.AssetManager): FontFamily {
        val folder = "${ThemeFontCatalog.ASSET_ROOT}/${entry.directory}"
        return if (entry.variable) {
            val path = "$folder/${entry.files.first().name}"
            FontFamily(entry.weights.map { w ->
                Font(path, manager, FontWeight(w), variationSettings = FontVariation.Settings(FontVariation.weight(w)))
            })
        } else {
            FontFamily(entry.files.map { f -> Font("$folder/${f.name}", manager, FontWeight(f.weight ?: 400)) })
        }
    }
}

/**
 * The face of a theme role: the system stand-ins (Nunito for `system-rounded`, Inter for `system`, the platform
 * serif for `system-serif`), then a bundled family ([ThemeFontFiles]). A family that is neither falls back to the
 * face of the role's default.
 */
private fun themeFamily(family: String, fallback: String): FontFamily = when (family) {
    ThemeCatalog.FAMILY_SYSTEM_ROUNDED -> roundedFamily
    ThemeCatalog.FAMILY_SYSTEM -> textFamily
    ThemeCatalog.FAMILY_SYSTEM_SERIF -> FontFamily.Serif
    else -> ThemeFontFiles.family(family) ?: if (fallback == family) textFamily else themeFamily(fallback, fallback)
}

/**
 * A style in a themed role: the role's face ([themeFontChoice], so a script its family lacks draws in the theme's
 * fallback) and weight at the style's own size and spacing.
 */
private fun TextStyle.inRole(theme: Theme, language: String, role: ThemeFontRole, default: ThemeFontRole,
                             weight: ThemeFontWeight = role.weight): TextStyle =
    if (role == default) this
    else themeFontChoice(theme, role, default, language, weight).let { drawn ->
        // A themed role sets its spacing to none, as it always drew (a theme's font role carries no tracking).
        copy(fontFamily = themeFamily(drawn.family, default.family), fontWeight = FontWeight(drawn.weight.value),
             letterSpacing = 0.sp)
    }

/**
 * A figure's weight at [size]: the theme's from 40 sp up, [step] weights heavier from 24, twice that below (as iOS;
 * [step] is `ThemeTypography.figureWeightStep`, 1 unless the theme sets it).
 */
internal fun figureWeight(role: ThemeFontRole, size: Float, step: Int = 1): ThemeFontWeight =
    if (size >= 40f) role.weight else if (size >= 24f) role.weight.stepped(step) else role.weight.stepped(2 * step)

/** A theme's figure size against the call site's: 1 unless it names a figure face of its own (iOS scales themed figures only). */
private fun figureScaleOf(theme: Theme): Float =
    if (theme.fonts.figure == ThemeCatalog.defaultFonts.figure) 1f else (theme.typography ?: ThemeTypography.STANDARD).figureScale

/** The active theme's figure size, for a figure drawn at a size of its own (`Forge.type.bodyNumber.copy(fontSize = x * forgeFigureScale)`). */
internal val forgeFigureScale: Float get() = if (ForgeDesign.preview) figureScaleOf(ForgeColorProfile.current.theme) else 1f

/** A figure at a size of its own: the theme's face and the weight it draws that size in, light from 40 up (iOS `ForgeFont.figure`). */
@Composable
internal fun forgeFigureStyle(size: Float): TextStyle {
    val theme = ForgeColorProfile.current.theme
    val weight = figureWeight(theme.fonts.figure, size, (theme.typography ?: ThemeTypography.STANDARD).figureWeightStep)
    // Not a page's main figure, so the header role's width stays off it (its weight is set here anyway).
    return Forge.type.heroNumber.copy(fontSize = size.sp * forgeFigureScale, lineHeight = (size * 1.15f).sp,
                                      fontWeight = FontWeight(weight.value), textGeometricTransform = null)
}

private fun TextStyle.grown(scale: Float): TextStyle =
    if (scale == 1f) this else copy(fontSize = if (fontSize.isSp) fontSize * scale else fontSize,
                                    lineHeight = if (lineHeight.isSp) lineHeight * scale else lineHeight)

/** The type of one theme in an app [language], as iOS's `ForgeFont` roles resolve through `ThemeFonts`. */
internal fun forgeTypeFor(theme: Theme, language: String = appFontLanguage()): ForgeType {
    val f = theme.fonts
    val d = ThemeCatalog.defaultFonts
    val header = theme.header ?: ThemeHeader.STANDARD
    if (f == d) return if (header == ThemeHeader.STANDARD) forgeType
                       else forgeType.copy(heroNumber = header.figure(forgeType.heroNumber, f.figure.family))
    val figureStep = (theme.typography ?: ThemeTypography.STANDARD).figureWeightStep
    val figureScale = figureScaleOf(theme)
    val t = forgeType
    fun TextStyle.role(role: ThemeFontRole, default: ThemeFontRole, weight: ThemeFontWeight = role.weight) =
        inRole(theme, language, role, default, weight)
    return ForgeType(
        title1 = t.title1.role(f.title, d.title), title2 = t.title2.role(f.title, d.title),
        headline = t.headline.role(f.headline, d.headline), body = t.body.role(f.body, d.body),
        bodyNumber = t.bodyNumber.role(f.figure, d.figure, figureWeight(f.figure, step = figureStep, size = ForgeTokens.StrandFont.bodyNumber.size)).grown(figureScale),
        subhead = t.subhead.role(f.body, d.body), caption = t.caption.role(f.caption, d.caption),
        captionNumber = t.captionNumber.role(f.figure, d.figure, figureWeight(f.figure, step = figureStep, size = ForgeTokens.StrandFont.captionNumber.size)).grown(figureScale),
        footnote = t.footnote.role(f.caption, d.caption), overline = t.overline.role(f.label, d.label),
        heroNumber = header.figure(t.heroNumber.role(f.figure, d.figure, figureWeight(f.figure, step = figureStep, size = ForgeTokens.StrandFont.heroNumber.size)).grown(figureScale), f.figure.family),
    )
}

/** A text role of a theme's font table, for [themedClassicStyle]. */
internal enum class ClassicFontRole { FIGURE, TITLE, SECTION, HEADLINE, BODY, CAPTION, LABEL }

/**
 * A style of the screens drawn with the classic tokens (`NoopType`) in the active theme's face for [role], as iOS's
 * `StrandFont` resolves through `themedOr`: in the new design a theme that sets that role draws its family and weight
 * at the style's own size. A role the theme leaves at the default takes the new design's own face ([forgeType]'s), so a
 * classic page beside a Forge page does not fall back to the phone's font; the shipped design keeps the style. A figure takes the theme's figure weight for its size, as [ForgeType]'s figures do.
 */
internal fun themedClassicStyle(style: TextStyle, role: ClassicFontRole): TextStyle {
    if (!ForgeDesign.preview) return style
    val theme = ForgeColorProfile.current.theme
    val f = theme.fonts
    val d = ThemeCatalog.defaultFonts
    val plain = style.copy(fontFamily = if (role == ClassicFontRole.FIGURE) roundedFamily else textFamily)
    if (f == d) return plain
    val (own, default) = when (role) {
        ClassicFontRole.FIGURE -> f.figure to d.figure
        ClassicFontRole.TITLE -> f.title to d.title
        ClassicFontRole.SECTION -> f.section to d.section
        ClassicFontRole.HEADLINE -> f.headline to d.headline
        ClassicFontRole.BODY -> f.body to d.body
        ClassicFontRole.CAPTION -> f.caption to d.caption
        ClassicFontRole.LABEL -> f.label to d.label
    }
    if (own == default) return plain
    val weight = if (role == ClassicFontRole.FIGURE) {
        val step = (theme.typography ?: ThemeTypography.STANDARD).figureWeightStep
        figureWeight(own, step = step, size = if (style.fontSize.isSp) style.fontSize.value else 17f)
    } else own.weight
    val drawn = style.inRole(theme, appFontLanguage(), own, default, weight)
    return if (role == ClassicFontRole.FIGURE) drawn.grown(figureScaleOf(theme)) else drawn
}

/** Built once per theme and app language, so [Forge.type] costs a lookup and a new locale builds its own type. */
private val forgeTypeCache = java.util.concurrent.ConcurrentHashMap<String, ForgeType>()

/** The editor preview's type, one at a time: every change of the draft is a new theme, which the cache would keep. */
private var previewTypeSlot: Triple<Theme, String, ForgeType>? = null

/** The active theme's type in the new design, the shipped type otherwise. */
internal fun activeForgeType(): ForgeType {
    if (!ForgeDesign.preview) return forgeType
    val theme = ForgeColorProfile.current.theme
    // Before the fonts can load (no asset manager yet) a theme's type is built but not kept, so it is built again
    // with its own faces once they can.
    val language = appFontLanguage()
    if (!ThemeFontFiles.ready) return forgeTypeFor(theme, language)
    if (ForgeColorProfile.drawsPreview) {
        val key = "$language|${UserFontStore.revision}"
        previewTypeSlot?.takeIf { it.first === theme && it.second == key }?.let { return it.third }
        return forgeTypeFor(theme, language).also { previewTypeSlot = Triple(theme, key, it) }
    }
    // Keyed by the theme's identity too, so a registered theme replaced under its id builds its type again.
    // And by the imported fonts' revision, so a family imported or removed after the type was built is drawn.
    val fonts = UserFontStore.revision
    return forgeTypeCache.getOrPut("${theme.id}|${System.identityHashCode(theme)}|$language|$fonts") { forgeTypeFor(theme, language) }
}

/**
 * At a large system text size a long word is wider than a tile and Android breaks it between two letters
 * ("Blutsauersto|ff", Android photos 2026-12-28). There the styles hyphenate, as iOS does; at ordinary sizes nothing
 * changes.
 */
private fun forTextSize(type: ForgeType): ForgeType {
    val large = runCatching { android.content.res.Resources.getSystem().configuration.fontScale >= 1.2f }.getOrDefault(false)
    if (!large) return type
    hyphenatedSlot?.takeIf { it.first === type }?.let { return it.second }
    fun TextStyle.broken() = copy(hyphens = androidx.compose.ui.text.style.Hyphens.Auto,
                                  lineBreak = androidx.compose.ui.text.style.LineBreak.Heading)
    return ForgeType(
        type.title1.broken(), type.title2.broken(), type.headline.broken(), type.body.broken(), type.bodyNumber,
        type.subhead.broken(), type.caption.broken(), type.captionNumber, type.footnote.broken(),
        type.overline.broken(), type.heroNumber,
    ).also { hyphenatedSlot = type to it }
}

@Volatile
private var hyphenatedSlot: Pair<ForgeType, ForgeType>? = null

/** Spacing and shapes in dp, from the same tokens; the radii and the three spacing tokens from the active theme. */
object ForgeMetrics {
    /**
     * The side margin of a page and of a sheet: the theme's own page margin in the new design (owner, 2026-12-26: one
     * margin everywhere), so a hosted screen, a sheet and a Forge page end on the same edge. Android's 16 otherwise.
     */
    val screenPadding: Dp get() =
        if (ForgeDesign.preview) ForgeColorProfile.current.theme.spacing.gutterDetail.dp else ForgeTokens.NoopMetrics.screenPadding.dp
    val cardPadding = ForgeTokens.NoopMetrics.cardPadding.dp
    // The new design (preview) uses Apple's tight grouped corners, as iOS's `ForgeRadius.card` (14): 22 and 17 read
    // as soft and bubbly beside it. The shipped Forge keeps its tokens.
    val cardRadius: Dp get() = if (ForgeDesign.preview) themeRadii.card.dp else ForgeTokens.NoopMetrics.cardRadius.dp
    val groupedRadius: Dp get() = if (ForgeDesign.preview) themeRadii.card.dp else ForgeTokens.NoopMetrics.groupedRadius.dp
    /** A filled block inside a card (iOS `ForgeRadius.inner`). */
    val innerRadius: Dp get() = themeRadii.inner.dp
    /** A field, a segmented control, a menu (iOS `ForgeRadius.control`). */
    val controlRadius: Dp get() = themeRadii.control.dp
    /** A button that is not a capsule (iOS `ForgeRadius.button`). */
    val buttonRadius: Dp get() = themeRadii.button.dp
    /** A large panel or sheet (iOS `ForgeRadius.panel`). */
    val panelRadius: Dp get() = themeRadii.panel.dp
    // The radius ladder (iOS `ForgeRadius.xs` ... `.xxl`), each step the number the screens drew before themes.
    /** 4: a small mark or fill inside a card. */
    val xsRadius: Dp get() = themeRadii.xs.dp
    /** 6: a small block, a badge, a thumbnail. */
    val sRadius: Dp get() = themeRadii.s.dp
    /** 8: a chip or a small tile. */
    val mRadius: Dp get() = themeRadii.m.dp
    /** 16: a large tile or a row block. */
    val lRadius: Dp get() = themeRadii.l.dp
    /** 18: a board tile (a plan day, a quick action). */
    val tileRadius: Dp get() = themeRadii.tile.dp
    /** 20: a dialog or a sheet drawn by hand. */
    val sheetRadius: Dp get() = themeRadii.sheet.dp
    /** 22: a soft card. */
    val xlRadius: Dp get() = themeRadii.xl.dp
    /** 24: a large picture or feature card. */
    val featureRadius: Dp get() = themeRadii.feature.dp
    /** 28: the largest stage. */
    val xxlRadius: Dp get() = themeRadii.xxl.dp
    // The shell tokens (iOS `Theme.pageGlow`, `resolvedTabBar`): the active theme's in the new design, none in the
    // shipped one. A theme without them draws as before ([ForgePageGlow], [ForgeTabBarFade], the shell's tab bar).
    /** The tinted wash at the top of a page, null for none. */
    val pageGlow: ThemePageGlow? get() = if (ForgeDesign.preview) ForgeColorProfile.current.theme.pageGlow else null
    /** The tab bar's fill, hairline and chosen-tab pill. */
    val tabBar: ThemeTabBar get() =
        (if (ForgeDesign.preview) ForgeColorProfile.current.theme.tabBar else null) ?: ThemeTabBar.STANDARD
    /** How far above the tab bar a page fades into its canvas; 0 for no fade. */
    val tabBarContentFade: Dp get() = tabBar.contentFade.dp
    // The palette and type tokens (iOS `ThemePalette`, `ThemeControls`, `ThemeSectionLabel`): the active theme's in the
    // new design, the standard ones in the shipped design ([forgeArea], [ForgeSectionLabel], [ForgeMenuIcon], the
    // segmented controls).
    /** The theme's data palette, null when it keeps the chart style's colours. */
    val palette: ThemePalette? get() = if (ForgeDesign.preview) ForgeColorProfile.current.theme.palette else null
    /** Button fill and menu symbol style. */
    val controls: ThemeControls get() =
        (if (ForgeDesign.preview) ForgeColorProfile.current.theme.controls else null) ?: ThemeControls.STANDARD
    /**
     * A section's title style. A theme that ships with the app never writes its titles in capitals (iOS
     * `ThemeSectionLabel.active`): sentence case at 20 sp in the theme's section face. Capitals stay a choice of a
     * wearer's own theme.
     */
    val sectionLabel: ThemeSectionLabel get() {
        val theme = if (ForgeDesign.preview) ForgeColorProfile.current.theme else return ThemeSectionLabel.STANDARD
        val label = theme.sectionLabel ?: ThemeSectionLabel.STANDARD
        return if (label.uppercase && ThemeCatalog.all.any { it.id == theme.id }) ThemeSectionLabel.STANDARD else label
    }
    /**
     * A hand-drawn segmented control's track, a point under [controlRadius] (9 by default), and its thumb, inset by
     * the track's 2 dp padding (7 by default), so the two stay concentric under every theme.
     */
    val segmentRadius: Dp get() = (themeRadii.control - 1f).coerceAtLeast(0f).dp
    val segmentThumbRadius: Dp get() = (themeRadii.control - 3f).coerceAtLeast(0f).dp
    /**
     * The page's side margin, inside a card, between two cards (iOS `ForgeSpacing`): the active theme's in the new
     * design, Android's own numbers (16, 16, 12) in the shipped one.
     */
    val gutter: Dp get() = if (ForgeDesign.preview) ForgeColorProfile.current.theme.spacing.gutter.dp else screenPadding
    val themeCardPadding: Dp get() = if (ForgeDesign.preview) ForgeColorProfile.current.theme.spacing.cardPadding.dp else cardPadding
    val cardGap: Dp get() = if (ForgeDesign.preview) ForgeColorProfile.current.theme.spacing.cardGap.dp else 12.dp
    /**
     * The per-page steps (iOS `ForgeSpacing`): Today's margin, a pushed page's. In the new design Today takes the
     * page margin of every other page (iOS `ForgeSpacing.gutterToday`); Android's own margin (22 on Today, 16
     * elsewhere) stays in the shipped design.
     */
    val gutterToday: Dp get() = if (ForgeDesign.preview) gutter else todayMargin
    val gutterDetail: Dp get() = if (ForgeDesign.preview) ForgeColorProfile.current.theme.spacing.gutterDetail.dp else screenPadding
    /**
     * The gap between a tab's stack of cards (iOS `ForgeSpacing.cardGapTab`). The Android pages never drew iOS's 14, so
     * a page passes its own gap as [own]: it is kept unless the theme moves the step off its default (Lumen's 12).
     */
    fun cardGapTab(own: Dp): Dp = themedStep(own, ForgeColorProfile.current.theme.spacing.cardGapTab, ThemeDefaults.SPACING_CARD_GAP_TAB)
    /** The gap between a pushed page's stack of cards (iOS `ForgeSpacing.cardGapDetail`), as [cardGapTab]. */
    fun cardGapDetail(own: Dp): Dp = themedStep(own, ForgeColorProfile.current.theme.spacing.cardGapDetail, ThemeDefaults.SPACING_CARD_GAP_DETAIL)
    private fun themedStep(own: Dp, value: Float, default: Float): Dp =
        if (ForgeDesign.preview && value != default) value.dp else own
    /** Figure weights, a figure's unit and the header title's size (iOS `ThemeTypography.active`); standard in the shipped design. */
    val typography: ThemeTypography get() =
        (if (ForgeDesign.preview) ForgeColorProfile.current.theme.typography else null) ?: ThemeTypography.STANDARD
    private val themeRadii: ThemeRadii get() = ForgeColorProfile.current.theme.radii
    /**
     * The rings' card and other hero cards (iOS `ForgeHeroChamber`, `ForgeRadius.xxl`): the theme's largest step in the
     * new design, so a square theme draws them square too; the shipped design keeps its token.
     */
    val heroRadius: Dp get() = if (ForgeDesign.preview) themeRadii.xxl.dp else ForgeTokens.NoopMetrics.heroRadius.dp
    val gap = ForgeTokens.NoopMetrics.gap.dp
    val sectionGap = ForgeTokens.NoopMetrics.sectionGap.dp
    /** Between the rings and whatever follows, as iOS keeps it: more than a section break. */
    val heroGap = ForgeTokens.NoopMetrics.heroGap.dp
    /** Today's side margin and the room between its tiles, as iOS keeps them. */
    val todayMargin = ForgeTokens.NoopMetrics.todayMargin.dp
    val todayTileGap = ForgeTokens.NoopMetrics.todayTileGap.dp
    val rowSpacing = ForgeTokens.NoopMetrics.rowSpacing.dp
    val space1 = ForgeTokens.NoopMetrics.space1.dp
    val space2 = ForgeTokens.NoopMetrics.space2.dp
    val space3 = ForgeTokens.NoopMetrics.space3.dp
    val space4 = ForgeTokens.NoopMetrics.space4.dp
    val space5 = ForgeTokens.NoopMetrics.space5.dp
    val space6 = ForgeTokens.NoopMetrics.space6.dp
    val space8 = ForgeTokens.NoopMetrics.space8.dp
    val chartHeight = ForgeTokens.NoopMetrics.chartHeight.dp
    val hairline = ForgeTokens.NoopMetrics.hairlineWidth.dp
    val minHitTarget = ForgeTokens.NoopButtonMetrics.minHitTarget.dp
    val tabBarClearance = ForgeTokens.NoopMetrics.tabBarClearance.dp
    /** Content never stretches wider than this on a tablet or an unfolded foldable. */
    val maxContentWidth = 720.dp
}

/** Material's own text styles on Inter, for the Material components the Forge screens use. */
private val forgeTypography = Typography().let { t ->
    t.copy(
        displayLarge = t.displayLarge.copy(fontFamily = roundedFamily), displayMedium = t.displayMedium.copy(fontFamily = roundedFamily),
        displaySmall = t.displaySmall.copy(fontFamily = roundedFamily), headlineLarge = t.headlineLarge.copy(fontFamily = roundedFamily),
        headlineMedium = t.headlineMedium.copy(fontFamily = roundedFamily), // A dialog's title: iOS sets it in the text face and semibold.
        headlineSmall = t.headlineSmall.copy(fontFamily = textFamily, fontWeight = FontWeight.SemiBold, fontSize = 20.sp),
        titleLarge = t.titleLarge.copy(fontFamily = textFamily), titleMedium = t.titleMedium.copy(fontFamily = textFamily),
        titleSmall = t.titleSmall.copy(fontFamily = textFamily), bodyLarge = t.bodyLarge.copy(fontFamily = textFamily),
        bodyMedium = t.bodyMedium.copy(fontFamily = textFamily), bodySmall = t.bodySmall.copy(fontFamily = textFamily),
        labelLarge = t.labelLarge.copy(fontFamily = textFamily), labelMedium = t.labelMedium.copy(fontFamily = textFamily),
        labelSmall = t.labelSmall.copy(fontFamily = textFamily),
    )
}

private val LocalForgeColors = staticCompositionLocalOf { forgeColors(dark = false) }

object Forge {
    val colors: ForgeColors @Composable get() = LocalForgeColors.current
    /** The active theme's type (`forgeTypeFor`); the type before themes for every theme that keeps the defaults. */
    val type: ForgeType get() = forTextSize(activeForgeType())
    /**
     * Secondary text on a see-through card, iOS's `secondaryOnPicture`: the card's own ink with the contrast the
     * picture behind it takes. Not [sceneInk], which is white over a night scene and all but vanished on the light
     * card in front of it.
     */
    val secondaryOnPicture: Color @Composable get() =
        if (LocalForgeColors.current.dark) Color.White.copy(alpha = 0.78f) else Color.Black.copy(alpha = 0.72f)
    /** Ink for text straight on the scene (headers, section titles); the normal text colours off a scene. */
    val sceneInk: SceneInk @Composable get() = LocalSceneInk.current
        ?: colors.let { SceneInk(it.text, it.textSecondary, it.textTertiary, it.dark) }
}

/**
 * Light or dark: the app's Appearance choice (`AppearancePrefs`, shared with the classic screens and set in
 * Forge Settings), the system's when that is System, as on iOS.
 */
@Composable
fun forgeDark(): Boolean = when (ForgeColorProfile.current.theme.scheme.takeIf { ForgeDesign.preview }) {
    // A theme made for one appearance forces it (Ember light, Lumen dark), as on iOS (`StrandiOSApp`).
    ThemeScheme.LIGHT -> false
    ThemeScheme.DARK -> true
    else -> forgeAppearanceDark()
}

@Composable
private fun forgeAppearanceDark(): Boolean = when (AppearancePrefs.mode) {
    AppearanceMode.LIGHT -> false
    AppearanceMode.DARK -> true
    AppearanceMode.SYSTEM -> isSystemInDarkTheme()
}

/** True inside Training, where every control wears the training orange (iOS sets the tab's control colour once). */
private val LocalTrainingArea = staticCompositionLocalOf { false }

/** The Forge theme, light or dark by [forgeDark]; the whole screen darkens, not only the cards. */
@Composable
fun ForgeTheme(dark: Boolean = forgeDark(), content: @Composable () -> Unit) {
    val training = LocalTrainingArea.current
    val colors = forgeColors(dark).let { if (training) remember(it) { it.forTraining() } else it }
    // A text button's words need the deeper orange on a light sheet; in the dark the bright one reads better.
    val primary = if (training && !dark) colors.trainingFill else colors.accent
    // No tint on raised surfaces: Material mixes the accent into every dialog and sheet otherwise, a blue no iOS sheet has.
    // Solid, since a theme that stands on a place has see-through cards: a menu opened over text would show it through.
    val solid = colors.surface.compositeOver(colors.canvas.copy(alpha = 1f))
    val material = if (dark) {
        darkColorScheme(primary = primary, onPrimary = colors.onAccent, background = colors.canvas, surface = solid,
                        onBackground = colors.text, onSurface = colors.text, outline = colors.border, surfaceTint = solid)
    } else {
        lightColorScheme(primary = primary, onPrimary = colors.onAccent, background = colors.canvas, surface = solid,
                         onBackground = colors.text, onSurface = colors.text, outline = colors.border, surfaceTint = solid)
    }
    CompositionLocalProvider(LocalForgeColors provides colors) {
        MaterialTheme(colorScheme = material, typography = forgeTypography, content = content)
    }
}

/** Draws [content] in Training's colour: dialogs, menus, links and switches, wherever the page was opened from. */
@Composable
fun TrainingArea(content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalTrainingArea provides true) { ForgeTheme(content = content) }
}

/**
 * Words, marks and shades drawn over a photo (iOS writes `.white` and `.black` over the Studio's photo heroes and
 * tiles): the same in light and dark, since the photo, not the page, is the background.
 */
object ForgePhoto {
    val ink = Color.White
    val shade = Color.Black
}

/** Apple's system fill (`Color(.systemFill)`, iOS `ForgeColor.fill`): a neutral track or chip under a value. */
val ForgeColors.systemFill: Color get() = Color(0xFF767680).copy(alpha = if (dark) 0.26f else 0.13f)

/**
 * The size ladder for a [Forge.type] role drawn at a size of its own: `Forge.type.caption.copy(fontSize =
 * ForgeDisplaySize.caption2)` instead of `11.sp`. The role keeps the theme's face; the step names the size. Apple's
 * text styles at the default text size where iOS uses one (`caption2` 11 to `largeTitle` 34), named figure steps
 * above and below them. The mapping from each literal is in `docs/fork/design/THEME_TOKEN_MAP.md`. Sizes are not
 * theme data; a figure alone follows the theme's [forgeFigureScale], for a condensed face.
 */
object ForgeDisplaySize {
    /** 9: a count in a badge, a grid label under a chart. */
    val micro = 9.sp
    /** 10: a line under a small tile. */
    val tiny = 10.sp
    /** 11: iOS `.caption2`. */
    val caption2 = 11.sp
    /** 12: iOS `.caption`. */
    val caption = 12.sp
    /** 13: iOS `.footnote`. */
    val footnote = 13.sp
    /** 15: iOS `.subheadline`. */
    val subheadline = 15.sp
    /** 16: iOS `.callout`. */
    val callout = 16.sp
    /** 17: iOS `.headline` and `.body`. */
    val headline = 17.sp
    /** 20: iOS `.title3`, a stat in a tile. */
    val stat = 20.sp
    /** 22: iOS `.title2`, a tile's figure. */
    val title2 = 22.sp
    /** 24: a small figure in a card. */
    val figureSmall = 24.sp
    /** 26: a figure beside a label (a bedtime, a stage's share). */
    val figureMedium = 26.sp
    /** 28: iOS `.title`. */
    val title = 28.sp
    /** 30: a timer or a vital's figure. */
    val figureLarge = 30.sp
    /** 34: iOS `.largeTitle`. */
    val largeTitle = 34.sp
    /** 36: a day's total. */
    val display = 36.sp
    /** 40: a large head figure. */
    val largeTitleLine = 40.sp
    /** 46: a page's hero figure. */
    val hero = 46.sp
    /** 48: a circuit's countdown. */
    val heroLarge = 48.sp
    /** 52: the largest figure on a page. */
    val heroMax = 52.sp
    /** 84: the gap in years inside AgeLess's open ring. */
    val ring = 84.sp
}
