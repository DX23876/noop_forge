package com.noop.ui.forge

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import com.noop.core.CoreCharts
import com.noop.core.StudioText
import com.noop.data.HrBucket
import com.noop.ui.AppViewModel
import com.noop.ui.Palette
import com.noop.ui.TimelineChart
import com.noop.ui.TimelinePoint
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// Analysis migration required: no.

/** What can lie over a night's pulse. */
private val NIGHT_COMPANIONS = listOf(ChartCompanionKind.HRV, ChartCompanionKind.BREATHING, ChartCompanionKind.MOVEMENT)

/**
 * A night's pulse as both pictures of the night read it: its places, its silences with why, and the one more curve. The
 * lanes and the graph draw their own line over it.
 */
internal class NightPulse(val from: Long, val to: Long, val gaps: List<ChartGapMark>, val spots: List<ChartSpot>,
                          val reader: ForgeChartReader, val companions: ChartCompanions, private val clock: (Long) -> String) {
    val rest: Int? = spots.indexOfLast { it.point != null }.takeIf { it >= 0 }

    fun reading(i: Int): ChartReading? = spots.getOrNull(i)?.let { spot ->
        val beside = companions.shown?.let { c -> c.valueAt(spot.at)?.let { "${c.name} $it" } }
        ChartReading(spot.value?.let { StudioText.t("%lld bpm", it.roundToInt()) }.orEmpty(), clock(spot.at.toLong()),
                     listOfNotNull(spot.note, beside).joinToString(" · ").ifEmpty { null })
    }

    /** Reading, the mark and TalkBack's steps for a plot whose whole width is the night; [y] places a pulse in it. */
    @Composable
    fun chart(tint: Color, y: DrawScope.(Double) -> Float): Modifier = Modifier
        .forgeChartReading(reader, spots.size) { at, size ->
            ForgeChartReadingMath.spot(from + (to - from) * (at.x / size.width.coerceAtLeast(1)).toDouble(), spots)
        }
        .forgeChartMark(reader) { i ->
            spots.getOrNull(i)?.let { spot ->
                ChartMark(((spot.at - from) / (to - from).coerceAtLeast(1)).toFloat() * size.width, spot.value?.let { y(it) }, tint)
            }
        }
        .forgeChartSteps(reader, spots.size, ::reading)

    fun DrawScope.drawCompanion() {
        companions.shown?.run { draw(from.toDouble(), to.toDouble()) }
    }
}

/** [buckets] are the minutes with a pulse, oldest first. */
@Composable
internal fun rememberNightPulse(viewModel: AppViewModel, buckets: List<HrBucket>, from: Long, to: Long, zone: ZoneId,
                                clock: DateTimeFormatter): NightPulse {
    val gaps by produceState(emptyList<ChartGapMark>(), buckets, from, to) {
        value = if (buckets.size < 2) emptyList() else withContext(Dispatchers.IO) {
            CoreCharts.gapsWithReasons(CoreCharts.Kind.PULSE, buckets.map { it.bucket }, from, to).map { it.mark() }
        }
    }
    val reader = rememberChartReader(from, to)
    val companions = rememberChartCompanions(viewModel, "sleep", NIGHT_COMPANIONS, from, to, buckets.size)
    return remember(buckets, gaps, from, to, reader, companions, zone, clock) {
        NightPulse(from, to, gaps, ForgeChartReadingMath.spots(buckets.map { it.bucket.toDouble() to it.avgBpm }, gaps), reader, companions) {
            Instant.ofEpochSecond(it).atZone(zone).format(clock)
        }
    }
}

/** What stands under a night's pulse: the buttons for one more curve, and the pulse over the whole screen (iOS `NightPulseLargeButton`). */
@Composable
internal fun NightPulseFooter(pulse: NightPulse, modifier: Modifier = Modifier) {
    val points = remember(pulse) { pulse.spots.mapNotNull { s -> s.point?.let { _ -> s.value?.let { TimelinePoint(s.at.toLong(), it) } } } }
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { ChartCompanionButtons(pulse.companions) }
        if (points.size > 1) LargeChartButton(StudioText.t("Heart rate through the night"), pulse.from..pulse.to, 1_800L) { height, looked ->
            TimelineChart(points = points, windowStart = looked.first, windowEnd = looked.last, bounds = looked, color = Palette.metricRose,
                          modifier = Modifier.fillMaxWidth().height(height), onWindowChange = {}, scrubEnabled = true, gesturesEnabled = false,
                          formatValue = { StudioText.t("%lld bpm", it.roundToInt()) }, gaps = pulse.gaps, companion = pulse.companions.shown)
        }
    }
}
