package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.noop.core.ChartFigure
import com.noop.core.CoreCharts
import com.noop.core.StudioText
import com.noop.ui.vitalReadingDateLabel
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.max
import kotlin.math.min

// Analysis migration required: no.

/** How a chart of days is drawn and written: its scale, its marks and the words of a value. */
internal data class DaysLook(val low: Double, val high: Double, val ticks: List<Double>, val bars: Boolean = false,
                             /** On the axis and at the newest reading; short. */
                             val axis: (Double) -> String,
                             /** Read out, with the unit. */
                             val said: (Double) -> String, val figure: ChartFigure = ChartFigure.Number(),
                             /** The value [figure] is spoken from, where it is not the drawn one. */
                             val spoken: (Double) -> Double = { it },
                             /** The line's colour by level, as shares of the scale from low to high; null keeps the one tint. */
                             val stops: List<Pair<Float, Color>>? = null)

private const val DAY_S = 86_400.0

/**
 * A stretch of days with its readings and silences, ready to draw and to read. Past four months [weekly] draws one mean
 * per week, since single nights over a year only make noise. [spacing] is the readings' own distance in days.
 */
internal class DaysCurve(points: List<Pair<String, Double>>, window: CoreCharts.Window, kind: CoreCharts.Kind,
                         weekly: Boolean = false, spacing: Int? = null) {
    private val dated = points.mapNotNull { (day, v) -> if (v.isFinite()) epoch(day)?.let { it to v } else null }.sortedBy { it.first }
    val first: Long = window.from?.let(::epoch) ?: dated.firstOrNull()?.first ?: 0
    val last: Long = max(window.to?.let(::epoch) ?: dated.lastOrNull()?.first ?: 0, first)
    val isWeekly: Boolean = weekly && last - first >= WEEKLY_FROM
    val shown: List<Pair<Long, Double>> = dated.filter { it.first in first..last }.let { days ->
        // Weeks from Monday, each mean in the middle of its week (day 0 of the count was a Thursday).
        if (!isWeekly) days else days.groupBy { Math.floorDiv(it.first + 3, 7L) }.toSortedMap()
            .map { (week, of) -> week * 7 to of.sumOf { it.second } / of.size }
    }
    /** How many days one mark stands for. */
    val width: Int = if (isWeekly) 7 else spacing ?: 1
    val gaps: List<ChartGapMark> = CoreCharts.gaps(kind, shown.map { it.first * DAY_S.toLong() }, if (shown.isEmpty()) null else first * DAY_S.toLong(),
                                                   last * DAY_S.toLong(), (width * DAY_S).toLong().takeIf { width > 1 }).map { it.mark() }
    val spots: List<ChartSpot> = ForgeChartReadingMath.spots(shown.map { it.first * DAY_S to it.second }, gaps)
    val stretches: List<Int> = ForgeChartReadingMath.stretches(shown.map { it.first * DAY_S }, gaps)
    val count: Int get() = (last - first + 1).toInt()
    val rest: Int? = spots.indexOfLast { it.point != null }.takeIf { it >= 0 }

    fun day(spot: ChartSpot): Double = spot.at / DAY_S - first

    fun reading(i: Int, said: (Double) -> String): ChartReading? = spots.getOrNull(i)?.let { spot ->
        val day = LocalDate.ofEpochDay(Math.floorDiv(spot.at.toLong(), DAY_S.toLong()))
        val moment = if (isWeekly) StudioText.t("Week of %@", vitalReadingDateLabel(day.minusDays(3).toString())) else vitalReadingDateLabel(day.toString())
        ChartReading(spot.value?.let(said).orEmpty(), moment, spot.note)
    }

    companion object {
        private const val WEEKLY_FROM = 120
        fun epoch(day: String): Long? = runCatching { LocalDate.parse(day).toEpochDay() }.getOrNull()
        fun key(epoch: Long): String = LocalDate.ofEpochDay(epoch).toString()
    }
}

@Composable
internal fun rememberDaysCurve(points: List<Pair<String, Double>>, window: CoreCharts.Window, kind: CoreCharts.Kind,
                               weekly: Boolean = false, spacing: Int? = null): DaysCurve =
    remember(points, window, kind, weekly, spacing) { DaysCurve(points, window, kind, weekly, spacing) }

/**
 * One chart of days: every day has its place whether it has a value or not, a short silence is dashed, a longer one
 * stays empty. Held, it is read; [reader] is the page's own where its headline is the readout, else the figure stands
 * above the chart. [bands] is a range per day behind the marks, [usual] one dashed level.
 */
@Composable
internal fun ForgeDaysChart(curve: DaysCurve, look: DaysLook, tint: Color, title: String, height: Dp, modifier: Modifier = Modifier,
                            reader: ForgeChartReader? = null, bands: Map<String, ClosedFloatingPointRange<Double>> = emptyMap(),
                            usual: Double? = null) {
    val colors = Forge.colors
    val measurer = rememberTextMeasurer()
    val own = rememberChartReader(curve)
    val read = reader ?: own
    val caption = Forge.type.caption
    val axisStyle = caption.copy(color = colors.textTertiary)
    val dayStyle = caption.copy(color = colors.textSecondary)
    val rightToLeft = LocalLayoutDirection.current == LayoutDirection.Rtl
    val locale = Locale.getDefault()
    val labels = remember(curve, locale) { dayLabels(curve, locale) }
    val span = (look.high - look.low).takeIf { it > 0 } ?: 1.0
    // What the scale at the trailing edge and the days under the plot take, by the font in use.
    val axisWidth = remember(look, axisStyle) { look.ticks.maxOfOrNull { measurer.measure(look.axis(it), axisStyle, maxLines = 1).size.width } ?: 0 } + 8
    val labelHeight = remember(dayStyle) { measurer.measure("0", dayStyle).size.height } + 6
    fun slot(width: Float) = (width - axisWidth) / curve.count
    Column(modifier) {
        if (reader == null) ForgeChartReadout(own, curve.rest) { curve.reading(it, look.said) }
        Canvas(Modifier.fillMaxWidth().height(height)
            .forgeChartReading(read, curve.spots.size) { at, size ->
                val x = if (rightToLeft) size.width - axisWidth - at.x else at.x
                ForgeChartReadingMath.spot((curve.first + x / slot(size.width.toFloat()) - 0.5) * DAY_S, curve.spots)
            }
            .forgeChartMark(read) { i ->
                curve.spots.getOrNull(i)?.let { spot ->
                    val x = ((curve.day(spot) + 0.5) * slot(size.width)).toFloat()
                    val plot = size.height - labelHeight
                    ChartMark(if (rightToLeft) size.width - axisWidth - x else x,
                              spot.value?.let { ((1 - (it.coerceIn(look.low, look.high) - look.low) / span) * plot).toFloat() }, tint)
                }
            }
            .forgeChartSteps(read, curve.spots.size) { curve.reading(it, look.said) }
            .spokenChart(title, curve.shown.map { look.spoken(it.second) }, look.figure)) {
            val plotW = size.width - axisWidth
            val plotH = size.height - labelHeight
            val w = slot(size.width)
            // Time runs with the reading direction; the scale stays at the trailing edge of the picture.
            fun x(day: Double): Float = ((day + 0.5) * w).toFloat().let { if (rightToLeft) plotW - it else it }
            fun y(v: Double): Float = ((1 - (v.coerceIn(look.low, look.high) - look.low) / span) * plotH).toFloat()
            for (tick in look.ticks) {
                forgeGridLine(colors.divider, y(tick), right = plotW)
                val laid = measurer.measure(look.axis(tick), axisStyle, maxLines = 1)
                drawText(laid, topLeft = Offset(size.width - laid.size.width, (y(tick) - laid.size.height / 2f).coerceIn(0f, max(0f, plotH - laid.size.height))))
            }
            for ((day, band) in bands) {
                val at = DaysCurve.epoch(day)?.takeIf { it in curve.first..curve.last } ?: continue
                drawRect(tint.copy(alpha = ForgeChart.RANGE), Offset(x((at - curve.first).toDouble()) - w / 2, y(band.endInclusive)),
                         Size(w, y(band.start) - y(band.endInclusive)))
            }
            val at = curve.shown.map { (day, v) -> Offset(x((day - curve.first).toDouble()), y(v)) }
            if (look.bars) {
                val width = max(w * curve.width * 0.62f, 1f)
                val radius = min(ForgeChart.barRadius(4.dp).toPx(), width / 2)
                at.forEachIndexed { i, p ->
                    drawRoundRect(tint.copy(alpha = if (i == at.lastIndex) 1f else ForgeChart.PAST), Offset(p.x - width / 2, p.y),
                                  Size(width, plotH - p.y), CornerRadius(radius, radius))
                }
            } else {
                val ramp = look.stops?.let { stops -> Brush.verticalGradient(*stops.map { (share, c) -> (1 - share) to c }.reversed().toTypedArray(), startY = 0f, endY = plotH) }
                var from = 0
                while (from < at.size) {
                    var to = from
                    while (to + 1 < at.size && curve.stretches[to + 1] == curve.stretches[from]) to++
                    val run = at.subList(from, to + 1).let { if (rightToLeft) it.reversed() else it }
                    if (ramp == null) forgeTrendLine(run, tint, colors.surface, floor = plotH, end = false)
                    else if (run.size > 1) drawPath(monotonePath(run), ramp, style = Stroke(ForgeChart.line.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                    else drawCircle(ramp, 2.dp.toPx(), run[0])
                    from = to + 1
                }
                for (gap in curve.gaps) if (gap.isEstimated) {
                    val a = curve.shown.indexOfLast { it.first * DAY_S <= gap.from }
                    val b = curve.shown.indexOfFirst { it.first * DAY_S >= gap.to }
                    if (a >= 0 && b > a) drawPath(Path().apply { moveTo(at[a].x, at[a].y); lineTo(at[b].x, at[b].y) }, tint.copy(alpha = 0.7f),
                                                  style = with(ForgeChart) { estimated() })
                }
                at.lastOrNull()?.let { forgeEndPoint(it, tint, colors.surface) }
            }
            usual?.takeIf { it in look.low..look.high }?.let {
                drawLine(tint.copy(alpha = 0.6f), Offset(0f, y(it)), Offset(plotW, y(it)), 1.dp.toPx(),
                         pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
            }
            for ((day, text) in labels) {
                val laid = measurer.measure(text, dayStyle, maxLines = 1)
                drawText(laid, topLeft = Offset((x(day.toDouble()) - laid.size.width / 2f).coerceIn(0f, max(0f, plotW - laid.size.width)), plotH + 4))
            }
        }
    }
}

/** Under the plot: each weekday up to two weeks, else about four dates, or months over a long stretch. */
private fun dayLabels(curve: DaysCurve, locale: Locale): List<Pair<Long, String>> {
    fun date(i: Long) = LocalDate.ofEpochDay(curve.first + i)
    val last = curve.last - curve.first
    if (last < 14) return (0..last).map { it to date(it).dayOfWeek.getDisplayName(TextStyle.NARROW, locale) }
    val format = DateTimeFormatter.ofPattern(if (last > 150) "MMM yy" else "d MMM", locale)
    val step = if (last < 28) 7 else (last / 3).coerceAtLeast(1)
    return (0..last step step).map { it to date(it).format(format) }
}

/**
 * The part of a metric page every chart of days shares: the span, the arrows, the swipe, the chart and its large view.
 * [points] is all there is, oldest first; the page's [state] says what is shown.
 */
@Composable
internal fun ForgeDaysTrend(points: List<Pair<String, Double>>, state: MetricSpanState, kind: CoreCharts.Kind, look: DaysLook, tint: Color,
                            title: String, height: Dp = 180.dp, reader: ForgeChartReader? = null, curve: DaysCurve? = null,
                            bands: Map<String, ClosedFloatingPointRange<Double>> = emptyMap(), usual: Double? = null, weekly: Boolean = false,
                            footer: @Composable ColumnScope.() -> Unit = {}) {
    val window = rememberMetricWindow(state, points)
    val drawn = curve ?: rememberDaysCurve(points, window, kind, weekly)
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        MetricSpanSwitch(state.span) { state.choose(it) }
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(Modifier.metricTurns(state.back, window.hasEarlier) { state.back = it }, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                MetricTimeBar(window, state.back, { state.back = it }) {
                    if (drawn.last - drawn.first >= 6 && drawn.shown.size > 1) LargeChartButton(title, drawn.first..drawn.last, 6L) { room, looked ->
                        val part = CoreCharts.Window(DaysCurve.key(looked.first), DaysCurve.key(looked.last), false)
                        ForgeDaysChart(rememberDaysCurve(points, part, kind, weekly), look, tint, title, room, bands = bands, usual = usual)
                    }
                }
                if (drawn.shown.isEmpty()) Text(StudioText.t("No data"), style = Forge.type.body, color = Forge.colors.textSecondary)
                else ForgeDaysChart(drawn, look, tint, title, height, reader = reader, bands = bands, usual = usual)
                footer()
            }
        }
    }
}

/** Round ends and four marks around [values], for a value without a fixed scale. */
internal fun daysScale(values: List<Double>): Triple<Double, Double, List<Double>> {
    val lo = values.minOrNull() ?: return Triple(0.0, 1.0, listOf(0.0, 1.0))
    val hi = values.max()
    val raw = ((hi - lo).takeIf { it > 0 } ?: max(kotlin.math.abs(hi) * 0.1, 1.0)) / 3
    val power = Math.pow(10.0, kotlin.math.floor(kotlin.math.log10(raw)))
    val step = listOf(1.0, 2.0, 5.0, 10.0).map { it * power }.first { it >= raw }
    val from = kotlin.math.floor(lo / step) * step
    val to = max(kotlin.math.ceil(hi / step) * step, from + step)
    return Triple(from, to, generateSequence(from) { it + step }.takeWhile { it <= to + step / 1000 }.toList())
}
