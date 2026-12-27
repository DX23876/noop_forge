package com.noop.ui.forge

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow

/**
 * The one look every chart in the new design has (iOS `ChartLook`): a line that grows from light to full over time and
 * never overshoots a reading, one dot on the newest value, hairline grid lines, and bars whose past days stand in a
 * quieter step of the same tone. The active theme's `charts` group ([ThemeCharts]) sets the measures; by default a
 * 2.5 dp line in the data colour.
 */
internal object ForgeChart {
    private val look: ThemeCharts get() = ThemeCharts.active

    val line: Dp get() = look.lineWidth.dp
    val grid: Dp get() = look.gridWidth.dp
    /** A reading picked out by hand, across; the same under every theme. */
    val dot = 8.dp
    /**
     * The newest reading's dot, across. Under a theme without the dot it is as wide as the line, so the line simply ends
     * there and a single reading still shows.
     */
    val end: Dp get() = if (look.endPoint) dot else line
    val drawsEnd: Boolean get() = look.endPoint
    /** A past day beside today, in the same tone. */
    val PAST: Float get() = look.pastOpacity
    /** The wearer's usual range behind a line, and the same fill in its legend. */
    val RANGE: Float get() = look.rangeOpacity
    private const val OLDEST = 0.45f

    /** A bar's corners: the theme's, or the chart's [own]. */
    fun barRadius(own: Dp): Dp = look.barRadius?.dp ?: own

    /**
     * An estimated stretch beside a measured one, [width] wide: broken into dashes or dots, so the difference shows
     * without colour. A bar is outlined with it instead of filled.
     */
    fun DrawScope.estimated(width: Dp = line): Stroke {
        val w = width.toPx()
        // Round ends add half the width on either side of every dash.
        val dash = if (look.estimated == ThemeEstimateMark.DOTTED) floatArrayOf(0.01f, w * 2f) else floatArrayOf(w * 2f, w * 2.4f)
        return Stroke(w, cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = PathEffect.dashPathEffect(dash))
    }

    /** The main line from [from] to [to]: [tint], or on [ground] the main text colour under a theme with neutral lines. */
    fun line(tint: Color, from: Float, to: Float, ground: Color): Brush {
        val ink = if (look.line == ThemeLineInk.NEUTRAL) textOn(ground) else tint
        return Brush.horizontalGradient(listOf(ink.copy(alpha = ink.alpha * OLDEST), ink), startX = from, endX = maxOf(to, from + 1f))
    }

    /** The theme's main text colour in the appearance [ground] belongs to. */
    private fun textOn(ground: Color): Color =
        ForgeColorProfile.current.theme.colors.primaryText.let { Color(if (ground.luminance() < 0.5f) it.dark else it.light) }  // theme-ok: the theme's own text colour

    /** One of the five steps of a calendar's single tone, 0 the quietest day and 4 the fullest. */
    fun step(tone: Color, step: Int): Color = tone.copy(alpha = tone.alpha * (0.28f + 0.18f * step.coerceIn(0, 4)))

    /** Round values for an axis over [low]..[high]: at most four of them. */
    fun ticks(low: Double, high: Double): List<Double> {
        val span = high - low
        if (span <= 0) return listOf(low)
        val base = 10.0.pow(floor(log10(span / 3)))
        val step = listOf(1.0, 2.0, 2.5, 5.0, 10.0, 20.0).map { it * base }.first { floor(high / it) - kotlin.math.ceil(low / it) < 4 }
        return generateSequence(kotlin.math.ceil(low / step) * step) { it + step }.takeWhile { it <= high + step * 1e-6 }.toList()
    }
}

internal fun DrawScope.forgeGridLine(color: Color, y: Float, left: Float = 0f, right: Float = size.width) =
    ForgeChart.grid.toPx().let { if (it > 0f) drawLine(color, Offset(left, y), Offset(right, y), it) }

/** The line with its soft floor and the newest reading's dot. [floor] is where the fill ends, null draws none. */
internal fun DrawScope.forgeTrendLine(points: List<Offset>, tint: Color, ground: Color, floor: Float? = size.height,
                                      end: Boolean = true) {
    val last = points.lastOrNull() ?: return
    if (points.size > 1) {
        val line = monotonePath(points)
        if (floor != null) {
            val fill = Path().apply { addPath(line); lineTo(last.x, floor); lineTo(points.first().x, floor); close() }
            drawPath(fill, Brush.verticalGradient(listOf(tint.copy(alpha = tint.alpha * 0.18f), tint.copy(alpha = 0f)), endY = floor))
        }
        drawPath(line, ForgeChart.line(tint, points.first().x, last.x, ground),
                 style = Stroke(ForgeChart.line.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
    if (end || points.size == 1) forgeEndPoint(last, tint, ground)
}

/** The short silences of a line in dashes, as iOS's `TrendChart.bridges`: from the reading before each to the one after it. */
internal fun DrawScope.forgeEstimated(gaps: List<ChartGapMark>, times: List<Double>, at: List<Offset>, tint: Color, width: Dp = ForgeChart.line) {
    for (gap in gaps) if (gap.isEstimated) {
        val a = times.indexOfLast { it <= gap.from }
        val b = times.indexOfFirst { it >= gap.to }
        if (a >= 0 && b > a) drawPath(Path().apply { moveTo(at[a].x, at[a].y); lineTo(at[b].x, at[b].y) }, tint.copy(alpha = tint.alpha * 0.7f),
                                      style = with(ForgeChart) { estimated(width) })
    }
}

/** The newest reading: one dot with a rim in the card's own ground, so it stands off the line. */
internal fun DrawScope.forgeEndPoint(at: Offset, tint: Color, ground: Color) {
    if (ForgeChart.drawsEnd) forgeDot(at, tint, ground) else drawCircle(tint, ForgeChart.end.toPx() / 2, at)
}

/** A reading picked out by hand: the same dot, drawn under every theme. */
internal fun DrawScope.forgeDot(at: Offset, tint: Color, ground: Color) {
    drawCircle(ground, ForgeChart.dot.toPx() / 2 + 1.5.dp.toPx(), at)
    drawCircle(tint, ForgeChart.dot.toPx() / 2, at)
}

/** The newest reading's figure at its dot, on the side the line does not come from and always inside the plot. */
internal fun DrawScope.forgeEndValue(measurer: TextMeasurer, text: String, style: TextStyle, points: List<Offset>) {
    val at = points.lastOrNull() ?: return
    val laid = measurer.measure(text, style, maxLines = 1)
    val gap = ForgeChart.end.toPx()
    val above = at.y - gap - laid.size.height
    val below = at.y + gap
    val before = points.getOrNull(points.size - 2)?.y ?: at.y
    val top = when {
        before < at.y && below + laid.size.height <= size.height -> below
        above >= 0f -> above
        else -> below
    }.coerceIn(0f, maxOf(0f, size.height - laid.size.height))
    drawText(laid, topLeft = Offset((at.x - laid.size.width + ForgeChart.end.toPx() / 2)
                                        .coerceIn(0f, maxOf(0f, size.width - laid.size.width)), top))
}
