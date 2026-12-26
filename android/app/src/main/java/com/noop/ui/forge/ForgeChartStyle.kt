package com.noop.ui.forge

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.dp
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow

/**
 * The one look every chart in the new design has (iOS `ChartLook`): a 2.5 dp line that grows from light to full over
 * time and never overshoots a reading, one dot on the newest value, hairline grid lines, and bars whose past days stand
 * in a quieter step of the same tone.
 */
internal object ForgeChart {
    val line = 2.5.dp
    val grid = 0.5.dp
    /** The newest reading's dot, across. */
    val end = 8.dp
    /** A past day beside today, in the same tone. */
    const val PAST = 0.4f
    /** The wearer's usual range behind a line, and the same fill in its legend. */
    const val RANGE = 0.16f
    private const val OLDEST = 0.45f

    fun line(tint: Color, from: Float, to: Float): Brush =
        Brush.horizontalGradient(listOf(tint.copy(alpha = tint.alpha * OLDEST), tint), startX = from, endX = maxOf(to, from + 1f))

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
    drawLine(color, Offset(left, y), Offset(right, y), ForgeChart.grid.toPx())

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
        drawPath(line, ForgeChart.line(tint, points.first().x, last.x),
                 style = Stroke(ForgeChart.line.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
    if (end || points.size == 1) forgeEndPoint(last, tint, ground)
}

/** The newest reading: one dot with a rim in the card's own ground, so it stands off the line. */
internal fun DrawScope.forgeEndPoint(at: Offset, tint: Color, ground: Color) {
    drawCircle(ground, ForgeChart.end.toPx() / 2 + 1.5.dp.toPx(), at)
    drawCircle(tint, ForgeChart.end.toPx() / 2, at)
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
