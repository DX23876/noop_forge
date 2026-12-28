package com.noop.ui.forge

import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextGeometricTransform
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/*
 * How a theme draws the building blocks (iOS `ThemeRoles.swift`): the optional groups `charts`, `sleepStages`, `rating`,
 * `header` and `night` of a theme file (`Themes/SCHEMA.md`). They say how a chart, a night's stages, a rating, the main
 * figure and the top of the Sleep page are drawn, never where they stand or whether a number shows. Every default
 * ([ThemeDefaults], generated) is the drawing before these groups, and the shipped design never reads them.
 *
 * Analysis migration required: no. Themes change how the app looks, never a stored value.
 */

/** An enum value and its spelling in a theme file. */
interface ThemeRaw { val raw: String }

internal inline fun <reified E> themeRaw(raw: String?): E? where E : Enum<E>, E : ThemeRaw =
    enumValues<E>().firstOrNull { it.raw == raw }

// Charts

/** The colour of a chart's main line: what it shows, or the main text colour (the newest point keeps the data colour). */
enum class ThemeLineInk(override val raw: String) : ThemeRaw { DATA("data"), NEUTRAL("neutral") }

/** How an estimated stretch differs from a measured one: always by its shape, so it shows without colour too. */
enum class ThemeEstimateMark(override val raw: String) : ThemeRaw { DASHED("dashed"), DOTTED("dotted") }

/** How every chart is drawn ([ForgeChart] is the one place that reads it). */
@Immutable
data class ThemeCharts(
    val line: ThemeLineInk = ThemeDefaults.CHARTS_LINE, val lineWidth: Float = ThemeDefaults.CHARTS_LINE_WIDTH,
    /** Whether the newest reading has a dot of its own. */
    val endPoint: Boolean = ThemeDefaults.CHARTS_END_POINT,
    /** The grid's line width; 0 draws no grid. */
    val gridWidth: Float = ThemeDefaults.CHARTS_GRID_WIDTH,
    val rangeOpacity: Float = ThemeDefaults.CHARTS_RANGE_OPACITY, val pastOpacity: Float = ThemeDefaults.CHARTS_PAST_OPACITY,
    /** The corners of bars; null keeps each chart's own. */
    val barRadius: Float? = ThemeDefaults.CHARTS_BAR_RADIUS,
    val estimated: ThemeEstimateMark = ThemeDefaults.CHARTS_ESTIMATED,
) {
    companion object {
        val STANDARD = ThemeCharts()

        /** The charts drawn now; the standard ones in the shipped design. */
        val active: ThemeCharts get() = activeTheme()?.charts ?: STANDARD
    }
}

/** The theme drawn now, null in the shipped design. */
private fun activeTheme(): Theme? = if (ForgeDesign.preview) ForgeColorProfile.current.theme else null

// Sleep stages

/** The four stages, in the order a night is drawn from top to bottom. */
enum class ThemeStage { AWAKE, REM, LIGHT, DEEP }

/** The second mark that tells sleep stages apart without colour (iOS `ThemeStageMark`). */
enum class ThemeStageMark(override val raw: String) : ThemeRaw {
    /** Colour alone (a chart with a lane per stage tells them apart by the lane). */
    PLAIN("plain"),
    /** Each stage at its own height, awake the tallest, deep the lowest. */
    HEIGHT("height"),
    /** A pattern over each stage: awake crossed, REM slanted, light dotted, deep solid. */
    PATTERN("pattern");

    /** How much of a strip's height [stage] fills. */
    fun share(stage: ThemeStage): Float = if (this != HEIGHT) 1f else when (stage) {
        ThemeStage.AWAKE -> 1f
        ThemeStage.REM -> 0.8f
        ThemeStage.LIGHT -> 0.6f
        ThemeStage.DEEP -> 0.4f
    }
}

/** The four stage colours, always as a set. */
@Immutable
data class ThemeStageColors(val awake: ForgeColor, val rem: ForgeColor, val light: ForgeColor, val deep: ForgeColor)

/** How a night's stages are drawn. Null colours keep the chart style's. */
@Immutable
data class ThemeSleepStages(val colors: ThemeStageColors? = null, val mark: ThemeStageMark = ThemeDefaults.STAGE_MARK) {
    companion object {
        val STANDARD = ThemeSleepStages()
        val active: ThemeSleepStages get() = activeTheme()?.sleepStages ?: STANDARD
    }
}

/**
 * One stage's block in a strip: its colour, at the height or under the pattern the active theme marks it with, or another
 * [mark] for a picture of one kind.
 */
@Composable
internal fun ThemeStageBlock(stage: ThemeStage, color: Color, modifier: Modifier, radius: Dp = 3.dp,
                             mark: ThemeStageMark = ThemeSleepStages.active.mark) {
    val shape = RoundedCornerShape(radius)
    if (mark == ThemeStageMark.PLAIN) {
        Box(modifier.background(color, shape))
        return
    }
    val lines = Forge.colors.surface
    Box(modifier, contentAlignment = Alignment.BottomStart) {
        Box(Modifier.fillMaxWidth().fillMaxHeight(mark.share(stage)).clip(shape).background(color).drawWithContent {
            drawContent()
            if (mark == ThemeStageMark.PATTERN) stagePattern(stage, lines)
        })
    }
}

/** [ThemeStageBlock] inside a picture drawn as one canvas: the stage's block in the [box] at [at]. */
internal fun DrawScope.themeStageBlock(stage: ThemeStage, color: Color, at: Offset, box: Size, radius: Dp, lines: Color) {
    val mark = ThemeSleepStages.active.mark
    val height = if (mark == ThemeStageMark.PLAIN) box.height else box.height * mark.share(stage)
    val top = at.y + box.height - height
    drawRoundRect(color, Offset(at.x, top), Size(box.width, height), CornerRadius(radius.toPx()))
    if (mark == ThemeStageMark.PATTERN) clipRect(at.x, top, at.x + box.width, top + height) {
        inset(at.x, top, size.width - at.x - box.width, size.height - top - height) { stagePattern(stage, lines) }
    }
}

/** The stage a night's stored word stands for. */
internal fun themeStage(word: String): ThemeStage = when (word) {
    "wake" -> ThemeStage.AWAKE
    "light" -> ThemeStage.LIGHT
    "deep" -> ThemeStage.DEEP
    else -> ThemeStage.REM
}

private fun DrawScope.stagePattern(stage: ThemeStage, ink: Color) {
    val step = 5.dp.toPx()
    val h = size.height
    fun slant(up: Boolean) {
        var x = -h
        while (x < size.width) {
            drawLine(ink, Offset(x, if (up) h else 0f), Offset(x + h, if (up) 0f else h), 1.dp.toPx())
            x += step
        }
    }
    when (stage) {
        ThemeStage.AWAKE -> { slant(true); slant(false) }
        ThemeStage.REM -> slant(true)
        ThemeStage.LIGHT -> {
            var x = step / 2
            while (x < size.width) { drawCircle(ink, 0.75.dp.toPx(), Offset(x, h / 2)); x += step }
        }
        ThemeStage.DEEP -> Unit
    }
}

// Rating

/**
 * Five steps from low to high for any measured value (iOS `ThemeRatingStep`). A step always comes with its [place] on
 * the ladder, 1 to 5: a second mark, so it is never told by colour alone.
 */
enum class ThemeRatingStep {
    VERY_LOW, LOW, MIDDLE, HIGH, VERY_HIGH;

    val place: Int get() = ordinal + 1

    companion object {
        /**
         * The step [value] falls in when [low] to [high] is cut into five equal parts; values outside take the end
         * steps. Null for a value or range that is not a number.
         */
        fun of(value: Double, low: Double, high: Double): ThemeRatingStep? {
            val span = high - low
            if (!value.isFinite() || !span.isFinite() || span <= 0) return null
            return entries[((value - low) / span * 5).toInt().coerceIn(0, 4)]
        }
    }
}

/** The five steps' colours, apart from the colours of Charge, Effort and Rest: what they rate may be any of them. */
@Immutable
data class ThemeRating(val veryLow: ForgeColor, val low: ForgeColor, val middle: ForgeColor, val high: ForgeColor,
                       val veryHigh: ForgeColor) {
    operator fun get(step: ThemeRatingStep): ForgeColor = when (step) {
        ThemeRatingStep.VERY_LOW -> veryLow
        ThemeRatingStep.LOW -> low
        ThemeRatingStep.MIDDLE -> middle
        ThemeRatingStep.HIGH -> high
        ThemeRatingStep.VERY_HIGH -> veryHigh
    }

    companion object {
        val active: ThemeRating get() = activeTheme()?.rating ?: ThemeDefaults.RATING
    }
}

// Header

/** What stands behind the main figure at the top of a page: the page, the theme's card, or a wash of the page's colour. */
enum class ThemeHeaderSurface(override val raw: String) : ThemeRaw { PLAIN("plain"), CARD("card"), TINT("tint") }

/**
 * How wide a figure's digits are drawn. Only the system's face has widths on iOS, so only its stand-in is stretched
 * here ([scale]); a theme's own family keeps its own.
 */
enum class ThemeFigureWidth(override val raw: String, val scale: Float) : ThemeRaw {
    COMPRESSED("compressed", 0.8f), CONDENSED("condensed", 0.9f), STANDARD("standard", 1f), EXPANDED("expanded", 1.12f),
}

/** How Today's header sets the three scores (iOS `ThemeHeaderScores`). */
enum class ThemeHeaderScores(override val raw: String) : ThemeRaw {
    /** Three equal rings. */
    RINGS("rings"),
    /** One large ring between two small ones. */
    LARGE("large"),
    /** Three bars, each over the wearer's usual range. */
    BARS("bars"),
    /** Last night in a sentence, the three figures under it. */
    SENTENCE("sentence"),
    /** One very large figure with the other two beside it, each over its usual range, free on the page. */
    FIGURES("figures");

    companion object {
        /** The wearer's own choice, stored under this key on both phones and carried in the backup. */
        const val KEY = "today.header"

        /** The wearer's choice, else what the active theme proposes. A choice therefore outlives a change of theme. */
        fun resolve(stored: String?, proposed: ThemeHeaderScores = ThemeHeader.active.scores): ThemeHeaderScores =
            entries.firstOrNull { it.raw == stored } ?: proposed
    }
}

/**
 * The order the three scores stand in at the top of Today, the wearer's own (Swift `TodayScoreOrder`, StrandDesign). With
 * one large ring the first is the large one and the other two stand left and right of it. Presentation only: the header
 * draws before the core is loaded.
 */
internal object TodayScoreOrder {
    /** Stored under this key on both phones and carried in the backup, as "effort,charge,rest". */
    const val KEY = "today.scoreOrder"
    val standard = listOf("charge", "effort", "rest")

    /** Every order there is, the standard one first. */
    val all: List<List<String>> = standard.flatMap { first ->
        (standard - first).flatMap { second -> (standard - first - second).map { listOf(first, second, it) } }
    }

    /** The stored order; anything that does not name each score once leaves the standard one. */
    fun resolve(stored: String?): List<String> = stored.orEmpty().split(",").takeIf { it in all } ?: standard
}

/** The main figure at the top of a page. [ForgeType.heroNumber] and [themeHeaderSurface] read it. */
@Immutable
data class ThemeHeader(
    val surface: ThemeHeaderSurface = ThemeDefaults.HEADER_SURFACE,
    /** The main figure's weight; null keeps the figure role's. */
    val figureWeight: ThemeFontWeight? = ThemeDefaults.HEADER_FIGURE_WEIGHT,
    val figureWidth: ThemeFigureWidth = ThemeDefaults.HEADER_FIGURE_WIDTH,
    /** How the theme proposes to set Today's scores, until the wearer chooses ([ThemeHeaderScores.resolve]). */
    val scores: ThemeHeaderScores = ThemeDefaults.HEADER_SCORES,
) {
    /** [style], a main figure's, at the theme's weight and width; exactly [style] while the theme sets neither. */
    internal fun figure(style: TextStyle, family: String): TextStyle {
        val system = family == ThemeCatalog.FAMILY_SYSTEM || family == ThemeCatalog.FAMILY_SYSTEM_ROUNDED ||
            family == ThemeCatalog.FAMILY_SYSTEM_SERIF
        var drawn = style
        if (figureWeight != null) drawn = drawn.copy(fontWeight = FontWeight(figureWeight.value))
        if (figureWidth != ThemeFigureWidth.STANDARD && system)
            drawn = drawn.copy(textGeometricTransform = TextGeometricTransform(scaleX = figureWidth.scale))
        return drawn
    }

    companion object {
        val STANDARD = ThemeHeader()
        val active: ThemeHeader get() = activeTheme()?.header ?: STANDARD
    }
}

/**
 * The surface the active theme lays behind a page's main figure: nothing at all by default, else its card or a wash of
 * [tint], each with room around the figure.
 */
@Composable
internal fun Modifier.themeHeaderSurface(tint: Color, padding: Dp = 16.dp): Modifier {
    val shape = RoundedCornerShape(ForgeMetrics.cardRadius)
    return when (ThemeHeader.active.surface) {
        ThemeHeaderSurface.PLAIN -> this
        ThemeHeaderSurface.CARD -> background(Forge.colors.surface, shape).padding(padding)
        ThemeHeaderSurface.TINT -> background(tint.copy(alpha = 0.12f), shape).padding(padding)
    }
}

// Night

/** How the top of the Sleep page is drawn (iOS `ThemeNightTop`). */
enum class ThemeNightTop(override val raw: String) : ThemeRaw {
    /** Each phone's own drawing from before the key. */
    STANDARD("standard"),
    /** The page's ground and nothing else. */
    PLAIN("plain"),
    /** The night sky. */
    SKY("sky"),
    /** The theme's background scene; the sky under a theme without one ([drawn]). */
    SCENE("scene");

    /** What is drawn when a scene may be missing: a theme can name `scene` and no background scene. */
    fun drawn(sceneAvailable: Boolean): ThemeNightTop = if (this == SCENE && !sceneAvailable) SKY else this
}

/** The night role: the top of the Sleep page. */
@Immutable
data class ThemeNight(val top: ThemeNightTop = ThemeDefaults.NIGHT_TOP) {
    companion object {
        val STANDARD = ThemeNight()

        /** The top drawn now, with the sky already in place of a scene the theme does not have. */
        val activeTop: ThemeNightTop get() {
            val theme = activeTheme() ?: return ThemeNightTop.STANDARD
            return (theme.night ?: STANDARD).top.drawn(ThemeBackdropKind.of(theme.background) is ThemeBackdropKind.Scene)
        }
    }
}

// The pulse

/** The one scale every pulse is coloured on (iOS `ThemePulse`): the resting pulse, zone 3 and zone 5. */
@Immutable
data class ThemePulse(val calm: ForgeColor? = null, val hot: ForgeColor? = null, val peak: ForgeColor? = null) {
    /** The scale's six steps, level 0 to 5; null without all three colours. */
    val levels: List<ForgeColor>? get() {
        val a = calm ?: return null; val b = hot ?: return null; val c = peak ?: return null
        return listOf(a, mix(a, b, 1.0 / 3), mix(a, b, 2.0 / 3), b, mix(b, c, 0.5), c)
    }

    companion object {
        val STANDARD = ThemePulse()
        val activeLevels: List<ForgeColor>? get() = activeTheme()?.pulse?.levels

        private fun mix(a: ForgeColor, b: ForgeColor, share: Double) = ForgeColor(mix(a.light, b.light, share), mix(a.dark, b.dark, share))
        private fun mix(a: Long, b: Long, share: Double): Long = listOf(16, 8, 0).fold(0xFFL) { out, shift ->
            val x = (a shr shift and 0xFF).toDouble(); val y = (b shr shift and 0xFF).toDouble()
            (out shl 8) or Math.round(x + (y - x) * share)
        }
    }
}

/** The five training zones: the theme's pulse scale, else the app's own (iOS `StrandPalette.zone1` to `zone5`). */
object ThemeZones {
    fun of(zone: Int): ForgeColor = ThemePulse.activeLevels?.get(zone.coerceIn(1, 5)) ?: with(ForgeTokens.StrandPalette) {
        listOf(zone1, zone2, zone3, zone4, zone5)[zone.coerceIn(1, 5) - 1]
    }
}

/** The parts of a day's energy, the theme's or the app's own fire tones (iOS `ThemeBurn`). */
@Immutable
data class ThemeBurn(
    val resting: ForgeColor? = null, val everyday: ForgeColor? = null, val active: ForgeColor? = null,
    val movement: ForgeColor? = null, val training: ForgeColor? = null,
) {
    companion object {
        val STANDARD = ThemeBurn()
        private val own get() = activeTheme()?.burn ?: STANDARD
        val resting: ForgeColor get() = own.resting ?: ForgeTokens.StrandPalette.forgeEnergyResting
        val everyday: ForgeColor get() = own.everyday ?: ForgeTokens.StrandPalette.forgeEnergyEveryday
        val active: ForgeColor get() = own.active ?: ForgeTokens.StrandPalette.forgeEnergyActive
        val movement: ForgeColor get() = own.movement ?: ForgeTokens.StrandPalette.forgeEnergyMovement
        val training: ForgeColor get() = own.training ?: ForgeTokens.StrandPalette.forgeEnergyTraining
    }
}

/** Body age, the theme's colours or the app's own (iOS `ThemeAge`). */
@Immutable
data class ThemeAge(val young: ForgeColor? = null, val youngDeep: ForgeColor? = null, val old: ForgeColor? = null) {
    companion object {
        val STANDARD = ThemeAge()
        private val own get() = activeTheme()?.age ?: STANDARD
        val young: ForgeColor get() = own.young ?: ForgeTokens.StrandPalette.agelessYoung
        val youngDeep: ForgeColor get() = own.youngDeep ?: ForgeTokens.StrandPalette.agelessYoungDeep
        val old: ForgeColor get() = own.old ?: ForgeTokens.StrandPalette.agelessOld
    }
}

/** Food and its three macronutrients, the theme's colours or the app's own (iOS `ThemeIntake`). */
@Immutable
data class ThemeIntake(val food: ForgeColor? = null, val protein: ForgeColor? = null, val carbs: ForgeColor? = null, val fat: ForgeColor? = null) {
    companion object {
        val STANDARD = ThemeIntake()
        private val own get() = activeTheme()?.intake ?: STANDARD
        val food: ForgeColor get() = own.food ?: FoodInk.food
        val protein: ForgeColor get() = own.protein ?: FoodInk.protein
        val carbs: ForgeColor get() = own.carbs ?: FoodInk.carbs
        val fat: ForgeColor get() = own.fat ?: FoodInk.fat
    }
}

// The day page's line

/** The material the day page's line is drawn in (iOS `ThemeTrailStyle`). */
enum class ThemeTrailStyle(override val raw: String) : ThemeRaw {
    LINE("line"),
    /** Glowing ember, wide and bright where the pulse was high. */
    EMBER("ember"),
    /** Fine strands of light that open with the pulse. */
    THREAD("thread"),
    /** Short strokes across, longer with the pulse. */
    STROKES("strokes"),
}

/** The line of the day page, the wearer's pulse from top to bottom (iOS `ThemeTrail`). */
@Immutable
data class ThemeTrail(
    val style: ThemeTrailStyle = ThemeDefaults.TRAIL_STYLE, val width: Float = ThemeDefaults.TRAIL_WIDTH,
    val glow: Float = ThemeDefaults.TRAIL_GLOW, val asleep: ForgeColor? = null,
) {
    companion object {
        val STANDARD = ThemeTrail()
        val active: ThemeTrail get() = activeTheme()?.trail ?: STANDARD
    }
}

// Corner steps

/**
 * The four named corners new code draws with (iOS `ThemeCorner`); the fourteen older radii stay for the screens that
 * name them. A theme file may write these four alone (`radii.small`, `Themes/SCHEMA.md`).
 */
enum class ThemeCorner { SMALL, CONTROL, CARD, SHEET }

operator fun ThemeRadii.get(corner: ThemeCorner): Float = when (corner) {
    ThemeCorner.SMALL -> s
    ThemeCorner.CONTROL -> control
    ThemeCorner.CARD -> card
    ThemeCorner.SHEET -> sheet
}
