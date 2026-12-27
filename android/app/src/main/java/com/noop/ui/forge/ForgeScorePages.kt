package com.noop.ui.forge

import androidx.compose.ui.semantics.clearAndSetSemantics
import com.noop.core.ChartFigure
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreRead
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.EffortScale
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.legibleText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Locale
import kotlin.math.roundToInt

/*
 * Fork (DX23876), Forge parity 2026-11: the new design's Effort and Rest pages, as iOS's `ForgeEffortDetailView` and
 * `ForgeRestDetailView` (ForgeScoreDetailViews.swift): the ring with its verdict, the sentence, why it is what it is,
 * the last 14 days with History one tap away, and how the score is made. Today's rings open them in the new design.
 */

/** Today's Effort target in stored 0 to 100 units from the morning's Charge, as iOS's `effortTargetStored`. */
internal fun effortTargetStored(charge: Double?): ClosedFloatingPointRange<Double>? =
    com.noop.ui.optimalStrainRange(charge)?.let { (it.low * 100.0 / 21)..(it.high * 100.0 / 21) }

@Composable
internal fun ScorePageHead(title: String, overline: String?, onBack: () -> Unit) {
    PageTitle(title, onBack)
    // On a page that can be turned to another day the bar names the day, so an overline saying the same is left out.
    val day = LocalForgeScoreDay.current
    if (overline != null && overline != day?.title) {
        Text(overline, style = Forge.type.subhead, color = Forge.sceneInk.secondary,
             modifier = Modifier.padding(start = ForgeMetrics.space4))
    }
    day?.let { ForgeScoreDayBar(it) }
}

/** The score's ring with its verdict in the score's colour under it and the page's sentence, centred. */
@Composable
internal fun ScoreHero(value: Double?, tint: Color, metric: OrganicMetric, verdict: String?, name: String, sentence: String?,
                      format: ((Double) -> String)? = null) {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        if (format != null) OrganicRing(value, tint, 170.dp, metric, format = format) else OrganicRing(value, tint, 170.dp, metric)
        Spacer(Modifier.height(ForgeMetrics.space3))
        Text(verdict?.replaceFirstChar { it.titlecase(Locale.getDefault()) } ?: name,
             style = Forge.type.title2.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleText())
        sentence?.let {
            Spacer(Modifier.height(ForgeMetrics.space2))
            Text(it, style = Forge.type.body, color = Forge.colors.text, textAlign = TextAlign.Center)
        }
    }
}

/**
 * "Last 14 days" as iOS's `ForgeDailyChart`: the title with History beside it, one mark per day (bars or a line),
 * an optional band per day behind them, the score on the right and the weekday under each mark.
 */
@Composable
internal fun ScoreDailyChart(points: List<Pair<String, Double>>, maxValue: Double, tint: Color, bars: Boolean,
                             bands: List<ClosedFloatingPointRange<Double>?> = emptyList(), caption: String? = null,
                             loading: Boolean = false, title: String? = null,
                             onHistory: (() -> Unit)? = null) {
    val colors = Forge.colors
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            ForgeSectionLabel(title ?: stringResource(R.string.forge_sp_last14), style = Forge.type.title2, color = Forge.sceneInk.text,
                 modifier = Modifier.weight(1f))
            if (onHistory != null) Text(stringResource(R.string.forge_sp_history), style = Forge.type.subhead, color = colors.accent,
                                        modifier = Modifier.clickable(role = Role.Button, onClick = onHistory).padding(4.dp))
        }
        ForgeCard(Modifier.fillMaxWidth()) {
            if (loading && points.size < 2) {
                ForgeLinesLoading()
                return@ForgeCard
            }
            if (points.size < 2) {
                com.noop.core.CoreCharts.missing(com.noop.core.CoreCharts.Need.DAYS, points.size, 2)?.let { MetricMissing(it) }
                    ?: Text(stringResource(R.string.forge_sp_not_enough), style = Forge.type.body, color = colors.textSecondary)
                return@ForgeCard
            }
            val curve = rememberDaysCurve(points, com.noop.core.CoreCharts.Window(points.first().first, points.last().first, false),
                                          if (bars) com.noop.core.CoreCharts.Kind.DAILY_TOTAL else com.noop.core.CoreCharts.Kind.DAILY)
            val byDay = points.mapIndexedNotNull { i, p -> bands.getOrNull(i)?.let { p.first to it } }.toMap()
            ForgeDaysChart(curve, scoreLook(maxValue, bars), tint, stringResource(R.string.forge_sp_last14), 150.dp, bands = byDay)
            caption?.let {
                Spacer(Modifier.height(ForgeMetrics.space2))
                Text(it, style = Forge.type.footnote, color = colors.textSecondary)
            }
        }
    }
}

/** A score's fixed scale and how it is written. */
private fun scoreLook(maxValue: Double, bars: Boolean): DaysLook {
    val whoop = maxValue <= 21
    fun write(v: Double) = String.format(Locale.getDefault(), if (whoop) "%.1f" else "%.0f", v)
    return DaysLook(0.0, maxValue, if (whoop) listOf(0.0, 7.0, 14.0, 21.0) else listOf(0.0, 50.0, 100.0), bars,
                    axis = { it.roundToInt().toString() }, said = ::write, figure = ChartFigure.Number(if (whoop) 1 else 0))
}

/**
 * A score's days in the shared frame (iOS `ForgeScoreTrend`): the span, the arrows, the chart and its large view, with
 * History beside the title.
 */
@Composable
internal fun ForgeScoreTrend(title: String, points: List<Pair<String, Double>>, maxValue: Double, tint: Color, bars: Boolean,
                             bands: Map<String, ClosedFloatingPointRange<Double>> = emptyMap(), caption: String? = null,
                             loading: Boolean = false, onHistory: () -> Unit) {
    val state = rememberMetricSpan()
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            ForgeSectionLabel(title, style = Forge.type.title2, color = Forge.sceneInk.text, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.forge_sp_history), style = Forge.type.subhead, color = Forge.colors.accent,
                 modifier = Modifier.clickable(role = Role.Button, onClick = onHistory).padding(4.dp))
        }
        if (points.size < 2) ForgeCard(Modifier.fillMaxWidth()) {
            if (loading) ForgeLinesLoading()
            else com.noop.core.CoreCharts.missing(com.noop.core.CoreCharts.Need.DAYS, points.size, 2)?.let { MetricMissing(it) }
        } else ForgeDaysTrend(points, state, if (bars) com.noop.core.CoreCharts.Kind.DAILY_TOTAL else com.noop.core.CoreCharts.Kind.DAILY,
                              remember(maxValue, bars) { scoreLook(maxValue, bars) }, tint, title, bands = bands) {
            caption?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
        }
    }
}

/** The score against its usual, in one sentence under the ring. */
@Composable
internal fun ScoreUsual(points: List<Pair<String, Double>>, key: String, format: (Double) -> String) {
    rememberUsual(points, key, format = format)?.let {
        Text(it, style = Forge.type.body, color = Forge.sceneInk.secondary, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
    }
}

/** "How X is made": a heading and one short paragraph, as iOS's `ForgeExplainer`. */
@Composable
internal fun ScoreExplainer(title: String, text: String, picture: ExplainedScore? = null, onCard: Boolean = false) {
    // iOS `ForgeExplainer`: the score's inputs drawn above its title and text.
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        picture?.let { ExplainerScoreInputs(it) }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            ForgeSectionLabel(title, style = Forge.type.title2, color = if (onCard) Forge.colors.text else Forge.sceneInk.text)
            Text(text, style = Forge.type.body, color = if (onCard) Forge.colors.textSecondary else Forge.sceneInk.secondary)
        }
    }
}

/** A driver as it is read aloud: its points, its value and the usual, and which way it moved the score (iOS
 *  `driverAccessibilityLabel`). */
@Composable
private fun driverSpoken(label: String, points: Int, value: String, usual: String?): String {
    val moved = when {
        points == 0 -> StudioText.t("no change")
        points == 1 -> StudioText.t("up 1 point")
        points > 1 -> StudioText.t("up %lld points", points)
        points == -1 -> StudioText.t("down 1 point")
        else -> StudioText.t("down %lld points", -points)
    }
    val verdict = when { points > 0 -> StudioText.t("helps"); points < 0 -> StudioText.t("holds back"); else -> StudioText.t("neutral") }
    return if (usual == null) StudioText.t("%@: %@. %@. %@.", label, moved, value, verdict)
    else StudioText.t("%@: %@. %@, %@. %@.", label, moved, value, usual, verdict)
}

/** One "Why N?" row, as iOS's `ForgeWhyRow`: the factor, its value, its direction, the 0 to 100 track with the usual. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun WhyRow(label: String, value: String, delta: Int, usual: String?, track: Pair<Double, Double?>?,
                   band: ClosedFloatingPointRange<Double>? = null, spoken: String? = null) {
    // iOS `ForgeWhyRow`: the factor, its value and which way it moved the score in words, then a track with the usual
    // range as a band, the usual value as a mark and last night as a ringed dot.
    val colors = Forge.colors
    val dot = when { delta > 0 -> colors.charge; delta < 0 -> colors.effort; else -> colors.textSecondary }
    Column(Modifier.fillMaxWidth().padding(vertical = 12.dp).then(
               if (spoken == null) Modifier.semantics(mergeDescendants = true) { }
               else Modifier.clearAndSetSemantics { contentDescription = spoken }),
           verticalArrangement = Arrangement.spacedBy(6.dp)) {
        // The factor and what it did on one line, the figure and the usual range under it (iOS). One long word that does
        // not fit beside it ("Herzfrequenzvariabilität") takes the line to itself instead of breaking in the middle.
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            ForgeDirection(delta)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(value, style = Forge.type.bodyNumber.copy(fontWeight = FontWeight.SemiBold), color = colors.text, maxLines = 1)
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(usual.orEmpty(), style = Forge.type.footnote, color = colors.textSecondary, textAlign = TextAlign.End,
                 modifier = Modifier.weight(1f))
        }
        track?.let { (v, u) ->
            Canvas(Modifier.fillMaxWidth().height(14.dp)) {
                val h = 6.dp.toPx(); val cy = size.height / 2
                drawRoundRect(colors.inset, Offset(0f, cy - h / 2), Size(size.width, h), CornerRadius(h / 2, h / 2))
                band?.let { b ->
                    val bh = 10.dp.toPx()
                    val x0 = (size.width * (b.start / 100)).toFloat().coerceIn(0f, size.width - 6.dp.toPx())
                    val bw = (size.width * ((b.endInclusive - b.start) / 100)).toFloat().coerceAtLeast(6.dp.toPx())
                    drawRoundRect(colors.charge.copy(alpha = 0.22f), Offset(x0, cy - bh / 2), Size(bw, bh), CornerRadius(bh / 2, bh / 2))
                }
                u?.let { drawRoundRect(colors.charge.copy(alpha = 0.55f), Offset((size.width * (it / 100)).toFloat() - 1.5f, 0f),
                                       Size(3.dp.toPx(), size.height), CornerRadius(1.5f, 1.5f)) }
                val x = (size.width * (v / 100)).toFloat().coerceIn(7.dp.toPx(), size.width - 7.dp.toPx())
                drawCircle(colors.surfaceTop, 7.dp.toPx(), Offset(x, cy)); drawCircle(dot, 5.dp.toPx(), Offset(x, cy))
                // The direction as a mark inside the dot too, not by colour alone (Forge round 2026-12-17), as iOS.
                val a = 2.dp.toPx(); val sw = 1.2.dp.toPx()
                when {
                    delta > 0 -> { drawLine(colors.surfaceTop, Offset(x - a, cy + a / 2), Offset(x, cy - a / 2), sw)
                                   drawLine(colors.surfaceTop, Offset(x, cy - a / 2), Offset(x + a, cy + a / 2), sw) }
                    delta < 0 -> { drawLine(colors.surfaceTop, Offset(x - a, cy - a / 2), Offset(x, cy + a / 2), sw)
                                   drawLine(colors.surfaceTop, Offset(x, cy + a / 2), Offset(x + a, cy - a / 2), sw) }
                    else -> drawLine(colors.surfaceTop, Offset(x - a, cy), Offset(x + a, cy), sw)
                }
            }
        }
    }
}

/** A day's sessions on the Effort page. Each opens itself, as iOS's rows push `ForgeRoute.workout` (`ForgeDayWorkoutRow`). */
@Composable
internal fun ForgeDayWorkouts(rows: List<com.noop.data.WorkoutRow>, format: (Double) -> String,
                              onOpen: (com.noop.data.WorkoutRow) -> Unit) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        val clock = rememberClockFormatter()
        rows.forEachIndexed { i, row ->
            if (i > 0) Box(Modifier.fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
            val minutes = ((row.durationS ?: (row.endTs - row.startTs).toDouble()) / 60).toInt()
            // Each session opens itself, as iOS's rows push `ForgeRoute.workout`.
            Row(Modifier.fillMaxWidth().clickable(role = androidx.compose.ui.semantics.Role.Button) { onOpen(row) }
                    .padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(rememberSessionName(row), style = Forge.type.body, color = colors.text)
                    Text(stringResource(R.string.forge_pair_words,
                                        java.time.Instant.ofEpochSecond(row.startTs).atZone(ZoneId.systemDefault()).format(clock),
                                        durationWords(minutes)),
                         style = Forge.type.footnote, color = colors.textSecondary)
                }
                row.strain?.let { s ->
                    Column(horizontalAlignment = Alignment.End) {
                        Text(format(s), style = Forge.type.headline, color = colors.text)
                        Text(stringResource(R.string.forge_effort), style = Forge.type.caption, color = colors.textSecondary)
                    }
                }
            }
        }
    }
}

/** The new design's Effort page (iOS `ForgeEffortDetailView`). */
@Composable
internal fun ForgeEffortPage(viewModel: AppViewModel, effortStored: Double?, charge: Double?, onBack: () -> Unit,
                             onHistory: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val scale = remember { UnitPrefs.effortScale(context) }
    val format = rememberEffortFormat()
    val max = if (scale == EffortScale.WHOOP) 21.0 else 100.0
    fun shown(v: Double) = UnitFormatter.effortValue(v, scale)
    fun whole(v: Double) = shown(v).roundToInt().toString()
    val target = todayEffortTarget(charge)
    val workouts by viewModel.workouts.collectAsState()
    var openWorkout by remember { mutableStateOf<com.noop.data.WorkoutRow?>(null) }
    openWorkout?.let { row -> ForgeWorkoutDetail(vm = viewModel, row = row, onDismiss = { openWorkout = null }) }
    val today = LocalDate.now(ZoneId.systemDefault())
    val todays = workouts.filter { java.time.Instant.ofEpochSecond(it.startTs).atZone(ZoneId.systemDefault()).toLocalDate() == today }
        .sortedByDescending { it.startTs }
    val workoutsRead by viewModel.workoutsRead.collectAsState()
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    // The score pages open on what they read last (`ForgeTabCache`) and read again behind it, as iOS draws them
    // from the daily rows in memory, so the chart does not pop in.
    val daysKey = "score.effort.days.${viewModel.activeStrapId}.$today"
    val days by produceCachedState(daysKey, emptyList<Triple<String, Double, Double?>>(), coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val from = SCORES_FROM; val to = today.toString()
            val charges = CoreRead.series(CoreRead.Metric.Charge, from, to).associate { it.day to it.value }
            CoreRead.series(CoreRead.Metric.Effort, from, to).map { Triple(it.day, it.value, charges[it.day]) }
        }
    }
    val sentence = if (effortStored != null && target != null) {
        val res = when {
            effortStored < target.start -> R.string.forge_sp_below
            effortStored > target.endInclusive -> R.string.forge_sp_above
            else -> R.string.forge_sp_inside
        }
        stringResource(res, format(effortStored), whole(target.start), whole(target.endInclusive))
    } else null
    SettingsColumn {
        ScorePageHead(stringResource(R.string.forge_effort), stringResource(R.string.forge_sp_today), onBack)
        ScoreHero(effortStored, colors.effort, OrganicMetric.Effort,
                  // The target stands once on the page: in the sentence as soon as there is an Effort to place.
                  if (sentence != null) null else target?.let { stringResource(R.string.forge_sp_target, whole(it.start), whole(it.endInclusive)) },
                  stringResource(R.string.forge_effort), sentence, format)
        val trend = remember(days, scale) { days.map { it.first to shown(it.second) } }
        // The ring is today's; without an Effort yet nothing is said about yesterday's.
        if (days.lastOrNull()?.first == today.toString()) ScoreUsual(trend, "strain") { String.format(Locale.getDefault(), if (max <= 21) "%.1f" else "%.0f", it) }
        // A Lab switch adds rated strength sessions to Effort (decision 13): say so, with the way to it.
        ForgeEffortLabNote()
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            ForgeSectionLabel(effortStored?.let { stringResource(R.string.forge_sp_why, format(it)) } ?: stringResource(R.string.forge_sp_added),
                 style = Forge.type.title2, color = Forge.sceneInk.text)
            if (todays.isEmpty() && !workoutsRead) {
                ForgeLinesLoading(lines = 1)
            } else if (todays.isEmpty()) {
                Text(stringResource(R.string.forge_sp_no_workout), style = Forge.type.body, color = Forge.sceneInk.secondary)
            } else ForgeDayWorkouts(todays, format) { openWorkout = it }
        }
        ForgeScoreTrend(StudioText.t("Your days"), trend, max, colors.effort, bars = true,
                        bands = remember(days, scale) { days.mapNotNull { d -> effortTargetStored(d.third)?.let { d.first to shown(it.start)..shown(it.endInclusive) } }.toMap() },
                        caption = stringResource(R.string.forge_sp_band), loading = !ForgeTabCache.isRead(daysKey), onHistory = onHistory)
        MetricMeaning("strain") { ScoreExplainer(stringResource(R.string.forge_sp_effort_how), stringResource(R.string.forge_sp_effort_how_text), ExplainedScore.Effort, onCard = true) }
        Spacer(Modifier.height(ForgeMetrics.space6))
    }
}

/** The new design's Rest page (iOS `ForgeRestDetailView`), reading the Sleep tab's own night and model. */
@Composable
internal fun ForgeRestPage(viewModel: AppViewModel, rest: Double?, onBack: () -> Unit, onHistory: () -> Unit,
                           carriedCaption: String? = null) {
    val context = LocalContext.current
    val colors = Forge.colors
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val recentDays by viewModel.recentDays.collectAsState()
    // Opens on the night, model and chart this page read last (`ForgeTabCache`), as iOS's Rest page draws the model
    // the Sleep store already holds, and reads again behind them.
    val strap = viewModel.activeStrapId
    val night by produceCachedState<CoreRead.Night?>("score.rest.night.$strap", null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val now = System.currentTimeMillis() / 1000
            CoreRead.nights(now - 3 * 86_400, now + 86_400).maxByOrNull { it.endTs }
        }
    }
    val model by produceCachedState<com.noop.ui.SleepModel?>("score.rest.model.$strap", null, coreRevision, recentDays) {
        withContext(Dispatchers.IO) { runCatching { nightDetailModel(viewModel, recentDays) }.getOrNull() }
    }
    val daysKey = "score.rest.days.$strap.${LocalDate.now()}"
    val days by produceCachedState(daysKey, emptyList<Pair<String, Double>>(), coreRevision) {
        withContext(Dispatchers.IO) {
            val today = LocalDate.now()
            CoreRead.series(CoreRead.Metric.Rest, SCORES_FROM, today.toString()).map { it.day to it.value }
        }
    }
    val clock = rememberClockFormatter()
    SettingsColumn {
        // Whose night a carried Rest is, as the ring's line names it (`TodaySnapshot.restCarriedDay`).
        ScorePageHead(stringResource(R.string.forge_rest), carriedCaption ?: stringResource(R.string.forge_last_night), onBack)
        val sentence = night?.let { n ->
            val zone = ZoneId.systemDefault()
            StudioText.t("%@ asleep, %@ to %@", durationWords(SleepSummary.of(n).asleepMin),
                           java.time.Instant.ofEpochSecond(n.startTs).atZone(zone).format(clock),
                           java.time.Instant.ofEpochSecond(n.endTs).atZone(zone).format(clock))
        }
        ScoreHero(rest, colors.rest, OrganicMetric.Rest, rest?.let { stringResource(RestWord.of(it)) },
                  stringResource(R.string.forge_rest), sentence)
        ScoreUsual(days, "sleep_performance") { scorePercentText(it) }
        model?.let { m ->
            // Last night's efficiency as the Sleep tab reads it for the same night (`SleepShaped`), so the two
            // pages cannot disagree; the day rows only give the usual. Steadiness carries the Sleep tab's name.
            val nightEfficiency = night?.let { n ->
                val s = SleepSummary.of(n)
                if (s.inBedMin > 0 && hasStageMinutes(n)) s.asleepMin.toDouble() / s.inBedMin * 100 else null
            }
            val efficiency = nightEfficiency?.let { m.efficiency.copy(latest = it) } ?: m.efficiency
            val factors = listOf(stringResource(R.string.forge_sp_hours_need) to m.hoursVsNeeded,
                                 stringResource(R.string.forge_sl_efficiency) to efficiency,
                                 stringResource(R.string.forge_sl_steadiness) to m.consistency,
                                 stringResource(R.string.forge_sl_restorative) to m.restorative)
                .filter { !((it.second.latest ?: 0.0) == 0.0 && (it.second.typical ?: 0.0) == 0.0) }
            if (factors.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                ForgeSectionLabel(rest?.let { stringResource(R.string.forge_sp_why, scorePercentText(it)) } ?: stringResource(R.string.forge_sp_shaped),
                     style = Forge.type.title2, color = Forge.sceneInk.text)
                ForgeCard(Modifier.fillMaxWidth()) {
                    factors.forEachIndexed { i, (label, metric) ->
                        if (i > 0) Box(Modifier.fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
                        val latest = metric.latest; val typical = metric.typical
                        val delta = if (latest != null && typical != null) {
                            if (latest - typical >= 2) 1 else if (latest - typical <= -2) -1 else 0
                        } else 0
                        WhyRow(label, latest?.let { "${it.roundToInt()} %" } ?: "–", delta,
                               typical?.let { stringResource(R.string.forge_sp_usually, it.roundToInt()) },
                               latest?.let { it to typical })
                    }
                }
            }
        }
        ForgeScoreTrend(StudioText.t("Your nights"), days, 100.0, colors.rest, bars = false, loading = !ForgeTabCache.isRead(daysKey), onHistory = onHistory)
        MetricMeaning("sleep_performance") { ScoreExplainer(stringResource(R.string.forge_sp_rest_how), stringResource(R.string.forge_sp_rest_how_text), ExplainedScore.Rest, onCard = true) }
        Spacer(Modifier.height(ForgeMetrics.space6))
    }
}

/** The driver's name in the shared core (`ScoreDay.figure`). */
internal fun coreDriverName(label: com.noop.analytics.ChargeDriverLabel): String = when (label) {
    com.noop.analytics.ChargeDriverLabel.HEART_RATE_VARIABILITY -> "Heart rate variability"
    com.noop.analytics.ChargeDriverLabel.RESTING_HEART_RATE -> "Resting heart rate"
    com.noop.analytics.ChargeDriverLabel.RESPIRATORY_RATE -> "Respiratory rate"
    com.noop.analytics.ChargeDriverLabel.SKIN_TEMPERATURE -> "Skin temperature"
    com.noop.analytics.ChargeDriverLabel.SLEEP_QUALITY -> "Sleep quality"
}

/** The "Why N %?" card: each driver with its figure, its usual range and which way it moved the score. */
@Composable
internal fun ChargeDriversCard(drivers: List<com.noop.analytics.ChargeDriver>,
                               ranges: Map<com.noop.analytics.ChargeDriverLabel, com.noop.core.CoreChargeRange.Range>) {
    ForgeCard(Modifier.fillMaxWidth()) { ChargeDriverRows(drivers, ranges) }
}

/** The driver rows without a card of their own, as the Charge page and Today's timeline draw them. */
@Composable
internal fun ChargeDriverRows(drivers: List<com.noop.analytics.ChargeDriver>,
                              ranges: Map<com.noop.analytics.ChargeDriverLabel, com.noop.core.CoreChargeRange.Range>) {
    val colors = Forge.colors
    drivers.forEachIndexed { i, d ->
        if (i > 0) Box(Modifier.fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
        val range = ranges[d.label]
        val decimals = if (d.label == com.noop.analytics.ChargeDriverLabel.HEART_RATE_VARIABILITY ||
                           d.label == com.noop.analytics.ChargeDriverLabel.RESTING_HEART_RATE) 0 else 1
        val unit = when (d.label) {
            com.noop.analytics.ChargeDriverLabel.HEART_RATE_VARIABILITY -> " ms"
            com.noop.analytics.ChargeDriverLabel.RESTING_HEART_RATE -> " bpm"
            com.noop.analytics.ChargeDriverLabel.RESPIRATORY_RATE -> " /min"
            else -> " °C"
        }
        fun f(x: Double) = String.format(Locale.getDefault(), "%.${decimals}f", x)
        val usual = range?.let {
            stringResource(R.string.forge_ch_usually, stringResource(R.string.forge_ch_span, f(it.low), f(it.high)) + unit)
        }
        // The value as iOS's `ForgeToday.driverValue` words it: "/min" for breaths, "°C vs usual" for skin.
        val value = when (d.unit) {
            com.noop.analytics.ChargeDriverUnit.BREATHS_PER_MINUTE -> f(d.value) + " /min"
            // The third place this figure is printed, and the third that got it wrong: the
            // unit comes from the wearer's setting (`UnitFormatter.skinTempDeviation`), as
            // iOS's `ForgeToday.driverValue` has resolved it since #622.
            com.noop.analytics.ChargeDriverUnit.CELSIUS_DEVIATION ->
                stringResource(R.string.forge_ch_temp_vs_usual,
                               com.noop.ui.UnitFormatter.skinTempDeviation(
                                   d.value, com.noop.ui.UnitPrefs.temperature(LocalContext.current)))
            else -> driverValue(d)
        }
        WhyRow(driverLabel(d.label), value, d.deltaPoints.coerceIn(-1, 1), usual,
               range?.let { it.position to null }, range?.let { it.bandLow..it.bandHigh },
               spoken = driverSpoken(driverLabel(d.label), d.deltaPoints, value, usual))
    }
}

/** A whole percent in the wearer's locale ("82 %" or "82%"). */
internal fun scorePercentText(value: Double): String =
    java.text.NumberFormat.getPercentInstance(java.util.Locale.getDefault()).format(value.roundToInt() / 100.0)

/** The night the Charge ring shows with what moved its score: today's once scored, else the last scored one. */
internal class ChargeNight(val row: com.noop.data.DailyMetric?, val baselines: com.noop.analytics.ChargeBaselines.Resolved?,
                           val drivers: List<com.noop.analytics.ChargeDriver>,
                           val ranges: Map<com.noop.analytics.ChargeDriverLabel, com.noop.core.CoreChargeRange.Range>,
                           /** The nights gathered while Charge learns its baseline; null once it scores. */
                           val learnedNights: Int? = null)

/** One read of the drivers for the Charge page and Today's timeline, so the two name the same figures. */
@Composable
internal fun rememberChargeNight(viewModel: AppViewModel): ChargeNight {
    val context = LocalContext.current
    val inputs by viewModel.chargeBaselineInputs.collectAsState()
    val today by viewModel.today.collectAsState()
    val recent by viewModel.recentDays.collectAsState()
    val traits by viewModel.restTraits.collectAsState()
    val todayKey = LocalDate.now().toString()
    // The core says whether Charge is learning its baseline, as Today's ring asks it: after a recalibration no
    // earlier night stands in then (iOS `ChargeDisplay.resolve`).
    val revision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val snapshotKey = "score.charge.snapshot.$todayKey"
    val snapshot by produceCachedState<com.noop.core.CoreTodaySnapshot.Snapshot?>(snapshotKey, null, revision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            com.noop.core.CoreTodaySnapshot.read(context)
        }
    }
    val learnedNights = snapshot?.takeIf { it.chargeState == "calibrating" }?.calibratingNights
    // The row the ring reads: today's once scored, else the last scored night carried over.
    val row = today?.takeIf { it.recovery != null }
        ?: recent.lastOrNull { it.recovery != null && it.day <= todayKey }.takeIf { learnedNights == null }
    val baselines = remember(inputs, row) { row?.let { inputs?.resolve(it.day) } }
    // "Sleep quality" is the Rest the ring beside it shows, so the rows wait for it instead of opening on another.
    val snapshotRead = ForgeTabCache.isRead(snapshotKey)
    val ringRest = snapshot?.takeIf { it.restDay != null && it.restDay == row?.day }?.rest
    val drivers = remember(baselines, row, traits, ringRest, snapshotRead) {
        if (snapshotRead) com.noop.ui.recoveryChargeDrivers(baselines, row, traits, ringRest) else emptyList()
    }
    // Each driver's usual range from the nights before the shown one, read and placed by the shared core.
    val ranges by produceCachedState("score.charge.ranges.${viewModel.activeStrapId}.${row?.day}",
                                     emptyMap<com.noop.analytics.ChargeDriverLabel, com.noop.core.CoreChargeRange.Range>(), row, recent) {
        withContext(Dispatchers.IO) {
            val r = row ?: return@withContext emptyMap()
            val nights = recent.filter { it.day < r.day } + r
            fun figure(label: com.noop.analytics.ChargeDriverLabel, d: com.noop.data.DailyMetric): Double? = when (label) {
                com.noop.analytics.ChargeDriverLabel.HEART_RATE_VARIABILITY -> d.avgHrv
                com.noop.analytics.ChargeDriverLabel.RESTING_HEART_RATE -> d.restingHr?.toDouble()
                com.noop.analytics.ChargeDriverLabel.RESPIRATORY_RATE -> d.respRateBpm
                com.noop.analytics.ChargeDriverLabel.SKIN_TEMPERATURE -> d.skinTempDevC
                com.noop.analytics.ChargeDriverLabel.SLEEP_QUALITY -> null
            }
            CoreRead.open(context)
            com.noop.analytics.ChargeDriverLabel.entries.mapNotNull { label ->
                if (figure(label, r) == null) return@mapNotNull null
                com.noop.core.CoreChargeRange.of(coreDriverName(label), r.day,
                    nights.mapNotNull { n -> figure(label, n)?.let { n.day to it } })?.let { label to it }
            }.toMap()
        }
    }
    return remember(row, baselines, drivers, ranges, learnedNights) {
        ChargeNight(row, baselines, drivers, ranges, learnedNights.takeIf { row == null })
    }
}

/**
 * The new design's Charge page, as iOS `ForgeChargeDetailView`: the ring with its band word, today's Effort target,
 * "Why N %?" with how sure the breakdown is, each driver with its usual range (`DriverUsualRange` in the core) and
 * which way it moved the score, the coach's question, the last 14 days and how Charge is made. The drivers are the
 * ones the breakdown sheet and the ring are scored with (`recoveryChargeDrivers`), against the row the ring shows.
 */
@Composable
internal fun ForgeChargePage(viewModel: AppViewModel, onBack: () -> Unit, onHistory: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val night = rememberChargeNight(viewModel)
    val row = night.row
    val pct = row?.recovery
    val carried = row != null && row.day != LocalDate.now().toString()
    val (drivers, ranges) = night.drivers to night.ranges
    val tier = remember(night.baselines, row) { com.noop.ui.chargeConfidenceTier(night.baselines, row) }
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val daysKey = "score.charge.days.${viewModel.activeStrapId}.${LocalDate.now()}"
    val days by produceCachedState(daysKey, emptyList<Pair<String, Double>>(), coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val now = LocalDate.now()
            CoreRead.series(CoreRead.Metric.Charge, SCORES_FROM, now.toString()).map { it.day to it.value }
        }
    }
    val format = rememberEffortFormat()
    val scale = remember { UnitPrefs.effortScale(context) }
    fun whole(v: Double) = UnitFormatter.effortValue(v, scale).roundToInt().toString()
    val bandWord = pct?.let {
        stringResource(when (ChargeBand.of(it)) {
            ChargeBand.Depleted -> R.string.forge_cband_depleted; ChargeBand.Low -> R.string.forge_cband_low
            ChargeBand.Moderate -> R.string.forge_cband_moderate; ChargeBand.Primed -> R.string.forge_cband_primed
            ChargeBand.Peak -> R.string.forge_cband_peak
        })
    }
    val overline = if (carried && row != null) LocalDate.parse(row.day).format(
        java.time.format.DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(Locale.getDefault(), WEEKDAY_DAY_MONTH), Locale.getDefault()))
        else stringResource(R.string.forge_last_night)
    SettingsColumn {
        ScorePageHead(stringResource(R.string.forge_charge), overline, onBack)
        // The band's colour, as Today's ring draws the same figure (`chargeRing`, one resolver for both).
        ScoreHero(pct, pct?.let { colors.chargeRing(it) } ?: colors.charge, OrganicMetric.Charge, bandWord,
                  stringResource(R.string.forge_charge), null)
        ScoreUsual(days, "recovery") { scorePercentText(it) }
        // Only today's own Charge sets today's target; a carried one names its night above instead.
        val todayTarget = todayEffortTarget(if (carried) null else pct)
        todayTarget?.let { t ->
            Text(stringResource(R.string.forge_ch_target, whole(t.start), whole(t.endInclusive)),
                 style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.effort.legibleText(),
                 textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        }
        ForgeIllnessBlock(viewModel)
        if (drivers.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                ForgeSectionLabel(pct?.let { stringResource(R.string.forge_sp_why, scorePercentText(it)) } ?: stringResource(R.string.forge_sp_shaped),
                     style = Forge.type.title2, color = Forge.sceneInk.text, modifier = Modifier.weight(1f))
                ForgeBadgePill(stringResource(when (tier) {
                    com.noop.analytics.ScoreConfidence.CALIBRATING -> R.string.forge_ch_calibrating
                    com.noop.analytics.ScoreConfidence.BUILDING -> R.string.forge_ch_building
                    else -> R.string.forge_ch_reliable
                }), ForgeBadgeTone.Neutral)
            }
            ChargeDriversCard(drivers, ranges)
        } else night.learnedNights?.let { ChargeLearning(it) }
        // While the coach is on, the one question iOS offers here.
        if (com.noop.ui.BottomBarStyleStore.coachEnabled) {
            val select = LocalForgeTabSelect.current
            val prompt = stringResource(R.string.forge_ch_improve_prompt)
            Text(stringResource(R.string.forge_ch_improve), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.text, modifier = Modifier.background(colors.surfaceTop, CircleShape)
                     .clickable(role = androidx.compose.ui.semantics.Role.Button) {
                         com.noop.ui.CoachHandoff.pendingPrompt = prompt; onBack(); select(ForgeTab.Coach)
                     }.padding(horizontal = 14.dp, vertical = 10.dp))
        }
        ForgeScoreTrend(StudioText.t("Your days"), days, 100.0, colors.charge, bars = false, loading = !ForgeTabCache.isRead(daysKey), onHistory = onHistory)
        MetricMeaning("recovery") { ScoreExplainer(stringResource(R.string.forge_ch_how), stringResource(R.string.forge_ch_how_text), ExplainedScore.Charge, onCard = true) }
        Spacer(Modifier.height(ForgeMetrics.space6))
    }
}

/** Before the first Charge: how many of the nights it needs are there, and how many are to come. */
@Composable
internal fun ChargeLearning(nights: Int, onCard: Boolean = false) {
    val seed = com.noop.analytics.Baselines.minNightsSeed
    val left = (seed - nights).coerceAtLeast(0)
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(StudioText.t("Getting to know you, %lld of %lld nights", nights, seed),
             style = Forge.type.subhead, color = if (onCard) Forge.colors.textSecondary else Forge.sceneInk.secondary)
        Text(if (left == 1) StudioText.t("1 night to go") else StudioText.t("%lld nights to go", left),
             style = Forge.type.title2, color = if (onCard) Forge.colors.text else Forge.sceneInk.text)
    }
}

private const val WEEKDAY_DAY_MONTH = "EEEdMMM"

/** Before any reading there can be: a score page shows every day there is. */
private const val SCORES_FROM = "2000-01-01"
