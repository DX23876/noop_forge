package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import androidx.compose.runtime.produceState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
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
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.ui.AppViewModel
import com.noop.ui.FullDayChartScreen
import com.noop.ui.NoopPrefs
import com.noop.ui.StressBand
import com.noop.ui.TimelineWorkoutSpan
import com.noop.ui.UnitPrefs
import com.noop.ui.chartTimeTicks
import com.noop.ui.latestVitals
import com.noop.ui.sportIcon
import com.noop.ui.workoutSpansOverlapping
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

// Analysis migration required: no. Presentation of the Lumen Today set's cards and rows.

// MARK: - Rows

/** A row to a page: a line glyph, a title with an optional line under it, an optional value and a thin chevron. */
@Composable
private fun LumenDestinationRow(glyph: LumenGlyphKind, tint: Color, title: String, detail: String? = null,
                                value: String? = null, valueColor: Color = Forge.colors.accent, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().lumenCard(LumenMetrics.rowRadius).clickable(role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 15.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp)) {
        LumenGlyph(glyph, 21.dp, tint)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, style = lumenSans(LumenMetrics.subhead, FontWeight.SemiBold), color = Forge.colors.text)
            if (detail != null) Text(detail, style = lumenSans(LumenMetrics.caption), color = LumenPalette.copy)
        }
        if (value != null) Text(value, style = lumenSans(LumenMetrics.caption, FontWeight.SemiBold), color = valueColor)
        LumenChevron()
    }
}

/** The heart, vitals, stress and Rest rows (iOS `LumenRowWidget`). */
@Composable
internal fun LumenRowWidget(piece: LumenPiece, viewModel: AppViewModel, nav: LumenNav) {
    val colors = Forge.colors
    when (piece) {
        LumenPiece.HeartRow -> {
            var open by remember { mutableStateOf(false) }
            LumenDestinationRow(LumenGlyphKind.Heart, colors.accent, stringResource(R.string.lumen_t_heart_row)) { open = true }
            if (open) LumenFullDayChart(viewModel) { open = false }
        }
        LumenPiece.VitalsRow -> {
            // The vitals the Vitals page bands ([latestVitals], as `ForgeVitalsPage` reads them) and its one count.
            val context = LocalContext.current
            val days by viewModel.recentDays.collectAsStateWithLifecycle()
            val spo2 by viewModel.spo2CandidateByDay.collectAsStateWithLifecycle()
            val hrvOver by viewModel.hrvOverCountByDay.collectAsStateWithLifecycle()
            val counted = remember(days, spo2, hrvOver) {
                vitalPersonalCount(latestVitals(days, UnitPrefs.temperature(context), spo2,
                                                NoopPrefs.spo2CandidateDisplay(context), hrvOverCountByDay = hrvOver))
            }
            val watch = counted?.let { max(0, it.second - it.first) }
            val tone = if ((watch ?: 0) > 0) colors.effort else colors.accent
            LumenDestinationRow(LumenGlyphKind.Lungs, tone, stringResource(R.string.lumen_t_vitals),
                                stringResource(R.string.lumen_vitals_detail),
                                watch?.let { if (it == 0) stringResource(R.string.lumen_all_in_zone) else stringResource(R.string.lumen_to_watch, it) },
                                tone) { nav.openDest(MoreDest.Vitals) }
        }
        LumenPiece.StressRow -> {
            val now = rememberLumenStress()?.now
            LumenDestinationRow(LumenGlyphKind.Spark, colors.accent, stringResource(R.string.lumen_t_stress_row),
                                stringResource(R.string.lumen_stress_detail), now?.let { StressBand.forScore(it).title },
                                now?.let(::lumenStressColor) ?: colors.accent) { nav.openDest(MoreDest.Stress) }
        }
        else -> {
            var open by remember { mutableStateOf(false) }
            LumenDestinationRow(LumenGlyphKind.Moon, colors.rest, stringResource(R.string.forge_rest),
                                stringResource(R.string.lumen_rest_detail)) { open = true }
            // The ring's own Rest, as the Sleep tile hands it on; without it the page's ring reads "—" beside a scored night.
            val rest = LocalLumenRings.current.rest
            if (open) LumenScorePage(com.noop.core.CoreScoreDay.Kind.Rest, viewModel, rest) { open = false }
        }
    }
}

/** The Deep Timeline the day-heart card opens. */
@Composable
private fun LumenFullDayChart(viewModel: AppViewModel, onDismiss: () -> Unit) {
    ForgeOverlayPage(onDismiss = onDismiss) {
        ForgeSceneBackdrop(ForgeBackdrop.Sky) { FullDayChartScreen(vm = viewModel, onBack = onDismiss) }
    }
}

// MARK: - Last night in one line

/**
 * "Last night · 7h 12m, 7m over your need", with the deep and REM time under it (iOS `LumenLastNightLine`). The night
 * is the one the Last night card reads, the need the one that night was scored with ([ForgeNightNeed]), as the Sleep
 * page's head states it.
 */
@Composable
internal fun LumenLastNightLine(viewModel: AppViewModel) {
    val colors = Forge.colors
    val key = lastNightKey()
    val night = rememberLastNight(key)
    val loaded = night != null || ForgeTabCache.isRead(key)
    var open by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(LumenMetrics.rowRadius)
    val m = night?.minutes.orEmpty()
    // The need this night was scored with and the core's verdict, both as the Sleep page's head reads them
    // (`ForgeNightNeed`): tonight's bedtime plan named another need, so the two printed different gaps for one night.
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val gap by produceState<Int?>(null, night, coreRevision) {
        value = night?.let { n ->
            withContext(Dispatchers.IO) {
                val wakeDay = Instant.ofEpochSecond(n.endTs).atZone(ZoneId.systemDefault()).toLocalDate().toString()
                ForgeNightNeed.gap(n, ForgeNightNeed.read(viewModel, wakeDay))
            }
        }
    }
    val headline = if (night == null) {
        stringResource(if (loaded) R.string.lumen_no_sleep_yet else R.string.lumen_t_last_night)
    } else {
        // A night that ended within a day and a half is last night; an older one is named by its date.
        val lead = if (System.currentTimeMillis() / 1000 - night.endTs < 36 * 3_600) stringResource(R.string.lumen_t_last_night)
                   else Instant.ofEpochSecond(night.endTs).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern(
                       android.text.format.DateFormat.getBestDateTimePattern(Locale.getDefault(), "EEEdMMM"), Locale.getDefault()))
        val span = lumenDuration(SleepSummary.of(night).asleepMin.toDouble())
        val g = gap
        when {
            // Before the verdict is read (or with no need to hold it against) the line names the night alone.
            g == null -> "$lead · $span"
            g == 0 -> stringResource(R.string.lumen_need_met, lead, span)
            g > 0 -> stringResource(R.string.lumen_need_over, lead, span, lumenDuration(g.toDouble()))
            else -> stringResource(R.string.lumen_need_short, lead, span, lumenDuration(-g.toDouble()))
        }
    }
    Row(Modifier.fillMaxWidth().background(colors.rest.copy(alpha = 0.09f), shape)
            .border(0.5.dp, colors.rest.copy(alpha = 0.2f), shape).clickable(role = Role.Button) { open = true }
            .semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp)) {
        LumenGlyph(LumenGlyphKind.Moon, 19.dp, colors.rest)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(headline, style = lumenSans(LumenMetrics.footnote), color = LumenPalette.inkSoft)
            if (night != null) {
                Text(stringResource(R.string.lumen_deep_rem, lumenDuration(m["deep"] ?: 0.0), lumenDuration(m["rem"] ?: 0.0)),
                     style = lumenSans(LumenMetrics.caption), color = LumenPalette.faint)
            }
        }
    }
    // The ring's own Rest, as the Sleep tile hands it on, so the page does not read "—" for the night this line names.
    if (open) LumenScorePage(com.noop.core.CoreScoreDay.Kind.Rest, viewModel, LocalLumenRings.current.rest) { open = false }
}

// MARK: - The coach

/** "Ask the coach": the coach's symbol, a title and one line, opening the conversation (iOS `LumenCoachCard`). */
@Composable
internal fun LumenCoachCard(nav: LumenNav) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().lumenCard(LumenMetrics.panelRadius)
            .clickable(role = Role.Button) { nav.openDest(MoreDest.Coach) }
            .semantics(mergeDescendants = true) {}.padding(20.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
        Icon(LumenPiece.Coach.icon, contentDescription = null, tint = LumenPalette.nightLight, modifier = Modifier.size(28.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(R.string.lumen_t_coach), style = lumenSans(20f, FontWeight.SemiBold), color = colors.text)
            Text(stringResource(R.string.lumen_coach_line), style = lumenSans(LumenMetrics.footnote), color = LumenPalette.copy)
        }
        LumenChevron(10.dp, LumenPalette.nightLight)
    }
}

// MARK: - Today's session

/**
 * "TODAY'S SESSION": the session recorded today, else today's planned routine, else a way to choose one (iOS
 * `LumenSessionCard`). The session is the one the workouts page lists, the routine the one the next-session card names.
 */
@Composable
internal fun LumenSessionCard(viewModel: AppViewModel, nav: LumenNav) {
    val colors = Forge.colors
    val workouts by viewModel.workouts.collectAsState()
    val today = LocalDate.now()
    val zone = remember { ZoneId.systemDefault() }
    val workout = remember(workouts, today) {
        workouts.filter { Instant.ofEpochSecond(it.endTs).atZone(zone).toLocalDate() == today }.maxByOrNull { it.endTs }
    }
    val routine = rememberLumenRoutine()?.takeIf { it.isNotEmpty() }
    val openWorkout = rememberWorkoutOpener(viewModel)
    val effort = rememberEffortFormat()
    val title = when {
        workout != null -> rememberSessionName(workout)
        routine != null -> routine
        else -> stringResource(R.string.lumen_choose_session)
    }
    val line = when {
        workout != null -> {
            val minutes = max(0L, workout.endTs - workout.startTs) / 60.0
            val strain = workout.strain
            if (strain != null) stringResource(R.string.lumen_session_line, lumenDuration(minutes),
                                               stringResource(R.string.forge_effort), effort(strain))
            else lumenDuration(minutes)
        }
        routine != null -> stringResource(R.string.lumen_planned_today)
        else -> stringResource(R.string.lumen_session_empty)
    }
    Row(Modifier.fillMaxWidth().lumenCard(LumenMetrics.panelRadius)
            .clickable(role = Role.Button) {
                when {
                    workout != null -> openWorkout(workout)
                    routine != null -> nav.openDest(MoreDest.Strength)
                    else -> nav.openTraining()
                }
            }
            .semantics(mergeDescendants = true) {}.padding(horizontal = 20.dp, vertical = 18.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            LumenSectionLabel(stringResource(R.string.lumen_t_session), colors.effort)
            Text(title, style = lumenSans(20f, FontWeight.SemiBold), color = colors.text, maxLines = 2)
            Text(line, style = lumenSans(LumenMetrics.footnote), color = LumenPalette.copy)
        }
        LumenChevron(10.dp, LumenPalette.faint)
    }
}

// MARK: - What today has cost

/**
 * "WHAT TODAY HAS COST": the day's burn so far, its resting and active parts as one bar, where the day is heading and
 * how much of it was measured (iOS `LumenEnergyCard`). The figures are the Energy card's (`CoreEnergyDetail.today`).
 */
@Composable
internal fun LumenEnergyCard() {
    val colors = Forge.colors
    val (summary, loaded) = rememberLumenEnergy()
    var open by remember { mutableStateOf(false) }
    val basalTone = colors.accent
    val activeTone = LumenPalette.blueLight
    val total = summary?.total
    Column(Modifier.fillMaxWidth().lumenCard(LumenMetrics.panelRadius).clickable(role = Role.Button) { open = true }
               .padding(start = LumenMetrics.cardPadding, end = LumenMetrics.cardPadding, top = 16.dp, bottom = 14.dp),
           verticalArrangement = Arrangement.spacedBy(11.dp)) {
        LumenSectionLabel(stringResource(R.string.lumen_t_energy))
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row(Modifier.heightIn(min = 40.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                Text(total?.let(::lumenGrouped) ?: "—", style = lumenFigure(40f, FontWeight.Thin).copy(letterSpacing = (-1.4).sp),
                     color = colors.text)
                if (total != null) Text("kcal", style = lumenSans(LumenMetrics.caption), color = LumenPalette.copy.copy(alpha = 0.82f),
                                        modifier = Modifier.padding(bottom = 6.dp))
            }
            if (total != null) {
                Text(stringResource(R.string.lumen_so_far_today), style = lumenSans(LumenMetrics.caption),
                     color = LumenPalette.copy.copy(alpha = 0.82f))
            } else if (loaded) {
                Text(stringResource(R.string.lumen_energy_empty), style = lumenSans(LumenMetrics.footnote), color = LumenPalette.copy)
            }
        }
        val basal = summary?.basal
        val active = summary?.active
        if (basal != null && active != null && basal + active > 0 && basal.isFinite() && active.isFinite()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(Modifier.fillMaxWidth().height(6.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    val bar = RoundedCornerShape(LumenMetrics.barRadius)
                    if (basal > 0) Box(Modifier.weight(basal.toFloat()).height(6.dp).background(basalTone, bar))
                    if (active > 0) Box(Modifier.weight(active.toFloat()).height(6.dp).background(activeTone, bar))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    LumenLegend(basalTone, stringResource(R.string.lumen_resting_kcal, lumenGrouped(basal)))
                    LumenLegend(activeTone, stringResource(R.string.lumen_active_kcal, lumenGrouped(active)))
                }
            }
        }
        val low = summary?.projectedLow
        val high = summary?.projectedHigh
        if (low != null && high != null) {
            Text(stringResource(R.string.lumen_heading, lumenGrouped(low), lumenGrouped(high)), style = lumenSans(LumenMetrics.caption),
                 color = LumenPalette.copy)
        }
        val overall = summary?.coverageOverall
        if (overall != null && overall.isFinite() && total != null) {
            Text(stringResource(R.string.lumen_measured, (overall * 100).roundToInt()), style = lumenSans(LumenMetrics.caption),
                 color = LumenPalette.copy.copy(alpha = 0.82f))
        }
    }
    if (open) LumenEnergyPage { open = false }
}

@Composable
private fun LumenLegend(color: Color, text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(7.dp).background(color, RoundedCornerShape(LumenMetrics.swatchRadius)))
        Text(text, style = lumenSans(LumenMetrics.eyebrow), color = LumenPalette.copy)
    }
}

// MARK: - The day so far

/**
 * The bpm axis of the day chart: the samples and the resting pulse with a little room, on fives, at least fifteen
 * tall and never upside down (iOS `LumenDayCard.domain`). Values that are not numbers are left out.
 */
internal fun lumenDayDomain(values: List<Double>): Pair<Double, Double> {
    val v = values.filter { it.isFinite() }
    val lo = floor(((v.minOrNull() ?: 50.0) - 2) / 5) * 5
    val hi = ceil(((v.maxOrNull() ?: 120.0) + 1) / 5) * 5
    val lower = max(30.0, lo)
    return lower to max(lower + 15, hi)
}

/**
 * "THE DAY SO FAR": the pulse from falling asleep last night to now, with the sleep and each session as bands, the
 * resting pulse as a dashed rule and the peak marked; under it resting, the lowest asleep and the peak, then one line
 * on stress (iOS `LumenDayCard`). The read is the day-heart card's own ([rememberDayHeart]), so the two cards can never
 * tell different days, and both read again on new data and at midnight.
 */
@Composable
internal fun LumenDayCard(viewModel: AppViewModel, nav: LumenNav) {
    val colors = Forge.colors
    val (data, read) = rememberDayHeart(viewModel)
    val allWorkouts by viewModel.workouts.collectAsStateWithLifecycle()
    var open by remember { mutableStateOf(false) }
    val d = data
    val summary = d?.summary
    val hasCurve = d != null && d.heart.size >= 2
    Column(Modifier.fillMaxWidth().lumenCard(LumenMetrics.ribbonRadius)
               .padding(start = LumenMetrics.cardPadding, end = LumenMetrics.cardPadding, top = 16.dp, bottom = 15.dp),
           verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.fillMaxWidth().clickable(role = Role.Button) { open = true },
               verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { LumenSectionLabel(stringResource(R.string.lumen_t_day)) }
                if (d != null) {
                    // From the window's start to now, the arrow drawn rather than written.
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(lumenClock(d.windowStart), style = lumenSans(LumenMetrics.caption), color = LumenPalette.faint)
                        Icon(Icons.AutoMirrored.Rounded.ArrowForward, null, tint = LumenPalette.faint, modifier = Modifier.size(12.dp))
                        Text(lumenClock(d.now), style = lumenSans(LumenMetrics.caption), color = LumenPalette.faint)
                    }
                }
            }
            when {
                hasCurve && d != null -> {
                    val spans = remember(allWorkouts, d.windowStart, d.now) {
                        workoutSpansOverlapping(allWorkouts.map { TimelineWorkoutSpan(it.startTs, it.endTs, it.sport) },
                                                d.windowStart..d.now)
                    }
                    val label = stringResource(R.string.lumen_day_chart)
                    val beats = remember(d) { d.heart.filter { it.bpm.isFinite() } }
                    val spots = remember(beats, d.gaps) { ForgeChartReadingMath.spots(beats.map { it.ts.toDouble() to it.bpm }, d.gaps) }
                    val reader = rememberChartReader(beats)
                    val clock = rememberClockFormatter()
                    val read = { i: Int -> spots.getOrNull(i)?.let {
                        ChartReading(it.value?.let { bpm -> "${bpm.roundToInt()} bpm" }.orEmpty(),
                                     java.time.Instant.ofEpochSecond(it.at.toLong()).atZone(java.time.ZoneId.systemDefault()).format(clock), it.note)
                    } }
                    val axis = with(LocalDensity.current) { 30.dp.toPx() }
                    val x0 = d.windowStart.toDouble()
                    val length = max(d.now.toDouble(), x0 + 3_600) - x0
                    val (lo, hi) = remember(d) { lumenDayDomain(d.heart.map { it.bpm } + listOfNotNull(d.summary?.restingBpm)) }
                    ForgeChartReadout(reader, spots.indexOfLast { it.point != null }.takeIf { it >= 0 }, ink = colors.text, quiet = LumenPalette.copy, reading = read)
                    LumenDayChart(d, spans, Modifier.fillMaxWidth().height(176.dp)
                        .forgeChartReading(reader, spots.size) { at, size -> ForgeChartReadingMath.spot(x0 + at.x / (size.width - axis) * length, spots) }
                        .forgeChartMark(reader) { i -> spots.getOrNull(i)?.let { spot ->
                            val top = 22.dp.toPx()
                            ChartMark(((size.width - axis) * (spot.at - x0) / length).toFloat(),
                                      spot.value?.let { (top + (size.height - top - 18.dp.toPx()) * (1 - (it - lo) / (hi - lo))).toFloat() },
                                      LumenPalette.dayArea)
                        } }
                        .forgeChartSteps(reader, spots.size, read)
                        .clearAndSetSemantics { contentDescription = label })
                    LumenDayStats(summary)
                }
                d != null -> Text(stringResource(R.string.lumen_day_empty), style = lumenSans(LumenMetrics.subhead), color = LumenPalette.copy)
                !read -> ForgeLinesLoading(2)
                else -> Text(stringResource(R.string.lumen_day_empty), style = lumenSans(LumenMetrics.subhead), color = LumenPalette.copy)
            }
        }
        if (hasCurve && summary != null && (summary.stressNow != null || summary.highStressMinutes > 0)) {
            Row(Modifier.fillMaxWidth().heightIn(min = 36.dp).clickable(role = Role.Button) { nav.openDest(MoreDest.Stress) }
                    .padding(top = 2.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.width(18.dp).height(6.dp).background(
                    Brush.horizontalGradient(listOf(LumenPalette.stressLow, LumenPalette.stressMedium, LumenPalette.stressHigh)),
                    RoundedCornerShape(LumenMetrics.swatchRadius)))
                Text(stringResource(R.string.lumen_t_stress_row), style = lumenSans(LumenMetrics.caption, FontWeight.SemiBold),
                     color = colors.text, maxLines = 1)
                summary.stressNow?.let { now ->
                    Text(stringResource(R.string.lumen_stress_now_word, StressBand.forScore(now).title), style = lumenSans(LumenMetrics.caption),
                         color = lumenStressColor(now), maxLines = 1)
                }
                if (summary.highStressMinutes > 0) {
                    Text(stringResource(R.string.lumen_high_for, lumenDuration(summary.highStressMinutes.toDouble())),
                         style = lumenSans(LumenMetrics.caption), color = LumenPalette.copy, maxLines = 1,
                         modifier = Modifier.weight(1f, fill = false))
                }
                Spacer(Modifier.weight(1f))
                LumenChevron()
            }
        }
    }
    if (open) LumenFullDayChart(viewModel) { open = false }
}

/** The day chart: bands, the resting rule, the area and line, the latest point and the peak, with both axes. */
@Composable
private fun LumenDayChart(d: DayHeartData, spans: List<TimelineWorkoutSpan>, modifier: Modifier) {
    val colors = Forge.colors
    val zone = remember { ZoneId.systemDefault() }
    val summary = d.summary
    val (lo, hi) = remember(d) { lumenDayDomain(d.heart.map { it.bpm } + listOfNotNull(summary?.restingBpm)) }
    val x0 = d.windowStart.toDouble()
    val x1 = max(d.now.toDouble(), x0 + 3_600)
    val ticks = remember(d.windowStart, d.now) { chartTimeTicks(d.windowStart, x1.toLong(), zone) }
    val yStep = remember(lo, hi) { lumenNiceStep((hi - lo) / 3) }
    val yTicks = remember(lo, hi, yStep) {
        generateSequence(ceil(lo / yStep) * yStep) { it + yStep }.takeWhile { it <= hi }.toList()
    }
    val peak = summary?.let { s -> s.peakBpm?.let { b -> s.peakTs?.let { it to b } } }
        ?.takeIf { (ts, _) -> spans.none { ts >= it.start && ts <= it.end } }
    val restTone = colors.rest
    val effortTone = colors.effort
    val labelStyle = lumenSans(LumenMetrics.eyebrow)
    BoxWithConstraints(modifier) {
        val topPad = 22.dp
        val axisRight = 30.dp
        val axisBottom = 18.dp
        val plotW = maxWidth - axisRight
        val plotH = maxHeight - topPad - axisBottom
        fun xDp(ts: Double): Dp = plotW * ((ts - x0) / (x1 - x0)).coerceIn(0.0, 1.0).toFloat()
        fun yDp(bpm: Double): Dp = topPad + plotH * (1 - ((bpm - lo) / (hi - lo)).coerceIn(0.0, 1.0)).toFloat()
        val sleep = d.sleep
        Canvas(Modifier.matchParentSize()) {
            val pw = plotW.toPx()
            val top = topPad.toPx()
            val ph = plotH.toPx()
            fun px(ts: Double) = (pw * ((ts - x0) / (x1 - x0)).coerceIn(0.0, 1.0)).toFloat()
            fun py(bpm: Double) = (top + ph * (1 - ((bpm - lo) / (hi - lo)).coerceIn(0.0, 1.0))).toFloat()
            // The grid at the bpm ticks.
            yTicks.forEach { v ->
                drawLine(LumenPalette.white.copy(alpha = 0.05f), Offset(0f, py(v)), Offset(pw, py(v)), 0.5.dp.toPx())
            }
            fun band(from: Double, to: Double, tint: Color) {
                val a = px(from); val b = px(to)
                if (b <= a) return
                drawRect(Brush.verticalGradient(listOf(tint.copy(alpha = 0.22f), tint.copy(alpha = 0.04f)), top, top + ph),
                         Offset(a, top), Size(b - a, ph))
                drawRect(tint.copy(alpha = 0.9f), Offset(a, top), Size(b - a, max(1f, ph * 0.012f)))
            }
            if (sleep != null) band(sleep.first.toDouble(), min(sleep.last.toDouble(), x1), restTone)
            spans.forEach { band(it.start.toDouble(), max(it.end, it.start + 600).toDouble(), effortTone) }
            summary?.restingBpm?.takeIf { it.isFinite() }?.let { r ->
                drawLine(LumenPalette.white.copy(alpha = 0.22f), Offset(0f, py(r)), Offset(pw, py(r)), 1.dp.toPx(),
                         pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())))
            }
            val beats = d.heart.filter { it.bpm.isFinite() }
            val points = beats.map { Offset(px(it.ts.toDouble()), py(it.bpm)) }
            if (points.size >= 2) {
                // One line per unbroken run of readings; a short silence is dashed, a longer one stays empty.
                val times = beats.map { it.ts.toDouble() }
                val stretches = ForgeChartReadingMath.stretches(times, d.gaps)
                points.indices.groupBy { stretches[it] }.values.filter { it.size > 1 }.forEach { run ->
                    val line = monotonePath(run.map { points[it] })
                    val area = Path().apply {
                        addPath(line)
                        lineTo(points[run.last()].x, top + ph); lineTo(points[run.first()].x, top + ph); close()
                    }
                    drawPath(area, Brush.verticalGradient(listOf(LumenPalette.dayArea.copy(alpha = 0.16f), LumenPalette.dayArea.copy(alpha = 0f)),
                                                          top, top + ph))
                    drawPath(line, Brush.verticalGradient(LumenPalette.dayLine, top, top + ph),
                             style = Stroke(ForgeChart.line.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                }
                forgeEstimated(d.gaps, times, points, LumenPalette.dayArea)
                forgeEndPoint(points.last(), LumenPalette.dayArea, colors.surface)
            }
            peak?.let { (ts, bpm) -> drawCircle(effortTone, 2.6.dp.toPx(), Offset(px(ts.toDouble()), py(bpm))) }
        }
        // The band symbols over each band's top edge.
        if (sleep != null) {
            val mid = (sleep.first + min(sleep.last.toDouble(), x1)) / 2
            Icon(Icons.Rounded.Bedtime, null, tint = LumenPalette.nightLight,
                 modifier = Modifier.offset(x = xDp(mid) - 7.dp, y = topPad - 19.dp).size(14.dp))
        }
        spans.forEach { s ->
            val mid = (s.start + max(s.end, s.start + 600)) / 2.0
            Icon(sportIcon(s.sport), null, tint = effortTone, modifier = Modifier.offset(x = xDp(mid) - 7.dp, y = topPad - 19.dp).size(14.dp))
        }
        summary?.restingBpm?.takeIf { it.isFinite() }?.let { r ->
            Text(stringResource(R.string.lumen_resting_bpm, r.roundToInt()), style = labelStyle, color = LumenPalette.faint,
                 modifier = Modifier.align(Alignment.TopEnd).offset(x = -axisRight, y = yDp(r) + 1.dp))
        }
        peak?.let { (ts, bpm) ->
            Text(bpm.roundToInt().toString(), style = labelStyle.copy(fontWeight = FontWeight.SemiBold), color = effortTone,
                 modifier = Modifier.offset(x = xDp(ts.toDouble()) + 5.dp, y = yDp(bpm) - 8.dp))
        }
        yTicks.forEach { v ->
            Text(v.roundToInt().toString(), style = labelStyle, color = LumenPalette.faint,
                 modifier = Modifier.offset(x = plotW + 4.dp, y = yDp(v) - 8.dp))
        }
        ticks.forEach { (ts, text) ->
            Text(text, style = labelStyle, color = LumenPalette.faint, maxLines = 1,
                 modifier = Modifier.offset(x = (xDp(ts.toDouble()) - 12.dp).coerceAtLeast(0.dp), y = maxHeight - axisBottom + 2.dp))
        }
    }
}

/** A round axis step near [raw]: 1, 2, 2.5 or 5 times a power of ten, at least 5 bpm. */
internal fun lumenNiceStep(raw: Double): Double {
    if (!raw.isFinite() || raw <= 0) return 5.0
    val p = Math.pow(10.0, floor(Math.log10(raw)))
    val step = listOf(1.0, 2.0, 2.5, 5.0, 10.0).map { it * p }.first { it >= raw }
    return max(5.0, step)
}

/** Resting, the lowest asleep and the peak with its time, under the day chart. */
@Composable
private fun LumenDayStats(summary: com.noop.core.CoreForgeDisplay.DaySummary?) {
    val items = listOf(
        Triple(stringResource(R.string.lumen_resting), summary?.restingBpm, null as String?),
        Triple(stringResource(R.string.lumen_asleep_low), summary?.asleepLowBpm, null),
        Triple(stringResource(R.string.lumen_peak), summary?.peakBpm, summary?.peakTs?.let { lumenClock(it) }),
    )
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        items.forEachIndexed { i, (label, value, note) ->
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(label, style = lumenSans(LumenMetrics.eyebrow), color = LumenPalette.copy)
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(value?.takeIf { it.isFinite() }?.roundToInt()?.toString() ?: "—", style = lumenFigure(LumenMetrics.title3),
                         color = Forge.colors.text)
                    Text(note ?: "bpm", style = lumenSans(LumenMetrics.eyebrow), color = LumenPalette.faint,
                         modifier = Modifier.padding(bottom = 4.dp))
                }
            }
            if (i < items.size - 1) {
                Box(Modifier.padding(end = 10.dp).width(0.5.dp).height(28.dp).background(LumenPalette.white.copy(alpha = 0.06f)))
            }
        }
    }
}
