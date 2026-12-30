package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// Fork (DX23876): the theme's shell and chrome tokens on the Forge screens, as iOS draws them (`ForgePageGlow`,
// `ForgeTabBarFade`, `ForgeSheetBackdrop`, `ThemeArea`, `themedSectionLabel`, `ForgeFont.headerTitle` and `unit`).
// Every helper takes the call site's own value and keeps it under a theme that leaves the token at its default, so the
// themes without them draw exactly as before.

/** The tab a page belongs to, set by the shell, so a pushed page's glow takes its tab's colour (iOS `\.forgeTab`). */
val LocalForgeTab = staticCompositionLocalOf { ForgeTab.Today }

/** How strong the glow is behind a sheet: a faint version of the page's (iOS `ForgePageGlow.sheetStrength`). */
internal const val SHEET_GLOW_STRENGTH = 0.5f

/** The glow's colour on [tab]: the tab's own when the theme sets one, else the glow's. */
private fun ThemePageGlow.colorFor(tab: ForgeTab): ForgeColor = when (tab.area) {
    ForgeTab.Today -> tabs.today
    ForgeTab.Training -> tabs.training
    ForgeTab.Sleep -> tabs.sleep
    ForgeTab.Health -> tabs.health
    ForgeTab.Nutrition -> tabs.nutrition
    else -> null
} ?: color

/**
 * Draws [glow] from the top edge of this scope: an elliptical wash of the tab's colour at the glow's opacity, fading
 * out by an eased mask exactly at [height], so it never ends in a line. The caller composites offscreen (the mask
 * cuts this layer only).
 */
private fun DrawScope.drawPageGlow(glow: ThemePageGlow, tab: ForgeTab, dark: Boolean, height: Float, strength: Float) {
    val w = size.width
    if (w <= 0f || height <= 0f) return
    val pair = glow.colorFor(tab)
    val tone = Color(if (dark) pair.dark else pair.light)
    val top = glow.opacity * strength * tone.alpha
    val center = Offset(w / 2f, 0f)
    // iOS's ellipse: 0.8 of the width across, the glow's height down; a circle of that height stretched sideways.
    val sx = (0.8f * w) / height
    val brush = Brush.radialGradient(
        0f to tone.copy(alpha = top), 0.5f to tone.copy(alpha = top * 0.6f), 1f to tone.copy(alpha = top * 0.25f),
        center = center, radius = height)
    scale(scaleX = sx, scaleY = 1f, pivot = center) {
        val half = (w / 2f) / sx + 1f
        drawRect(brush, topLeft = Offset(w / 2f - half, 0f), size = Size(2f * half, height))
    }
    drawRect(Brush.verticalGradient(
        0f to Color.Black, 0.25f to Color.Black.copy(alpha = 0.84f), 0.5f to Color.Black.copy(alpha = 0.5f),  // theme-ok: mask
        0.75f to Color.Black.copy(alpha = 0.16f), 1f to Color.Transparent, startY = 0f, endY = height),  // theme-ok: mask
        size = Size(w, height), blendMode = BlendMode.DstIn)
}

/**
 * The theme's glow at the top of a page (iOS `ForgePageGlow`): nothing under a theme without one, or in the shipped
 * design. [strength] is 1 on a page and [SHEET_GLOW_STRENGTH] behind a sheet.
 */
@Composable
internal fun ForgePageGlow(modifier: Modifier = Modifier, tab: ForgeTab = LocalForgeTab.current, strength: Float = 1f) {
    val glow = ForgeMetrics.pageGlow ?: return
    val dark = Forge.colors.dark
    val screen = LocalConfiguration.current.screenHeightDp.dp
    val height = screen * glow.height
    Canvas(modifier.fillMaxWidth().height(height).graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
        drawPageGlow(glow, tab, dark, size.height, strength)
    }
}

/** The height of Material's drag handle with its spacing. */
private val SHEET_HANDLE = 48.dp

/**
 * A sheet's backdrop glow (iOS `ForgeSheetBackdrop`): the theme's glow at half strength behind the sheet's content,
 * drawn on the sheet's own canvas. A theme without a glow, and the shipped design, draw nothing.
 */
@Composable
internal fun Modifier.forgeSheetGlow(tab: ForgeTab = LocalForgeTab.current): Modifier {
    val glow = ForgeMetrics.pageGlow ?: return this
    val dark = Forge.colors.dark
    val heightPx = with(LocalDensity.current) { (LocalConfiguration.current.screenHeightDp.dp * glow.height).toPx() }
    // From the sheet's own top edge: its content starts under the drag handle, where the glow would begin with a hard line.
    // The sheet's shape clips what lies above it.
    val handle = with(LocalDensity.current) { SHEET_HANDLE.toPx() }
    return this.drawBehind {
        drawContext.canvas.saveLayer(Rect(0f, -handle, size.width, heightPx - handle), Paint())
        translate(top = -handle) { drawPageGlow(glow, tab, dark, heightPx, SHEET_GLOW_STRENGTH) }
        drawContext.canvas.restore()
    }
}

/**
 * A tab's page fading into its canvas just above the floating tab bar (iOS `ForgeTabBarFade`): only under a theme that
 * asks for it (`ThemeTabBar.contentFade`, Lumen). The canvas then fills the bar's own strip, [barHeight] above the
 * navigation bar. Nothing is drawn, and nothing takes touches, under every other theme. Without [fades] only the bar's
 * strip is filled: a page that holds a bar of its own right above it (the coach's writing line) kept that bar half dark.
 */
@Composable
internal fun ForgeTabBarFade(barHeight: Dp, modifier: Modifier = Modifier, fades: Boolean = true) {
    val fade = ForgeMetrics.tabBarContentFade
    if (fade <= 0.dp) return
    val canvas = Forge.colors.canvas
    Column(modifier.fillMaxWidth()) {
        if (fades) Box(Modifier.fillMaxWidth().height(fade).background(Brush.verticalGradient(
            0f to canvas.copy(alpha = 0f), 0.45f to canvas.copy(alpha = canvas.alpha * 0.55f),
            0.8f to canvas.copy(alpha = canvas.alpha * 0.9f), 1f to canvas)))
        Box(Modifier.fillMaxWidth().background(canvas).navigationBarsPadding().height(barHeight))
    }
}

/** A screen area a theme may recolour (iOS `ThemeArea`); meaning colours (zones, stages, macros, phases) are not here. */
enum class ForgeArea {
    WEIGHT, TRAINING, NUTRITION, STRESS, ENERGY, INSIGHTS, CYCLE, HEALTH;

    internal fun of(areas: ThemeAreas?): ThemeAreaColor? = when (this) {
        WEIGHT -> areas?.weight
        TRAINING -> areas?.training
        NUTRITION -> areas?.nutrition
        STRESS -> areas?.stress
        ENERGY -> areas?.energy
        INSIGHTS -> areas?.insights
        CYCLE -> areas?.cycle
        HEALTH -> areas?.health
    }

    private val own: ThemeAreaColor? get() = of(ForgeMetrics.palette?.areas)

    /** The area's fill (buttons, rings, badges, symbols): the theme's, else [or], the call site's colour. */
    @Composable fun accent(or: Color): Color = own?.accent?.resolve() ?: or

    /** Words and small marks on a card: the theme's ink, else its accent, else [or]. */
    @Composable fun ink(or: Color): Color = (own?.ink ?: own?.accent)?.resolve() ?: or

    /** Text on the area's fill: the theme's, else [or]. */
    @Composable fun onAccent(or: Color): Color = own?.on?.resolve() ?: or
}

/** A warning's chrome (an off-range chip, a caution mark): the theme's `palette.status.warning`, else [or]. */
@Composable
internal fun forgeWarning(or: Color): Color = ForgeMetrics.palette?.status?.warning?.resolve() ?: or

/** The positive status mark (done, in sync, better): the theme's `palette.status.good`, else the chart style's green
 *  (iOS `StrandPalette.statusPositive`). */
@Composable
internal fun forgePositive(): Color = ForgeMetrics.palette?.status?.good?.resolve() ?: ForgeTokens.StrandPalette.statusPositive.resolve()

/** An alert's chrome (a concern mark, the new-items dot): the theme's `palette.status.alert`, else [or]. */
@Composable
internal fun forgeAlert(or: Color): Color = ForgeMetrics.palette?.status?.alert?.resolve() ?: or

/**
 * Training Load's strength lane: the theme's Effort line when it carries a data palette, else [or] (iOS
 * `StrandPalette.strengthLane`).
 */
@Composable
internal fun forgeStrengthLane(or: Color): Color = ForgeMetrics.palette?.effortLine?.resolve() ?: or

/**
 * Training Load's cardio lane: the theme's purple measure accent when it carries a data palette, its cyan sitting too
 * close to an Effort turquoise and Charge's blue; else [or] (iOS `StrandPalette.cardioLane`).
 */
@Composable
internal fun forgeCardioLane(or: Color): Color = ForgeMetrics.palette?.metricPurple?.resolve() ?: or

/**
 * A lane's deeper or brighter tone when the theme carries a data palette (iOS `ThemePalette.activeTone`: 22 % toward
 * black, 28 % toward white), else null to keep the lane's own.
 */
@Composable
internal fun forgeLaneTone(strength: Boolean, deeper: Boolean): Color? {
    val p = ForgeMetrics.palette ?: return null
    val base = (if (strength) p.effortLine else p.metricPurple)?.resolve() ?: return null
    return if (deeper) lerp(base, Color.Black, 0.22f) else lerp(base, Color.White, 0.28f) // theme-ok: the tone mix's ends, as iOS
}

/** A shape filled with the accent or the food colour that carries no words: the theme's `palette.accentFill`, else [or]. */
@Composable
internal fun forgeAccentFill(or: Color): Color = ForgeMetrics.palette?.accentFill?.resolve() ?: or

/** The normal-range band behind a chart line: the theme's `palette.chartRange`, else [or]. */
@Composable
internal fun forgeChartRange(or: Color): Color = ForgeMetrics.palette?.chartRange?.resolve() ?: or

/** Whether a screen's main buttons are filled with the accent (`controls.buttons` `filledPill`). */
internal val forgeFilledControls: Boolean get() = ForgeMetrics.controls.buttons == ThemeButtonFill.FILLED_PILL

/**
 * How a chosen segment looks, as iOS's `ThemeSelection`: a tinted area with its words in the accent under a theme with
 * filled controls, null under every other theme, which keeps the neutral raised thumb. A segment is a state and a button
 * an action, so the two must not read alike.
 */
internal data class ForgeSelection(val fill: Color, val ink: Color)

internal val forgeSelection: ForgeSelection?
    @Composable get() = Forge.colors.accent.takeIf { ForgeDesign.preview && forgeFilledControls }
        ?.let { ForgeSelection(it.copy(alpha = 0.16f), it) }

/** Whether menu symbols are plain line symbols in the accent (`controls.icons` `plain`). */
internal val forgePlainIcons: Boolean get() = ForgeMetrics.controls.icons == ThemeIconStyle.PLAIN

/** Text colour by a schema tone name (`primary`, `secondary`, `tertiary`), on the scene or a card; null for none. */
@Composable
private fun themeToneColor(tone: String?): Color? = when (tone) {
    "primary" -> Forge.sceneInk.text
    "secondary" -> Forge.sceneInk.secondary
    "tertiary" -> Forge.sceneInk.tertiary
    else -> null
}

/** A schema text style name's size at the default text size (Apple's ladder, [ForgeDisplaySize]). */
private fun styleSize(style: String): TextUnit = when (style) {
    "largeTitle" -> ForgeDisplaySize.largeTitle
    "title" -> ForgeDisplaySize.title
    "title2" -> ForgeDisplaySize.title2
    "title3" -> ForgeDisplaySize.stat
    "headline", "body" -> ForgeDisplaySize.headline
    "callout" -> ForgeDisplaySize.callout
    "subheadline" -> ForgeDisplaySize.subheadline
    "footnote" -> ForgeDisplaySize.footnote
    "caption" -> ForgeDisplaySize.caption
    "caption2" -> ForgeDisplaySize.caption2
    else -> ForgeDisplaySize.stat
}

/** The [Forge.type] style in a font role by its schema name. */
private fun roleStyle(role: String): TextStyle {
    val t = Forge.type
    return when (role) {
        "figure" -> t.bodyNumber
        "title", "section" -> t.title2
        "headline" -> t.headline
        "body" -> t.body
        "label" -> t.overline
        "caption" -> t.caption
        else -> t.title2
    }
}

/**
 * A section header over a group of cards (iOS `Text.themedSectionLabel`): the theme's section label (case, tracking,
 * size, role and tone) when it sets one, else exactly [style] in [color], as the call site drew it. A card's own title
 * keeps its font.
 */
@Composable
internal fun ForgeSectionLabel(text: String, style: TextStyle, color: Color, modifier: Modifier = Modifier,
                               maxLines: Int = Int.MAX_VALUE) {
    val label = ForgeMetrics.sectionLabel
    if (label == ThemeSectionLabel.STANDARD) {
        Text(text, style = style, color = color, modifier = modifier, maxLines = maxLines, overflow = TextOverflow.Ellipsis)
        return
    }
    val themed = roleStyle(label.role).copy(fontSize = styleSize(label.style), letterSpacing = label.tracking.sp)
    Text(if (label.uppercase) text.uppercase(java.util.Locale.getDefault()) else text, style = themed,
         color = themeToneColor(label.tone) ?: color, modifier = modifier, maxLines = maxLines, overflow = TextOverflow.Ellipsis)
}

/**
 * A tab's title in its header row (iOS `ForgeFont.headerTitle`): the bold title it always was, in the theme's title
 * role at the role's weight when the theme sets one, grown by `typography.headerTitleScale` (Lumen 1.35).
 */
internal fun forgeHeaderTitleStyle(): TextStyle {
    val t = Forge.type.title2
    val themed = ForgeDesign.preview && ForgeColorProfile.current.theme.fonts.title != ThemeCatalog.defaultFonts.title
    val base = if (themed) t else t.copy(fontWeight = FontWeight.Bold)
    val scale = ForgeMetrics.typography.headerTitleScale
    return if (scale == 1f) base else base.copy(fontSize = base.fontSize * scale)
}

/** A schema weight name as a Compose weight, null for an unknown name. */
private fun weightOf(name: String?): FontWeight? =
    ThemeFontWeight.entries.firstOrNull { it.name.replace("_", "").equals(name?.replace("_", ""), ignoreCase = true) }
        ?.let { FontWeight(it.value) }

/**
 * A figure's unit (ms, bpm, h) beside a figure drawn at [figureSize] (iOS `ForgeFont.unit(figure:)`): half the figure
 * in every theme, or the theme's `typography.unitScale`, in the figure face at `unitWeight`, never under 11 sp.
 */
internal fun forgeUnitStyle(figureSize: TextUnit): TextStyle {
    val typo = ForgeMetrics.typography
    return Forge.type.bodyNumber.copy(fontSize = maxOf(11f, figureSize.value * (typo.unitScale ?: 0.5f)).sp,
                                      fontWeight = weightOf(typo.unitWeight) ?: FontWeight.Normal)
}

/** The unit's colour: the theme's `typography.unitTone` while it sets a unit, else [own]. */
@Composable
internal fun forgeUnitColor(own: Color): Color {
    val typo = ForgeMetrics.typography
    if (typo.unitScale == null) return own
    return themeToneColor(typo.unitTone) ?: own
}
