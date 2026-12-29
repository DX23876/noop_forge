package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.semantics.clearAndSetSemantics
import java.time.Instant
import java.time.ZoneId
import kotlin.math.max
import com.noop.R
import com.noop.core.CoreRead
import com.noop.data.DailyMetric
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

/**
 * The need one night is held against (iOS `ForgeNightNeed.needMin`): the need an import brought for the night's wake
 * day wins, else the stored Rest traits' need for that day. The Sleep page's head and Today's Lumen line both read it
 * here, so the two state one gap for one night.
 */
internal object ForgeNightNeed {
    /** The rule itself, over values a caller already holds. */
    fun of(wakeDay: String, imported: Map<String, Double>, traits: com.noop.analytics.RestTraitLookup): Double =
        imported[wakeDay]?.takeIf { it > 0 } ?: (traits.needHoursFor(wakeDay) * 60)

    /** Reads both from the store for one wake day. */
    suspend fun read(viewModel: com.noop.ui.AppViewModel, wakeDay: String): Double {
        val strap = viewModel.activeStrapId
        val imported = runCatching {
            viewModel.repo.resolvedSeries("sleep_need_min", "my-whoop", wakeDay, wakeDay, strapDeviceId = strap)
                .points.associate { it.day to it.value }
        }.getOrDefault(emptyMap())
        val traits = runCatching { viewModel.repo.restTraits(strap) }.getOrDefault(com.noop.analytics.RestTraitLookup.EMPTY)
        return of(wakeDay, imported, traits)
    }

    /** The night against that need, the core's verdict (`SleepNeedGap`): signed minutes, 0 on the need, null for none. */
    fun gap(night: CoreRead.Night, needMin: Double): Int? =
        com.noop.core.CoreForgeDisplay.needGap(SleepSummary.of(night).asleepMin.toDouble(), needMin)
}

/**
 * The head of the Sleep page, as iOS's `ForgeSleepHead`: time asleep on a row of its own, the night under it as one band
 * from bedtime to wake with the need as a tick, then the gap in words and Rest as a small figure. While last night is still syncing or being
 * worked out the head says so on its first line and keeps the night it has below. The gap is the core's
 * (`SleepNeedGap`), so it names the same minutes as iOS for the same night and need.
 */
@Composable
internal fun ForgeSleepHead(viewModel: com.noop.ui.AppViewModel, night: CoreRead.Night, rest: Double?,
                            needMin: Double, days: List<DailyMetric>, latestWakeTs: Long?, isLastNight: Boolean,
                            onDuration: () -> Unit, onRest: () -> Unit) {
    val colors = Forge.colors
    val asleep = SleepSummary.of(night).asleepMin.toDouble()
    val gap by produceState<Int?>(null, night, needMin) {
        value = withContext(Dispatchers.IO) { ForgeNightNeed.gap(night, needMin) }
    }
    val place = LocalForgePlace.current
    val onLake = place != null && ForgePlace.isActive
    // The sky of that night, halfway through it.
    androidx.compose.runtime.LaunchedEffect(place, night.startTs, night.endTs) { place?.at = night.startTs + (night.endTs - night.startTs) / 2 }
    val facts = rememberNightFacts(night, days)
    val typical = facts?.typicalAsleepMin
    val overline = stringResource(if (isLastNight) R.string.forge_sh_asleep_last_night else R.string.forge_sleep_duration_tile)
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 16.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            SleepFreshnessCard(viewModel, latestWakeTs, embedded = true)
            Column(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onDuration),
                   verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(overline, style = Forge.type.subhead, color = colors.textSecondary)
                if (asleep > 0) {
                    ForgeFigureText(durationWords(asleep), Forge.type.heroNumber.copy(
                        fontSize = HEAD_FIGURE * forgeFigureScale, lineHeight = 68.sp), colors.text, minScale = 0.5f)
                    // On a lake the night is drawn larger, on the water below.
                    if (!onLake) NightBand(night, asleep, needMin)
                    gap?.let { g ->
                        // The night's verdict against its need, once and in words; the tick on the band shows the same.
                        val words = when {
                            g == 0 -> stringResource(R.string.forge_sh_on_need)
                            g > 0 -> stringResource(R.string.forge_sh_more, durationWords(g))
                            else -> stringResource(R.string.forge_sh_short, durationWords(-g))
                        }
                        Text(words, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                    }
                    if (needMin.isFinite() && needMin > 0) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            // The mark on the band above, so the line also says what the mark is.
                            if (!onLake) {
                                Box(Modifier.size(2.dp, 12.dp).background(colors.text, CircleShape))
                                Spacer(Modifier.width(6.dp))
                            }
                            Text(stringResource(R.string.l10n_coupled_screen_hoursminutes_needmin_needed_7fc1eb15,
                                durationWords(needMin.roundToInt())), style = Forge.type.caption, color = colors.textSecondary)
                        }
                    }
                    typical?.let {
                        Text(usualText(durationWords(it), facts?.typicalAsleepNights ?: 0),
                             style = Forge.type.caption, color = colors.textSecondary)
                    }
                } else {
                    Text(stringResource(R.string.forge_sh_none), style = Forge.type.body, color = colors.textSecondary)
                }
            }
            if (onLake && asleep > 0) {
                ForgePlaceRoom(20.dp)
                NightLake(night)
            }
            HorizontalDivider(thickness = 0.5.dp, color = colors.divider)
            HeadRestRow(rest, Modifier.clickable(role = Role.Button, onClick = onRest))
            if (rest != null && (gap ?: 0) < 0 && !com.noop.data.DeviceBrandCatalog.isOura(viewModel.activeStrapId)) {
                Text(stringResource(R.string.forge_rest_context), style = Forge.type.caption, color = colors.textSecondary)
            }
        }
    }
}

/** The night's length, the page's one large figure (iOS `ForgeSleepHead`, 64 points). */
private val HEAD_FIGURE = 64.sp

/** The night's curve on the theme's lake, from the runs the band draws and the lengths the page names. */
@Composable
private fun NightLake(night: CoreRead.Night) {
    val zone = remember { ZoneId.systemDefault() }
    val clock = rememberClockFormatter()
    val time: (Long) -> String = { Instant.ofEpochSecond(it).atZone(zone).format(clock) }
    val runs by produceState(emptyList<CoreRead.Night.Stage>(), night) { value = withContext(Dispatchers.IO) { smoothedRuns(night) } }
    ForgeNightLake(runs, night.startTs, stageMinutes(night), time, stringResource(R.string.forge_sleep_days, time(night.startTs), time(night.endTs)))
}

/** Minutes by stage, from the core; from the stored stretches where an older core names none. */
private fun stageMinutes(night: CoreRead.Night): Map<String, Double> {
    val known = night.minutes ?: night.stages.groupBy { it.stage }.mapValues { (_, all) -> all.sumOf { it.end - it.start } / 60.0 }
    return known + ("wake" to (known["wake"] ?: known["awake"] ?: 0.0))
}

/** The runs smoothed for display in the core (`StageRunSmoothing`, 90 s), as the lanes draw them. */
private fun smoothedRuns(night: CoreRead.Night): List<CoreRead.Night.Stage> {
    val raw = night.stages.sortedBy { it.start }
    return com.noop.core.CoreForgeDisplay.smoothStages(raw.map {
        com.noop.core.CoreForgeDisplay.StageRun(it.stage, it.start.toDouble(), it.end.toDouble())
    })?.map { CoreRead.Night.Stage(it.stage, it.start.toLong(), it.end.toLong()) } ?: raw
}

/**
 * The night as one band from bedtime to wake, as iOS's `ForgeNightBand`: every stage in its colour, the need as a tick.
 * A night that fell short of its need ends before the tick, and the empty rest of the track is what was missing
 * (`SleepNeedMark` in the core).
 */
@Composable
private fun NightBand(night: CoreRead.Night, asleepMin: Double, needMin: Double) {
    val colors = Forge.colors
    val zone = remember { ZoneId.systemDefault() }
    val clock = rememberClockFormatter()
    fun time(ts: Long) = Instant.ofEpochSecond(ts).atZone(zone).format(clock)
    val origin = night.startTs
    val drawn by produceState<Pair<List<CoreRead.Night.Stage>, com.noop.core.CoreForgeDisplay.NeedMark?>?>(null, night, needMin) {
        value = withContext(Dispatchers.IO) {
            val runs = smoothedRuns(night)
            val end = runs.maxOfOrNull { it.end } ?: night.endTs
            runs to com.noop.core.CoreForgeDisplay.needMark(origin, end, runs.filter { it.stage != "wake" }.map { it.start to it.end },
                                                            asleepMin, needMin)
        }
    }
    val spoken = stringResource(R.string.forge_sleep_days, time(night.startTs), time(night.endTs))
    Column(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 8.dp).clearAndSetSemantics { contentDescription = spoken },
           verticalArrangement = Arrangement.spacedBy(6.dp)) {
        val stages = night.stages
        if (stages.isNotEmpty()) Canvas(Modifier.fillMaxWidth().height(22.dp)) {
            val bar = 14.dp.toPx()
            val top = (size.height - bar) / 2
            val round = CornerRadius(bar / 2, bar / 2)
            drawRoundRect(colors.text.copy(alpha = 0.1f), Offset(0f, top), Size(size.width, bar), round)
            val (runs, mark) = drawn ?: return@Canvas
            val span = max(1L, (runs.maxOfOrNull { it.end } ?: (origin + 1)) - origin).toFloat()
            val width = size.width * (mark?.night ?: 1.0).toFloat()
            val shape = Path().apply { addRoundRect(RoundRect(Rect(0f, top, width, top + bar), round)) }
            clipPath(shape) {
                runs.forEach { run ->
                    val color = when (run.stage) {
                        "wake" -> colors.sleepAwake
                        "light" -> colors.sleepLight
                        "deep" -> colors.sleepDeep
                        else -> colors.sleepRem
                    }
                    drawRect(color, Offset((run.start - origin) / span * width, top),
                             Size(max(1f, (run.end - run.start) / span * width), bar))
                }
            }
            if (mark != null) {
                val tick = 2.dp.toPx()
                val x = (mark.need.toFloat() * size.width - tick / 2).coerceIn(0f, size.width - tick)
                drawRoundRect(colors.text, Offset(x, 0f), Size(tick, size.height), CornerRadius(tick / 2, tick / 2))
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            listOf(night.startTs, night.endTs).forEach {
                Text(time(it), style = Forge.type.caption.copy(fontFeatureSettings = "tnum"), color = colors.textSecondary)
            }
        }
    }
}

/** Rest in the head's second row, as iOS's `ForgeHeadRestRow`: a small ring with the score, its name and word beside it. */
@Composable
private fun HeadRestRow(rest: Double?, modifier: Modifier = Modifier) {
    val colors = Forge.colors
    val fraction = ((rest ?: 0.0) / 100).coerceIn(0.0, 1.0).toFloat()
    val word = rest?.let { stringResource(RestWord.of(it)) } ?: stringResource(R.string.forge_sh_not_scored)
    val name = stringResource(R.string.forge_rest)
    Row(modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
            .semantics { contentDescription = listOfNotNull(name, rest?.roundToInt()?.toString(), word).joinToString(", ") },
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        val kind = drawnScoreRingStyle()
        // The ring of the other pages where the theme or the wearer chose one of the drawn kinds.
        if (kind.isStyled && rest != null) {
            StyledScoreRing(kind, rest, colors.rest, 44.dp / 0.84f, OrganicMetric.Rest, Modifier.requiredSize(44.dp))
        } else Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) {
            Canvas(Modifier.size(44.dp)) {
                val stroke = 4.dp.toPx()
                val inset = stroke / 2
                val arcSize = androidx.compose.ui.geometry.Size(size.width - stroke, size.height - stroke)
                val topLeft = androidx.compose.ui.geometry.Offset(inset, inset)
                drawArc(colors.rest.copy(alpha = 0.16f), 0f, 360f, false, topLeft, arcSize, style = Stroke(stroke))
                if (fraction > 0f) {
                    drawArc(Brush.sweepGradient(listOf(colors.rest.copy(alpha = 0.65f), colors.rest)), -90f, 360f * fraction,
                            false, topLeft, arcSize, style = Stroke(stroke, cap = StrokeCap.Round))
                }
            }
            if (rest != null) {
                Text(rest.roundToInt().toString(), style = Forge.type.heroNumber.copy(fontSize = ForgeDisplaySize.headline * forgeFigureScale, lineHeight = 20.sp),
                     color = colors.text, maxLines = 1)
            } else {
                Icon(Icons.Rounded.Bedtime, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(20.dp))
            }
        }
        Column(Modifier.weight(1f).clearAndSetSemantics {}) {
            Text(name, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(word, style = Forge.type.caption, color = colors.textSecondary)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(16.dp))
    }
}
