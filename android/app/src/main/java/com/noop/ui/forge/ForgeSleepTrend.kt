package com.noop.ui.forge

import com.noop.core.CoreCharts
import com.noop.core.ChartFigure
import com.noop.core.StudioText
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.border
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ZoomIn
import androidx.compose.material.icons.rounded.ZoomOut
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.data.DailyMetric
import com.noop.ui.AppViewModel
import com.noop.ui.legibleOnWash
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale
import kotlin.math.roundToInt

/**
 * The measure the Sleep history draws, as iOS's `SleepTrendMetric`: hours as bars against the need, every other
 * measure a line on a labelled scale against the wearer's usual, each with one colour of its own.
 */
internal enum class SleepTrendMetric(val label: Int, val higherIsBetter: Boolean) {
    HOURS(R.string.forge_tr_hours, true), EFFICIENCY(R.string.forge_tr_efficiency, true),
    CONSISTENCY(R.string.forge_tr_consistency, true), RESTORATIVE(R.string.forge_tr_restorative, true),
    RESTING_HR(R.string.forge_tr_resting_hr, false), HRV(R.string.forge_sl_hrv, true),
    BREATHING(R.string.forge_tr_breathing, false);

    /** The measure's name on its chip; regularity is the word the night's own card uses. */
    @Composable
    fun title(): String = if (this == CONSISTENCY) com.noop.core.StudioText.t("Regularity") else stringResource(label)

    fun tint(c: ForgeColors): Color = when (this) {
        HOURS -> c.rest; EFFICIENCY -> c.charge; CONSISTENCY -> c.cycleShift; RESTORATIVE -> c.trendIndigo
        RESTING_HR -> c.trendRose; HRV -> c.trendSea; BREATHING -> c.trendSky
    }

    @Composable
    fun unit(): String = when (this) {
        HOURS, RESTORATIVE -> "h"; EFFICIENCY, CONSISTENCY -> "%"; RESTING_HR -> "bpm"; HRV -> "ms"
        BREATHING -> stringResource(R.string.forge_tr_breaths_unit)
    }

    /** How the measure is said aloud. */
    fun figure(unit: String): ChartFigure = when (this) {
        HOURS, RESTORATIVE -> ChartFigure.Duration
        EFFICIENCY, CONSISTENCY -> ChartFigure.Percent
        RESTING_HR, HRV -> ChartFigure.Number(unit = unit)
        BREATHING -> ChartFigure.Number(1, unit)
    }

    fun spokenValue(v: Double): Double = if (this == HOURS || this == RESTORATIVE) v * 60 else v

    fun value(d: DailyMetric, consistency: Map<String, Double>): Double? = when (this) {
        HOURS -> d.totalSleepMin?.let { it / 60 }
        EFFICIENCY -> d.efficiency?.let { if (it <= 1.5) it * 100 else it }
        CONSISTENCY -> consistency[d.day]
        RESTORATIVE -> if (d.deepMin != null && d.remMin != null && d.deepMin + d.remMin > 0) (d.deepMin + d.remMin) / 60 else null
        RESTING_HR -> d.restingHr?.toDouble()
        HRV -> d.avgHrv
        BREATHING -> d.respRateBpm
    }

    /** The value outside the chart with its [unit]: a length in words, which carries its own. */
    fun words(v: Double, unit: String): String =
        if (this == HOURS || this == RESTORATIVE) durationWords(v * 60) else "${format(v)} $unit"

    /** The value inside the chart. */
    fun format(v: Double): String = when (this) {
        HOURS, RESTORATIVE -> TodayTimeline.hoursMinutes(v * 60)
        BREATHING -> String.format(Locale.getDefault(), "%.1f", v)
        else -> v.roundToInt().toString()
    }
}

/**
 * The Sleep history as iOS's: the row of measures and one chart in the frame of every metric page.
 */
@Composable
internal fun SleepHistory(viewModel: AppViewModel, days: List<DailyMetric>, need: Double,
                          storedConsistency: Map<String, Double> = emptyMap()) {
    val colors = Forge.colors
    val span = rememberMetricSpan()
    var metric by rememberSaveable { mutableStateOf(SleepTrendMetric.HOURS) }
    // The steadiness series the core stores per day, read once. Until it lands the chart draws the regularity the
    // stored Rest traits already hold (`storedConsistency`), or what the read gave when the tab was last shown, so
    // Consistency is there on the first frame (as iOS seeds it from `repo.restTraits`).
    val read by produceCachedState<Map<String, Double>?>("sleep.consistency.${viewModel.activeStrapId}", null,
                                                         viewModel.activeStrapId) {
        withContext(Dispatchers.IO) {
            runCatching {
                viewModel.repo.resolvedSeries("sleep_consistency", "my-whoop", "0000-00-00", "9999-99-99",
                                              strapDeviceId = viewModel.activeStrapId).points
            }.getOrDefault(emptyList()).associate { it.day to it.value }
        }
    }
    val consistency = read?.let { storedConsistency + it } ?: storedConsistency
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SleepSectionTitle(stringResource(R.string.forge_sl_history))
        MetricSpanSwitch(span.span) { span.choose(it) }
        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SleepTrendMetric.entries.forEach { m ->
                val on = m == metric
                val tint = m.tint(colors)
                Row(Modifier.heightIn(min = 34.dp)
                        .background(if (on) tint.copy(alpha = 0.18f) else colors.inset, CircleShape)
                        .border(1.dp, if (on) tint.copy(alpha = 0.55f) else Color.Transparent, CircleShape)
                        .selectable(selected = on, role = Role.Tab) { metric = m }
                        .padding(horizontal = 14.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(7.dp).background(tint, CircleShape))
                    Spacer(Modifier.width(6.dp))
                    Text(m.title(), style = Forge.type.subhead.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium),
                         color = if (on) tint.legibleOnWash(0.18f) else colors.text, maxLines = 1)
                }
            }
        }
        SleepTrendChart(metric, days, consistency, need / 60, span)
    }
}

/**
 * One measure night by night in the frame of every metric page: the span, the arrows and the swipe to the nights before,
 * the reading above the chart and the large view, where a pinch or the buttons look closer. Past four months weekly means.
 */
@Composable
private fun SleepTrendChart(metric: SleepTrendMetric, days: List<DailyMetric>, consistency: Map<String, Double>,
                            needHours: Double, span: MetricSpanState) {
    val nightly = remember(metric, days, consistency) {
        days.mapNotNull { d -> metric.value(d, consistency)?.let { d.day to it } }.sortedBy { it.first }
    }
    if (nightly.size < 2) {
        CoreCharts.missing(CoreCharts.Need.NIGHTS, nightly.size, 2)?.let { ForgeCard(Modifier.fillMaxWidth()) { MetricMissing(it) } }
        return
    }
    // The usual: the median of the last 60 nights, so it holds still while the span is turned.
    val usual = remember(nightly) { nightly.takeLast(60).map { it.second }.sorted().let { it[it.size / 2] } }
    val unit = metric.unit()
    val hours = metric == SleepTrendMetric.HOURS
    val ref = if (hours) needHours else usual
    val look = remember(nightly, metric, unit, ref) {
        val values = nightly.map { it.second } + ref
        // The need is a mark of the scale, so the dotted line has its figure beside it (iOS `chartYAxis`).
        val (low, high, ticks) = if (hours) Triple(0.0, maxOf(values.max(), needHours) + 0.5,
                                                   listOf(0.0, (needHours / 2).roundToInt().toDouble(), needHours))
                                 else daysScale(values)
        DaysLook(low, high, ticks, bars = hours, axis = metric::format, said = { metric.words(it, unit) }, figure = metric.figure(unit),
                 spoken = metric::spokenValue)
    }
    val tint = metric.tint(Forge.colors)
    val total = hours || metric == SleepTrendMetric.RESTORATIVE
    ForgeDaysTrend(nightly, span, if (total) CoreCharts.Kind.DAILY_TOTAL else CoreCharts.Kind.DAILY, look, tint, metric.title(),
                   height = 200.dp, usual = ref, weekly = true, showsSpan = false) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            repeat(3) { Box(Modifier.padding(end = 2.dp).size(3.dp).background(tint, CircleShape)) }
            Spacer(Modifier.width(6.dp))
            Text(stringResource(when {
                     hours -> R.string.forge_tr_your_need
                     metric.higherIsBetter -> R.string.forge_tr_usual_higher
                     else -> R.string.forge_tr_usual_lower
                 }), style = Forge.type.caption, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
            Spacer(Modifier.width(8.dp))
            Text(metric.words(ref, unit), style = Forge.type.caption, color = Forge.colors.textSecondary)
            Spacer(Modifier.width(ForgeMetrics.space2))
            val spans = remember { CoreCharts.spans() }
            ZoomButton(Icons.Rounded.ZoomOut, StudioText.t("Zoom out"), spans.beside(span.span, longer = true)) { span.choose(it) }
            ZoomButton(Icons.Rounded.ZoomIn, StudioText.t("Zoom in"), spans.beside(span.span, longer = false)) { span.choose(it) }
        }
    }
}

/** The span beside the shown one, as the iPhone's two magnifiers: a longer or a shorter stretch, dimmed at either end. */
@Composable
private fun ZoomButton(icon: ImageVector, label: String, to: CoreCharts.Span?, onChoose: (String) -> Unit) {
    Box(Modifier.size(48.dp).clickable(enabled = to != null, role = Role.Button) { to?.let { onChoose(it.id) } },
        contentAlignment = Alignment.Center) {
        Box(Modifier.size(34.dp).alpha(if (to != null) 1f else com.noop.ui.Palette.disabledOpacity)
                .background(Forge.colors.inset, CircleShape), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = label, tint = Forge.colors.text, modifier = Modifier.size(18.dp))
        }
    }
}
