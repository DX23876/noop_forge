package com.noop.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.StepsDetailGranularity
import com.noop.core.CoreCharts
import com.noop.core.CoreForgeDisplay
import com.noop.core.CoreRead
import com.noop.core.StudioText
import com.noop.ui.forge.ChartGapMark
import com.noop.ui.forge.ChartReading
import com.noop.ui.forge.Forge
import com.noop.ui.forge.ForgeChart
import com.noop.ui.forge.ForgeChartReader
import com.noop.ui.forge.LargeChartButton
import com.noop.ui.forge.MetricHeadline
import com.noop.ui.forge.MetricSpanState
import com.noop.ui.forge.MetricSpanSwitch
import com.noop.ui.forge.MetricTimeBar
import com.noop.ui.forge.dayLabels
import com.noop.ui.forge.forgeGridLine
import com.noop.ui.forge.mark
import com.noop.ui.forge.metricTurns
import com.noop.ui.forge.rememberChartReader
import com.noop.ui.forge.rememberUsual
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.Locale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// Analysis migration required: no.

/** The old ranges by the span's name; the page's tiles and texts still go by them. */
internal fun vitalRangeOf(span: String): VitalDetailRange = when (span) {
    "week" -> VitalDetailRange.WEEK
    "twoWeeks" -> VitalDetailRange.TWO_WEEK
    "threeWeeks" -> VitalDetailRange.THREE_WEEK
    "quarter" -> VitalDetailRange.THREE_MONTH
    "half" -> VitalDetailRange.SIX_MONTH
    "year" -> VitalDetailRange.YEAR
    "all" -> VitalDetailRange.ALL
    else -> VitalDetailRange.MONTH
}

/** The core's name of a value (`MetricMeaningText`) by this page's. */
internal fun vitalMeaningKey(key: String): String = when (key) {
    "resp" -> "resp_rate"
    "skin" -> "skin_temp"
    "sleep" -> "sleep_total_min"
    "rest" -> "sleep_performance"
    "active_kcal" -> "energy"
    else -> key
}

/** How long a silence of this value may be and still be drawn across (core `ChartGapRule`). */
private fun vitalGapKind(key: String): CoreCharts.Kind = when (key) {
    "steps_est", "strain", "active_kcal", "sleep" -> CoreCharts.Kind.DAILY_TOTAL
    "vo2max_est", "fitness_age", "vitality" -> CoreCharts.Kind.SLOW
    else -> CoreCharts.Kind.DAILY
}

/** What a value of [detail] is written as, with its unit; a length of time as hours and minutes. */
private fun VitalDetailModel.written(v: Double): String = metricDurationSpelling(unit, v) ?: "${format(v)} $unit".trim()

/**
 * The head of a value's page in the new design, iOS `MetricDetailView` in the shared frame: the newest value with one
 * sentence against the usual, the span, and the chart that can be read, turned back and opened large.
 */
@Composable
internal fun ForgeVitalTrend(detail: VitalDetailModel, key: String, shown: List<VitalReading>, steps: StepsDetailUiSeries?,
                             range: VitalDetailRange, turned: MetricSpanState, window: CoreCharts.Window,
                             unlocked: List<VitalDetailRange>) {
    val context = LocalContext.current
    // The normal range (HRV and resting pulse only), the 7-day mean and the 30-day direction, from the shared core.
    val trend by produceState<CoreForgeDisplay.DetailTrend?>(null, detail.readings, key) {
        value = if (steps != null) null else withContext(Dispatchers.IO) {
            val points = detail.readings.mapNotNull { r ->
                runCatching { LocalDate.parse(r.day) }.getOrNull()?.let { it.toEpochDay() * 86_400L to r.value }
            }
            val today = LocalDateTime.now()
            CoreRead.open(context)
            CoreForgeDisplay.detailTrend(key, points, today.toLocalDate().toEpochDay() * 86_400L + today.toLocalTime().toSecondOfDay())
        }
    }
    val band = trend?.let { t -> t.normalLow?.let { lo -> t.normalHigh?.let { hi -> lo..hi } } }
    val newest = detail.readings.lastOrNull { it.value.isFinite() } ?: return
    val readings = remember(detail.readings) { detail.readings.filter { it.value.isFinite() }.map { it.day to it.value } }
    val sentence = rememberUsual(readings, vitalMeaningKey(key), band, detail::written)
    val curve = rememberVitalCurve(detail, key, shown, steps, trend, band)
    val reader = rememberChartReader(shown, range)
    MetricHeadline(reader, -1, sentence) { i ->
        if (i < 0) ChartReading(detail.written(newest.value), vitalReadingDateLabel(newest.day)) else curve.reading(i)
    }
    detail.fallbackNote?.let { Text(it, style = Forge.type.footnote, color = Palette.textSecondary) }
    MetricSpanSwitch(turned.span, isEnabled = { vitalRangeOf(it) in unlocked }) { turned.choose(it) }
    if (unlocked.size < VitalDetailRange.entries.size) {
        Text(uiString(com.noop.R.string.l10n_health_screen_longer_ranges_unlock_as_more_history_d7da5fee), style = Forge.type.footnote,
             color = Palette.textTertiary)
    }
    NoopCard {
        Column(Modifier.metricTurns(turned.back, window.hasEarlier) { turned.back = it }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(StudioText.t("Historical trend"), style = Forge.type.headline, color = Forge.colors.text,
                     modifier = Modifier.semantics { heading() })
                Text(trendCount(shown.size, steps, CoreCharts.spans().of(turned.span).name), style = Forge.type.footnote,
                     color = Forge.colors.textSecondary)
            }
            MetricTimeBar(window, turned.back, { turned.back = it }) {
                val first = shown.firstOrNull()?.day?.epochDay()
                val last = shown.lastOrNull()?.day?.epochDay()
                if (first != null && last != null && last > first) LargeChartButton(detail.title, first..last, 6L) { height, looked ->
                    val part = remember(shown, looked) { shown.filter { r -> r.day.epochDay()?.let { it in looked } == true } }
                    val partSteps = remember(part, steps) { if (steps == null) null else projectStepsDetail(part, range) }
                    rememberVitalCurve(detail, key, part, partSteps, trend, band).Chart(height, null)
                }
            }
            if (shown.isEmpty()) Box(Modifier.fillMaxWidth().height(Metrics.chartHeight), contentAlignment = Alignment.Center) {
                Text(StudioText.t("No data"), style = Forge.type.body, color = Palette.textSecondary)
            } else curve.Chart(if (steps != null) 300.dp else Metrics.chartHeight, reader)
            com.noop.ui.DetailTrendCaption(detail.title, trend, band != null)
            // The line is split where the way of estimating changed; said, so it is not taken for a fault (#1662).
            if (key == "vo2max_est" && vo2MaxTrendHasBreak(shown)) {
                Text(uiString(R.string.vo2max_method_change_caption), style = Forge.type.footnote, color = Palette.textSecondary)
            }
        }
    }
}

/** "28 readings · 4 weeks", as iOS counts them; steps are counted in the bars they are drawn as. */
private fun trendCount(readings: Int, steps: StepsDetailUiSeries?, span: String): String {
    if (steps == null) return StudioText.t("%lld readings · %@", readings, span)
    val count = steps.points.size
    val noun = StudioText.t(if (count == 1) "bar" else "bars")
    return when (steps.granularity) {
        StepsDetailGranularity.DAILY -> StudioText.t("%lld daily %@ · %@", count, noun, span)
        StepsDetailGranularity.WEEKLY -> StudioText.t("%lld weekly %@ · average per observed day · %@", count, noun, span)
        StepsDetailGranularity.MONTHLY -> StudioText.t("%lld monthly %@ · average per observed day · %@", count, noun, span)
    }
}

private fun String.epochDay(): Long? = runCatching { LocalDate.parse(this).toEpochDay() }.getOrNull()

/** One stretch of a value ready to draw: as bars or a line by the wearer's setting, and what each place reads as. */
private class VitalCurve(private val detail: VitalDetailModel, private val key: String, private val shown: List<VitalReading>,
                         private val steps: StepsDetailUiSeries?, private val bars: List<Pair<String, Double>>?,
                         private val gaps: List<ChartGapMark>, private val trend: CoreForgeDisplay.DetailTrend?,
                         private val band: ClosedFloatingPointRange<Double>?, private val baseline: Double?) {
    private val values = shown.map { it.value }
    private val labels = shown.map { vitalReadingDateLabel(it.day) }
    private val times = dayEpochSeconds(shown)
    private val places = chartPlaces(values, times, gaps)
    private val barLabels = steps?.selectionLabels ?: bars?.map { vitalReadingDateLabel(it.first) }

    private fun written(v: Double): String = when {
        steps == null -> detail.written(v)
        steps.granularity == StepsDetailGranularity.DAILY -> stepsBucketValueLabel(v, steps.granularity)
        else -> uiString(R.string.steps_chart_mean, java.text.NumberFormat.getIntegerInstance().format(v))
    }

    fun reading(i: Int): ChartReading? {
        if (bars == null) return places.spots.getOrNull(i)?.let { chartReading(it, ::written, labels, if (places.dated) it.at else null) }
        val (_, value) = bars.getOrNull(i) ?: return null
        val has = value.isFinite()
        return ChartReading(if (has) written(value) else "", barLabels?.getOrNull(i).orEmpty(), if (has) null else StudioText.t("No data"))
    }

    @Composable
    fun Chart(height: Dp, reader: ForgeChartReader?) {
        if (bars != null) {
            BarChart(values = bars.map { it.second }, modifier = Modifier.height(height), color = detail.color, baselineValue = baseline,
                     selectionEnabled = true, selectionLabels = barLabels, axisStep = if (steps != null) 5000.0 else null,
                     showValueLabels = steps != null && bars.size <= 14, formatValue = ::written, reader = reader,
                     emptyNote = StudioText.t("No data"), summary = steps?.accessibilitySummary)
            return
        }
        // The window's readings and the normal range, with 12% of their span as air (iOS `valueRange`).
        val domain = band?.let { b ->
            val lo = minOf(values.min(), b.start)
            val hi = maxOf(values.max(), b.endInclusive)
            if (hi <= lo) (lo - 1.0)..(hi + 1.0) else (lo - (hi - lo) * 0.12)..(hi + (hi - lo) * 0.12)
        } ?: vitalChartYDomain(key)
        val mean = trend?.mean.orEmpty().filter { times != null && it.first >= times.first() && it.first <= times.last() }
        val scale = yBounds(values.filter { it.isFinite() }, domain)
        val ticks = scale?.let { (lo, hi) -> axisTicks(lo, hi) }.orEmpty()
        val measurer = rememberTextMeasurer()
        val axisStyle = Forge.type.caption.copy(color = Forge.colors.textTertiary)
        val axisWidth = remember(ticks, axisStyle) { ticks.maxOfOrNull { measurer.measure(it.second, axisStyle, maxLines = 1).size.width } ?: 0 }
        val rule = Forge.colors.divider
        val line = @Composable { inner: ForgeChartReader? ->
            Row(Modifier.fillMaxWidth()) {
                if (ticks.isNotEmpty() && scale != null) Canvas(Modifier.width(with(LocalDensity.current) { axisWidth.toDp() } + AXIS_GAP).height(height)) {
                    for ((value, text) in ticks) {
                        val laid = measurer.measure(text, axisStyle, maxLines = 1)
                        val y = scaleY(value, scale) - laid.size.height / 2f
                        drawText(laid, topLeft = Offset(size.width - AXIS_GAP.toPx() - laid.size.width, y.coerceIn(0f, maxOf(0f, size.height - laid.size.height))))
                    }
                }
                Box(Modifier.weight(1f)) {
                    if (band != null && domain != null) DetailTrendLayer(values, times, domain, band, emptyList(), Modifier.matchParentSize())
                    if (scale != null) Canvas(Modifier.matchParentSize()) { for ((value, _) in ticks) forgeGridLine(rule, scaleY(value, scale)) }
                    LineChart(values = values, modifier = Modifier.height(height), color = detail.color, fill = true, selectionEnabled = true,
                              selectionLabels = labels, timestamps = times, formatValue = ::written,
                              // Only VO2max breaks on a change of estimator; every value breaks where nothing was measured.
                              segmentIds = if (key == "vo2max_est") vo2MaxTrendSegmentIds(shown) else null, yDomain = domain,
                              baselineValue = if (band != null) null else baseline, showsPoints = true, gaps = gaps, reader = inner)
                    if (mean.isNotEmpty()) DetailTrendLayer(values, times, domain, null, mean, Modifier.matchParentSize())
                }
            }
        }
        Column {
            // The layers lie on the line, so the figure stands above all of them.
            val own = reader ?: rememberChartReader(shown).also {
                com.noop.ui.forge.ForgeChartReadout(it, places.spots.indexOfLast { s -> s.point != null }.takeIf { i -> i >= 0 }, reading = ::reading)
            }
            line(own)
            val first = shown.first().day.epochDay()
            val last = shown.last().day.epochDay()
            if (first != null && last != null && last > first) {
                val locale = Locale.getDefault()
                val days = remember(first, last, locale) { dayLabels(first, last, locale) }
                val dayStyle = Forge.type.caption.copy(color = Forge.colors.textSecondary)
                val inset = with(LocalDensity.current) { axisWidth.toDp() } + AXIS_GAP
                val room = with(LocalDensity.current) { measurer.measure("0", dayStyle).size.height.toDp() }
                Canvas(Modifier.fillMaxWidth().padding(start = if (ticks.isEmpty()) 0.dp else inset).height(room)) {
                    var free = 0f
                    for ((day, text) in days) {
                        val laid = measurer.measure(text, dayStyle, maxLines = 1)
                        val x = (size.width * day / (last - first) - laid.size.width / 2f).coerceIn(0f, maxOf(0f, size.width - laid.size.width))
                        // Large type leaves out a date rather than writing two into each other.
                        if (x < free) continue
                        drawText(laid, topLeft = Offset(x, 0f))
                        free = x + laid.size.width + AXIS_GAP.toPx()
                    }
                }
            }
        }
    }

    /** The scale's round values and how each is written; hours count in whole hours, a figure said twice stands once. */
    private fun axisTicks(low: Double, high: Double): List<Pair<Double, String>> {
        val hours = detail.unit == "min" && low >= 60
        val at = if (hours) ForgeChart.ticks(low / 60, high / 60).map { it * 60 } else ForgeChart.ticks(low, high)
        return at.map { it to if (hours) vitalReadingDurationText(it) else detail.format(it) }.distinctBy { it.second }
    }
}

/** Where [value] lies on a [LineChart] of [scale] (`yBounds`). */
private fun DrawScope.scaleY(value: Double, scale: Pair<Double, Double>): Float {
    val pad = lineChartPad()
    val share = if (scale.second > scale.first) ((value - scale.first) / (scale.second - scale.first)).toFloat() else 0.5f
    return pad + (1 - share) * (size.height - 2 * pad).coerceAtLeast(1f)
}

private val AXIS_GAP = 6.dp

@Composable
private fun rememberVitalCurve(detail: VitalDetailModel, key: String, shown: List<VitalReading>, steps: StepsDetailUiSeries?,
                               trend: CoreForgeDisplay.DetailTrend?, band: ClosedFloatingPointRange<Double>?): VitalCurve {
    val style = UnitPrefs.trendChartStyle(LocalContext.current)
    // Over the whole history: a wearer's normal does not change because the page shows a week.
    val baseline = remember(detail.readings, key) { vitalBaseline(key, detail.readings) }
    return remember(detail, key, shown, steps, trend, band, style) {
        val bars = when {
            steps != null -> steps.points
            // A single reading has no line.
            vitalChartIsBars(key, style) || shown.size < 2 -> densifyByDay(shown)
            else -> null
        }
        val gaps = if (bars != null) emptyList()
                   else CoreCharts.gaps(vitalGapKind(key), dayEpochSeconds(shown).orEmpty()).map { it.mark() }
        VitalCurve(detail, key, shown, steps, bars, gaps, trend, band, baseline)
    }
}
