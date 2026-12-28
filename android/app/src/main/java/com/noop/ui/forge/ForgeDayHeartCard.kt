package com.noop.ui.forge

import androidx.compose.material.icons.rounded.MonitorHeart
import android.content.Context
import android.text.format.DateFormat
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.core.CoreForgeDisplay
import com.noop.core.CoreRead
import com.noop.core.CoreStress
import com.noop.data.DailyMetric
import com.noop.ui.AppViewModel
import com.noop.ui.FullDayChartScreen
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import com.noop.ui.StressBand
import com.noop.ui.TimelinePoint
import com.noop.ui.TimelineTimeAxisLabels
import com.noop.ui.TimelineWorkoutSpan
import com.noop.ui.chartTimeTicks
import com.noop.ui.legibleText
import com.noop.ui.mainSleepSpan
import com.noop.ui.sportIcon
import com.noop.ui.workoutSpansOverlapping
import java.time.LocalDate
import java.time.ZoneId
import java.util.Date
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Fork (DX23876): the Android twin of iOS `ForgeDayHeartWidget`, "Your day". The pulse from falling asleep last night
 * to now, coloured on the one pulse scale (blue at rest to red in zone 5), with last night's sleep as a band and a
 * moon, a sport glyph at each workout, the peak marked on the curve and a dashed line at the resting pulse. Under it
 * the resting pulse, the lowest pulse asleep and the peak with its time, then one line on today's stress that opens
 * Stress. Adopted from DX23876/noop#58 by @sondrealf.
 *
 * Every figure comes from ONE `CoreForgeDisplay.daySummary` call over the one clock the reload read, so the curve,
 * its figures and the stress line describe the same window. The colour levels come from the core as well
 * (`CoreForgeDisplay.pulseLevels`); this file only draws. The card opens the Deep Timeline. The header shows a pulse
 * only while a strap streams one, marked as now.
 */
@Composable
internal fun DayHeartWideCard(viewModel: AppViewModel, onOpenStress: () -> Unit = {}) {
    val context = LocalContext.current
    val colors = Forge.colors
    val zone = remember { ZoneId.systemDefault() }
    val allWorkouts by viewModel.workouts.collectAsStateWithLifecycle()
    val (data, read) = rememberDayHeart(viewModel)

    var open by remember { mutableStateOf(false) }
    if (open) {
        ForgeOverlayPage(onDismiss = { open = false }) {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                Hosted(null, onBack = { open = false }) { FullDayChartScreen(vm = viewModel, onBack = { open = false }) }
            }
        }
    }

    val d = data
    val title = stringResource(R.string.forge_de_title)
    val summary = d?.summary
    val hasCurve = d != null && d.heart.size >= 2
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Column(Modifier.fillMaxWidth().clickable(role = Role.Button) { open = true },
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Rounded.Favorite, contentDescription = null, tint = colors.heart, modifier = Modifier.size(18.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                        if (d != null) {
                            Text(stringResource(R.string.forge_day_to_now, clockText(context, d.windowStart)),
                                 style = Forge.type.caption, color = colors.textSecondary)
                        }
                    }
                    DayHeartNow(viewModel)
                    Icon(androidx.compose.material.icons.Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = null,
                         tint = colors.textTertiary)
                }
                if (hasCurve && d != null) {
                    val ticks = remember(d.windowStart, d.now) { chartTimeTicks(d.windowStart, d.now, zone) }
                    val dayWorkouts = remember(allWorkouts, d.windowStart, d.now) {
                        workoutSpansOverlapping(allWorkouts.map { TimelineWorkoutSpan(it.startTs, it.endTs, it.sport) },
                                                d.windowStart..d.now)
                    }
                    val chartLabel = stringResource(R.string.forge_day_since_last_night)
                    val bpm = stringResource(R.string.forge_unit_bpm)
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        val companions = rememberChartCompanions(viewModel, "day", DAY_COMPANIONS, d.windowStart, d.now, d)
                        val reader = rememberChartReader(d)
                        val spots = remember(d) { ForgeChartReadingMath.spots(d.heart.map { it.ts.toDouble() to it.bpm }, d.gaps) }
                        val read = { i: Int ->
                            spots.getOrNull(i)?.let { spot ->
                                val beside = companions.shown?.let { c -> c.valueAt(spot.at)?.let { "${c.name} $it" } }
                                ChartReading(spot.value?.let { "${it.roundToInt()} $bpm" }.orEmpty(), clockText(context, spot.at.toLong()),
                                             listOfNotNull(spot.note, beside).joinToString(" · ").ifEmpty { null })
                            }
                        }
                        ForgeChartReadout(reader, spots.indexOfLast { it.point != null }.takeIf { it >= 0 }, reading = read)
                        DayHeartChart(d, dayWorkouts, ticks, spots, reader, companions.shown,
                                      Modifier.fillMaxWidth().height(170.dp).forgeChartSteps(reader, spots.size, read)
                                          .clearAndSetSemantics { contentDescription = chartLabel })
                        TimelineTimeAxisLabels(ticks = ticks, windowStart = d.windowStart, windowEnd = d.now)
                        ChartCompanionButtons(companions)
                    }
                    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.Top) {
                        val bpmUnit = stringResource(R.string.forge_unit_bpm)
                        DayHeartFigure(stringResource(R.string.forge_day_at_rest), summary?.restingBpm, bpmUnit, Modifier.weight(1f))
                        Box(Modifier.width(1.dp).height(34.dp).background(colors.divider))
                        DayHeartFigure(stringResource(R.string.forge_day_lowest_asleep), summary?.asleepLowBpm, bpmUnit, Modifier.weight(1f))
                        Box(Modifier.width(1.dp).height(34.dp).background(colors.divider))
                        DayHeartFigure(stringResource(R.string.forge_day_peak), summary?.peakBpm,
                                       summary?.peakTs?.let { clockText(context, it) } ?: "", Modifier.weight(1f))
                    }
                } else if (d == null && !read) {
                    ForgeLinesLoading()
                } else {
                    // When the curve comes, in one line under the title, as iOS (design critique 2026-11-28).
                    ForgeTileEmpty(Icons.Rounded.MonitorHeart, stringResource(R.string.forge_day_heart_empty), colors.heart)
                }
            }
            if (summary != null && (summary.stressNow != null || summary.highStressMinutes > 0)) {
                Box(Modifier.fillMaxWidth().height(1.dp).background(colors.divider))
                DayHeartStressLine(summary, onOpenStress)
            }
        }
    }
}

/** The pulse right now beside the title. Its own composable, so each beat redraws this figure and not the chart. */
@Composable
private fun DayHeartNow(viewModel: AppViewModel) {
    val colors = Forge.colors
    val bpm by viewModel.bpm.collectAsState()
    val now = bpm?.takeIf { it > 0 } ?: return
    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(stringResource(R.string.forge_lt_now), style = Forge.type.caption, color = colors.textSecondary)
        Text(now.toString(), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.heart)
        Text(stringResource(R.string.forge_unit_bpm), style = Forge.type.caption, color = colors.textSecondary)
    }
}

/** "Stress now Moderate · high for about 1 h 30 min": only what today's scored stress says; a tap opens Stress. */
@Composable
private fun DayHeartStressLine(summary: CoreForgeDisplay.DaySummary, onOpen: () -> Unit) {
    val colors = Forge.colors
    val hint = stringResource(R.string.forge_day_opens_stress)
    val ramp = listOf(colors.accent, ForgeTokens.StrandPalette.metricAmber.resolve(), ForgeTokens.StrandPalette.metricRose.resolve())
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = hint, onClick = onOpen)
            .padding(vertical = ForgeMetrics.space1),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.width(22.dp).height(7.dp).background(Brush.horizontalGradient(ramp), RoundedCornerShape(50)))
        Text(stringResource(R.string.forge_vt_stress), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
             color = colors.text)
        summary.stressNow?.let { level ->
            val band = StressBand.forScore(level)
            val word = stringResource(when (band) {
                StressBand.Low -> R.string.forge_day_calm
                StressBand.Medium -> R.string.forge_day_moderate
                StressBand.High -> R.string.forge_day_high
            })
            val tint = when (band) { StressBand.Low -> ramp[0]; StressBand.Medium -> ramp[1]; StressBand.High -> ramp[2] }
            Text(stringResource(R.string.forge_day_stress_now, word), style = Forge.type.subhead, color = tint.legibleText())
        }
        if (summary.highStressMinutes > 0) {
            Text(stringResource(R.string.forge_day_stress_high_for, durationWords(summary.highStressMinutes)),
                 style = Forge.type.subhead, color = colors.textSecondary)
        }
        Box(Modifier.weight(1f))
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(16.dp))
    }
}

@Composable
private fun DayHeartFigure(label: String, value: Double?, note: String, modifier: Modifier) {
    Column(modifier.padding(start = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(label, style = Forge.type.caption, color = Forge.colors.textSecondary)
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(value?.roundToInt()?.toString() ?: "–", style = Forge.type.title2, color = Forge.colors.text)
            Text(note, style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
    }
}

private fun clockText(context: Context, epochSec: Long): String =
    DateFormat.getTimeFormat(context).format(Date(epochSec * 1000L))

/** What can lie over the pulse of the day. */
private val DAY_COMPANIONS = ChartCompanionKind.entries - ChartCompanionKind.PULSE

// MARK: - Data

/**
 * The day's heart read both day cards draw ("Your day" and the Lumen set's "The day so far"): read again when the core's
 * data changes, the active strap or the resting anchor moves, and at midnight. The second value says whether a read
 * has come back.
 */
@Composable
internal fun rememberDayHeart(viewModel: AppViewModel): Pair<DayHeartData?, Boolean> {
    val context = LocalContext.current
    val zone = remember { ZoneId.systemDefault() }
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    // The day the window starts on, moved on at midnight so a card left open reads the new day.
    val dayStart by produceState(LocalDate.now(zone).atStartOfDay(zone).toEpochSecond()) {
        while (true) {
            val next = LocalDate.now(zone).plusDays(1).atStartOfDay(zone).toEpochSecond()
            kotlinx.coroutines.delay(((next - System.currentTimeMillis() / 1000L).coerceAtLeast(1)) * 1000L)
            value = LocalDate.now(zone).atStartOfDay(zone).toEpochSecond()
        }
    }
    val recentDays by viewModel.recentDays.collectAsStateWithLifecycle()
    val scaleResting = remember(recentDays) { pulseScaleResting(recentDays) }
    val strapId = viewModel.activeStrapId
    // The curve as far as it was last drawn stands at once, also after a cold start; the read behind it brings the rest.
    val cacheKey = "today.dayHeart.$strapId.$dayStart"
    val last = remember(cacheKey) { if (ForgeTabCache.isRead(cacheKey)) null else DayHeartMemory.last(context, strapId, dayStart) }
    val data by produceCachedState(cacheKey, last, coreRevision, scaleResting) {
        withContext(Dispatchers.IO) {
            val fresh = runCatching { loadDayHeart(context, viewModel, strapId, dayStart, scaleResting, zone) }.getOrNull()
            fresh?.also { DayHeartMemory.keep(context, strapId, dayStart, it) }
        }
    }
    return data to ForgeTabCache.isRead(cacheKey)
}

/** What the card draws, all read once over one clock ([now]). */
internal class DayHeartData(
    val windowStart: Long,
    val now: Long,
    val heart: List<CoreRead.HeartPoint>,
    val sleep: LongRange?,
    val summary: CoreForgeDisplay.DaySummary?,
    val rangeLo: Double,
    val rangeHi: Double,
    /** Colour levels of evenly spaced bpm from [rangeLo] to [rangeHi], for the curve's vertical brush. */
    val brushLevels: List<Double>?,
    /** Where nothing was measured, with why as far as the store knows. */
    val gaps: List<ChartGapMark> = emptyList(),
)

/**
 * The same reads and selection as the Deep Timeline: every sleep of the last two days, the longest one overlapping
 * today as the night, never a nap. The night that ended today opens the window, so the card reads from falling
 * asleep to now.
 */
private suspend fun loadDayHeart(context: Context, vm: AppViewModel, strapId: String, dayStart: Long,
                                 scaleResting: Double?, zone: ZoneId): DayHeartData? {
    CoreRead.open(context)
    val now = System.currentTimeMillis() / 1000L
    val today = dayStart..max(now, dayStart + 1)
    val sleeps = runCatching { vm.repo.allSleepSessionsUnion(strapId, 2) }.getOrDefault(emptyList())
        .map { it.effectiveStartTs..it.endTs }
    val night = mainSleepSpan(sleeps, today)
    val start = min(night?.first ?: dayStart, dayStart)
    val heart = CoreRead.heartRate(start, now)
    val stress = CoreStress.day(NoopPrefs.stressPersonalBaseline(context))?.result?.timeline.orEmpty()
        .map { it.startTs to it.level }
    val resting = CoreRead.day(LocalDate.now(zone).toString())?.restingHr?.toDouble()
    val summary = CoreForgeDisplay.daySummary(heart.map { it.ts to it.bpm }, night?.first, night?.last, resting, stress, now)
    val (lo, hi) = valueRange(heart.map { it.bpm } + listOfNotNull(summary?.restingBpm))
    val gaps = if (heart.size < 2) emptyList()
               else com.noop.core.CoreCharts.gapsWithReasons(com.noop.core.CoreCharts.Kind.PULSE, heart.map { it.ts }, start, now).map { it.mark() }
    return DayHeartData(start, now, heart, night, summary, lo, hi, pulseBrushLevels(context, lo, hi, scaleResting), gaps)
}

/** Whole tens around the day's range, so a resting day and a race day both fill the card (iOS `valueRange`). */
private fun valueRange(values: List<Double>): Pair<Double, Double> {
    val lo = values.minOrNull() ?: return 40.0 to 120.0
    val hi = values.maxOrNull() ?: return 40.0 to 120.0
    val floorV = max(30.0, floor((lo - 5) / 10) * 10)
    val ceilV = max(floorV + 30, ceil((hi + 5) / 10) * 10)
    return floorV to ceilV
}

/** The latest stored resting pulse the pulse scale is anchored at (iOS `PulseColorScale.level`). */
internal fun pulseScaleResting(days: List<DailyMetric>): Double? =
    days.filter { (it.restingHr ?: 0) > 0 }.maxByOrNull { it.day }?.restingHr?.toDouble()

/**
 * The colour level of 24 evenly spaced bpm from [lo] to [hi], from the core, anchored at the wearer's own heart-rate
 * zones and resting pulse. Blocking work: call off the main thread.
 */
internal fun pulseBrushLevels(context: Context, lo: Double, hi: Double, resting: Double?): List<Double>? {
    val zones = runCatching { ProfileStore.from(context.applicationContext).hrZoneSet.zones.map { it.lower } }
        .getOrNull() ?: return null
    val steps = 24
    val bpm = List(steps) { lo + (hi - lo) * it / (steps - 1) }
    return CoreForgeDisplay.pulseLevels(bpm, zones, resting)
}

// MARK: - Drawing

private const val DAY_CHART_PAD_PX = 8f

@Composable
private fun DayHeartChart(d: DayHeartData, workouts: List<TimelineWorkoutSpan>, ticks: List<Pair<Long, String>>,
                           spots: List<ChartSpot>, reader: ForgeChartReader, companion: ChartCompanion?, modifier: Modifier) {
    val colors = Forge.colors
    val density = LocalDensity.current
    val steps = ForgePulseColors.steps()
    val span = (d.now - d.windowStart).coerceAtLeast(1L)
    val range = (d.rangeHi - d.rangeLo).coerceAtLeast(1.0)
    val summary = d.summary
    val resting = summary?.restingBpm
    BoxWithConstraints(modifier.fillMaxWidth()
        .forgeChartReading(reader, spots.size) { at, size ->
            ForgeChartReadingMath.spot(d.windowStart + span * (at.x / size.width.coerceAtLeast(1)).toDouble(), spots)
        }
        .forgeChartMark(reader) { i ->
            spots.getOrNull(i)?.let { spot ->
                val usable = (size.height - 2f * DAY_CHART_PAD_PX).coerceAtLeast(1f)
                ChartMark(((spot.at - d.windowStart) / span).toFloat() * size.width,
                          spot.value?.let { DAY_CHART_PAD_PX + ((d.rangeHi - it) / range).toFloat().coerceIn(0f, 1f) * usable }, colors.heart)
            }
        }) {
        val widthPx = with(density) { maxWidth.toPx() }
        val heightPx = with(density) { maxHeight.toPx() }
        fun px(ts: Long): Float = ((ts - d.windowStart).toFloat() / span).coerceIn(0f, 1f) * widthPx
        fun py(v: Double): Float {
            val usable = (heightPx - 2f * DAY_CHART_PAD_PX).coerceAtLeast(1f)
            return DAY_CHART_PAD_PX + ((d.rangeHi - v) / range).toFloat().coerceIn(0f, 1f) * usable
        }
        val gridColor = colors.divider
        val restColor = colors.textTertiary
        val bandColor = colors.sleepDeep.copy(alpha = 0.32f)
        val wakeColor = colors.sleepLight.copy(alpha = 0.5f)
        val fallback = colors.heart
        val brushLevels = d.brushLevels
        Canvas(Modifier.fillMaxSize()) {
            if (size.width <= 0f || size.height <= 0f) return@Canvas
            d.sleep?.let { s ->
                val x0 = px(s.first)
                val x1 = px(s.last)
                drawRect(bandColor, topLeft = Offset(x0, 0f),
                         size = androidx.compose.ui.geometry.Size((x1 - x0).coerceAtLeast(0f), size.height))
                if (s.last < d.now) {
                    drawLine(wakeColor, Offset(x1, 0f), Offset(x1, size.height), strokeWidth = 1f,
                             pathEffect = PathEffect.dashPathEffect(floatArrayOf(3f, 3f), 0f))
                }
            }
            val dotted = PathEffect.dashPathEffect(floatArrayOf(4f, 6f), 0f)
            ticks.forEach { (ts, _) ->
                val x = px(ts)
                if (x in 0f..size.width) drawLine(gridColor, Offset(x, 0f), Offset(x, size.height), strokeWidth = 1f, pathEffect = dotted)
            }
            if (resting != null && resting in d.rangeLo..d.rangeHi) {
                val y = py(resting)
                drawLine(restColor, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.5f,
                         pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 6f), 0f))
            }
            val pts = d.heart.filter { it.bpm.isFinite() }
            if (pts.size >= 2) {
                // One stretch per unbroken run of readings; a short silence is dashed, a longer one stays empty.
                val stretches = ForgeChartReadingMath.stretches(pts.map { it.ts.toDouble() }, d.gaps)
                val path = Path().apply {
                    pts.forEachIndexed { i, p ->
                        if (i == 0 || stretches[i] != stretches[i - 1]) moveTo(px(p.ts), py(p.bpm)) else lineTo(px(p.ts), py(p.bpm))
                    }
                }
                val stroke = Stroke(width = 2.5f * density.density, cap = StrokeCap.Round, join = StrokeJoin.Round)
                val ink = if (brushLevels != null && steps.isNotEmpty()) ForgePulseColors.verticalBrush(brushLevels, steps, py(d.rangeLo), py(d.rangeHi))
                          else androidx.compose.ui.graphics.SolidColor(fallback)
                drawPath(path, ink, style = stroke)
                for (gap in d.gaps) if (gap.isEstimated) {
                    val a = pts.lastOrNull { it.ts <= gap.from } ?: continue
                    val b = pts.firstOrNull { it.ts >= gap.to } ?: continue
                    drawPath(Path().apply { moveTo(px(a.ts), py(a.bpm)); lineTo(px(b.ts), py(b.bpm)) }, ink, alpha = 0.7f,
                             style = with(ForgeChart) { estimated(2.5.dp) })
                }
            }
            companion?.run { draw(d.windowStart.toDouble(), d.now.toDouble()) }
            val peakTs = summary?.peakTs
            val peakBpm = summary?.peakBpm
            if (peakTs != null && peakBpm != null) {
                val c = Offset(px(peakTs), py(peakBpm))
                drawCircle(colors.surface, radius = 7.dp.toPx(), center = c)
                drawCircle(if (brushLevels != null && steps.isNotEmpty()) ForgePulseColors.color(5.0, steps) else fallback,
                           radius = 4.dp.toPx(), center = c)
            }
        }
        // The moon at the start of the night's band.
        d.sleep?.let { s ->
            Icon(Icons.Rounded.Bedtime, contentDescription = null, tint = colors.sleepLight,
                 modifier = Modifier.offset(x = with(density) { (px(s.first) + 4f).toDp() }, y = 4.dp).size(14.dp))
        }
        // A sport glyph above each workout's peak, on the same value scale as the curve.
        workouts.forEach { w ->
            val peak = d.heart.filter { it.ts in w.start..w.end }.maxByOrNull { it.bpm } ?: return@forEach
            val cx = px(peak.ts).coerceIn(14f, (widthPx - 14f).coerceAtLeast(14f))
            val cy = max(38f, py(peak.bpm) - 20f)
            Box(Modifier.offset(x = with(density) { (cx - 11f).toDp() }, y = with(density) { (cy - 11f).toDp() })
                    .size(22.dp).background(colors.effort, RoundedCornerShape(ForgeMetrics.sRadius)),
                contentAlignment = Alignment.Center) {
                Icon(sportIcon(w.sport), contentDescription = null, tint = colors.onDark, modifier = Modifier.size(13.dp))
            }
        }
        // The peak's number over its dot.
        val peakTs = summary?.peakTs
        val peakBpm = summary?.peakBpm
        if (peakTs != null && peakBpm != null) {
            val cx = px(peakTs).coerceIn(20f, (widthPx - 20f).coerceAtLeast(20f))
            val cy = max(2f, py(peakBpm) - 26f * density.density)
            Text(peakBpm.roundToInt().toString(), style = Forge.type.captionNumber, color = colors.text,
                 textAlign = TextAlign.Center,
                 modifier = Modifier.offset(x = with(density) { (cx - 20f).toDp() }, y = with(density) { cy.toDp() }).width(40.dp))
        }
    }
}

/** The one pulse scale as a vertical brush for a curve whose bpm run from [lo] to [hi]. */
internal class PulseBrush(private val lo: Double, private val hi: Double, private val levels: List<Double>, private val steps: List<Color>) {
    fun brush(y: (Double) -> Float): Brush = ForgePulseColors.verticalBrush(levels, steps, y(lo), y(hi))
}

/** The brush, once the core has said the levels. Null until then, and the curve stands in its plain colour. */
@Composable
internal fun rememberPulseBrush(lo: Double, hi: Double, resting: Double?): PulseBrush? {
    val context = LocalContext.current
    val top = max(hi, lo + 1.0)
    val levels by produceState<List<Double>?>(null, lo, top, resting) {
        value = withContext(Dispatchers.IO) { runCatching { pulseBrushLevels(context, lo, top, resting) }.getOrNull() }
    }
    val steps = ForgePulseColors.steps()
    return levels?.let { PulseBrush(lo, top, it, steps) }
}
