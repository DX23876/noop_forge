package com.noop.widget

import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.layout.Alignment
import androidx.glance.layout.Row
import androidx.glance.layout.padding
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.noop.ui.forge.FigureRun
import com.noop.ui.forge.ThemeTypography
import com.noop.ui.forge.figureRuns
import com.noop.ui.forge.figureWeight

/** A widget's inner margin: 16 dp, 12 on the smallest size a launcher offers, where every line counts. */
internal fun widgetPadding(size: DpSize): Dp = if (min(size.width, size.height) < 140.dp) 12.dp else 16.dp

/** The main figure's size: 30 sp in a small widget, 34 in a wide one, 26 where a widget is lower than 140 dp. */
internal fun widgetFigureSp(size: DpSize): Float =
    if (size.height < 140.dp) 26f else if (size.width >= 250.dp) 34f else 30f

/** [largest], or the size at which [parts] still stand on one line of [widthDp] in the wearer's own text size. */
internal fun fittedSp(parts: List<FigureRun>, widthDp: Float, largest: Float, fontScale: Float = 1f): Float {
    val ems = parts.sumOf { p ->
        p.text.sumOf { c -> if (c.isDigit()) 0.58 else if (c in " .,:") 0.28 else 0.62 } * (if (p.isUnit) 0.5 else 1.0)
    }
    return (widthDp / (ems * fontScale)).toFloat().coerceIn(minOf(16f, largest), largest)
}

/** The theme's figure weight at [size], as near as a launcher's text can draw it: Glance knows three weights. */
internal fun WidgetPalette.figureWeight(size: Float): FontWeight {
    val step = (theme.typography ?: ThemeTypography.STANDARD).figureWeightStep
    val value = figureWeight(theme.fonts.figure, size, step).value
    return if (value >= 600) FontWeight.Bold else if (value >= 500) FontWeight.Medium else FontWeight.Normal
}

/**
 * A widget's figure as the app writes it: the number in the theme's weight, its unit at half the size in grey, and never
 * wider than [widthDp]. TalkBack reads [spoken] once instead of the parts one by one.
 */
@Composable
internal fun WidgetFigure(text: String, size: Float, widthDp: Float, palette: WidgetPalette,
                          color: ColorProvider = ColorProvider(palette.text),
                          unit: String? = null, spoken: String? = null, modifier: GlanceModifier = GlanceModifier) {
    val whole = if (unit.isNullOrEmpty()) text else "$text $unit"
    val parts = figureRuns(text) + listOfNotNull(unit?.takeIf { it.isNotEmpty() }?.let { FigureRun(" $it", true) })
    val sp = fittedSp(parts, widthDp, size, LocalContext.current.resources.configuration.fontScale)
    Row(modifier.semantics { contentDescription = spoken ?: whole }, verticalAlignment = Alignment.Bottom) {
        parts.forEach { p ->
            val own = if (p.isUnit) maxOf(11f, sp / 2) else sp
            Text(p.text, maxLines = 1,
                 // A smaller text's line box ends lower than the figure's baseline: lifted by the difference.
                 modifier = if (p.isUnit) GlanceModifier.padding(bottom = (sp * 0.1f).dp) else GlanceModifier,
                 style = TextStyle(color = if (p.isUnit) ColorProvider(palette.secondary) else color, fontSize = own.sp,
                                   fontWeight = if (p.isUnit) FontWeight.Normal else palette.figureWeight(sp)))
        }
    }
}
