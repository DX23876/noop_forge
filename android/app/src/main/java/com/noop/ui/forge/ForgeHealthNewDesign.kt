package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.remember
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.WbTwilight
import androidx.compose.material.icons.rounded.CompareArrows
import androidx.compose.material.icons.rounded.ShowChart
import androidx.compose.material.icons.rounded.HourglassBottom
import androidx.compose.material.icons.rounded.Book
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material.icons.rounded.Science
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.Alarm
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import kotlin.math.roundToInt
import com.noop.core.CoreRead
import com.noop.data.DailyMetric
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/*
 * Fork (DX23876), Forge parity 2026-11: the Health tab's Focus areas, their pages and "Your week in rings" in the new
 * design, rebuilt from iOS's `ForgeHealthView` and `ForgeFocusView`. A focus tile opens its measure in Explore, which
 * stands in for iOS's single-metric page.
 */

/** The six focus areas, as iOS's `ForgeFocusArea`, each with the Android pages that belong to it. */
internal enum class FocusArea(val titleRes: Int, val subRes: Int, val icon: ImageVector, val dests: List<MoreDest>) {
    Fitness(R.string.forge_hf_fitness, R.string.forge_hf_fitness_sub, Icons.Rounded.DirectionsRun,
            listOf(MoreDest.Cardio, MoreDest.Strength, MoreDest.TrainingLoad, MoreDest.Workouts)),
    Sleep(R.string.forge_hf_sleep, R.string.forge_hf_sleep_sub, Icons.Rounded.Bedtime, emptyList()),
    Vitals(R.string.forge_hf_vitals, R.string.forge_hf_vitals_sub, Icons.Rounded.Favorite,
           listOf(MoreDest.Health, MoreDest.Ecg, MoreDest.BeatRhythm, MoreDest.Live)),
    Body(R.string.forge_hf_body, R.string.forge_hf_body_sub, Icons.Rounded.Accessibility,
         listOf(MoreDest.Body, MoreDest.Food, MoreDest.Energy, MoreDest.Biomarkers)),
    Mind(R.string.forge_hf_mind, R.string.forge_hf_mind_sub, Icons.Rounded.Psychology,
         listOf(MoreDest.Stress, MoreDest.Breathe, MoreDest.Insights, MoreDest.Journal)),
    More(R.string.forge_hf_more, R.string.forge_hf_more_sub, Icons.Rounded.GridView,
         listOf(MoreDest.Explore, MoreDest.Compare)),
    ;

    @Composable
    fun tint(): Color = when (this) {
        Fitness -> Forge.colors.effort
        Sleep -> Forge.colors.rest
        Vitals -> Forge.colors.heart
        Body -> Forge.colors.charge
        Mind -> ForgeTokens.Color.systemTeal.resolve()
        More -> Forge.colors.textSecondary
    }
}

/** The focus areas as six tiles in two columns, as iOS's grid of `ForgeFocusTile`. */
@Composable
internal fun HealthFocusGrid(onOpen: (FocusArea) -> Unit) {
    val colors = Forge.colors
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        FocusArea.entries.chunked(2).forEach { pair ->
            Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                pair.forEach { area ->
                    val tint = area.tint()
                    // iOS's `ForgeFocusTile` value for value: 120 of content plus the card's 16 on each side, the
                    // symbol at 28, 12 to the title (callout, 16 semibold), 4 to the subtitle (footnote, 13).
                    ForgeCard(Modifier.weight(1f).heightIn(min = 152.dp).clickable(role = Role.Button) { onOpen(area) }) {
                        // The symbol alone in its colour, as iOS's focus tiles and Apple Health's category list (owner,
                        // 2026-11-28: a white symbol on a coloured square in every tile read as generated art).
                        Icon(area.icon, contentDescription = null, tint = tint, modifier = Modifier.size(28.dp))
                        Spacer(Modifier.height(ForgeMetrics.space3))
                        Text(stringResource(area.titleRes), style = Forge.type.body.copy(fontSize = 16.sp, fontWeight = FontWeight.SemiBold),
                             color = colors.text, maxLines = 2)
                        Spacer(Modifier.height(ForgeMetrics.space1))
                        Text(stringResource(area.subRes), style = Forge.type.footnote, color = colors.textSecondary, maxLines = 2)
                    }
                }
            }
        }
    }
}

/** One measure on a focus page: its series key and preferred source, as iOS's `ForgeFocusArea.metrics`. */
internal data class FocusMeasure(val key: String, val source: String, val titleRes: Int, val unit: String, val decimals: Int)

/** One entry under a focus page's tiles: a page or a tab, as iOS's `FocusLink`. */
private data class FocusLink(val titleRes: Int, val subRes: Int, val icon: androidx.compose.ui.graphics.vector.ImageVector,
                             val tint: Color, val dest: MoreDest? = null, val action: String? = null)

internal fun FocusArea.measures(): List<FocusMeasure> = when (this) {
    FocusArea.Fitness -> listOf(FocusMeasure("vo2max", "health-connect", R.string.forge_fm_vo2, "", 1),
        FocusMeasure("rhr", "my-whoop", R.string.forge_fm_rhr, "bpm", 0), FocusMeasure("hr_zones13_min", "my-whoop", R.string.forge_fm_zones, "min", 0),
        FocusMeasure("strength_min", "my-whoop", R.string.forge_fm_strength, "min", 0), FocusMeasure("steps", "my-whoop", R.string.forge_fm_steps, "", 0),
        FocusMeasure("strain", "my-whoop", R.string.forge_fm_effort, "/100", 1))
    FocusArea.Sleep -> listOf(FocusMeasure("sleep_performance", "my-whoop", R.string.forge_fm_rest, "%", 0),
        FocusMeasure("sleep_total_min", "my-whoop", R.string.forge_fm_asleep, "min", 0),
        FocusMeasure("sleep_consistency", "my-whoop", R.string.forge_fm_consistency, "%", 0),
        FocusMeasure("sleep_debt_min", "my-whoop", R.string.forge_fm_debt, "min", 0),
        FocusMeasure("restorative_min", "my-whoop", R.string.forge_fm_restorative, "min", 0),
        FocusMeasure("sleep_efficiency", "my-whoop", R.string.forge_fm_efficiency, "%", 0))
    FocusArea.Vitals -> listOf(FocusMeasure("hrv", "my-whoop", R.string.forge_fm_hrv, "ms", 0),
        FocusMeasure("rhr", "my-whoop", R.string.forge_fm_rhr, "bpm", 0), FocusMeasure("spo2", "my-whoop", R.string.forge_fm_spo2, "%", 0),
        FocusMeasure("resp_rate", "my-whoop", R.string.forge_fm_resp, "/min", 1), FocusMeasure("skin_temp", "my-whoop", R.string.forge_fm_skin, "°C", 1),
        FocusMeasure("avg_hr", "my-whoop", R.string.forge_fm_avg_hr, "bpm", 0))
    FocusArea.Body -> listOf(FocusMeasure("weight", "noop-weight", R.string.forge_fm_weight, "kg", 1),
        FocusMeasure("body_fat", "apple-health", R.string.forge_fm_body_fat, "%", 1),
        FocusMeasure("lean_mass", "apple-health", R.string.forge_fm_lean, "kg", 1),
        FocusMeasure("calories_in", "nutrition-csv", R.string.forge_fm_cal_in, "kcal", 0),
        FocusMeasure("active_kcal", "apple-health", R.string.forge_fm_active, "kcal", 0))
    FocusArea.Mind -> listOf(FocusMeasure("stress", "my-whoop", R.string.forge_fm_stress, "/3", 1),
        FocusMeasure("mood", "noop-mood", R.string.forge_fm_mood, "/5", 0))
    FocusArea.More -> emptyList()
}

/** A focus value as iOS's `ForgeFocusView.format`: minutes as h:mm, a change in skin temperature with its sign. */
internal fun focusValue(v: Double, m: FocusMeasure, system: com.noop.ui.UnitSystem): String {
    if (m.unit == "min") { val t = v.roundToInt(); return "%d:%02d".format(t / 60, t % 60) }
    // Grouped as the reader's locale writes numbers ("10.445" steps), as iOS's `.number` format does.
    val text = java.text.NumberFormat.getNumberInstance(Locale.getDefault()).apply {
        val places = if (m.unit == "/100") 0 else m.decimals
        minimumFractionDigits = places; maximumFractionDigits = places
    }.format(if (m.unit == "kg") com.noop.ui.UnitFormatter.mass(v, system) else v)
    return if (m.key == "skin_temp" && v >= 0 && v < 20) "+$text" else text
}

internal fun focusUnit(m: FocusMeasure, system: com.noop.ui.UnitSystem): String = when (m.unit) {
    "min" -> "h"; "/100" -> ""; "kg" -> com.noop.ui.UnitFormatter.massUnit(system); else -> m.unit }

@Composable
private fun focusLinks(area: FocusArea, context: android.content.Context): List<FocusLink> {
    val c = Forge.colors
    val red = ForgeTokens.Color.systemRed.resolve(); val pink = ForgeTokens.Color.systemPink.resolve()
    val teal = ForgeTokens.Color.systemTeal.resolve(); val orange = ForgeTokens.Color.systemOrange.resolve()
    val blue = ForgeTokens.Color.systemBlue.resolve(); val yellow = ForgeTokens.Color.systemYellow.resolve()
    val I = androidx.compose.material.icons.Icons.Rounded
    return when (area) {
        FocusArea.Fitness -> listOf(FocusLink(R.string.forge_fl_cardio, R.string.forge_fl_cardio_sub, I.DirectionsRun, c.effort, MoreDest.Cardio),
            FocusLink(R.string.forge_fl_strength, R.string.forge_fl_strength_sub, androidx.compose.material.icons.Icons.Rounded.FitnessCenter, c.rest, MoreDest.Strength),
            FocusLink(R.string.forge_fl_load, R.string.forge_fl_load_sub, androidx.compose.material.icons.Icons.Rounded.BarChart, c.effort, MoreDest.TrainingLoad),
            FocusLink(R.string.forge_fl_workouts, R.string.forge_fl_workouts_sub, androidx.compose.material.icons.Icons.Rounded.CalendarMonth, c.effort, MoreDest.Workouts))
        FocusArea.Sleep -> listOf(FocusLink(R.string.forge_fl_sleep, R.string.forge_fl_sleep_sub, I.Bedtime, c.rest, action = "sleep"),
            FocusLink(R.string.forge_fl_alarm, R.string.forge_fl_alarm_sub, androidx.compose.material.icons.Icons.Rounded.Alarm, c.rest, MoreDest.Alarms))
        FocusArea.Vitals -> listOf(FocusLink(R.string.forge_fl_hr, R.string.forge_fl_hr_sub, androidx.compose.material.icons.Icons.Rounded.MonitorHeart, red, action = "fullDay"),
            FocusLink(R.string.forge_fl_ecg, R.string.forge_fl_ecg_sub, I.Favorite, pink, MoreDest.Ecg),
            FocusLink(R.string.forge_fl_rhythm, R.string.forge_fl_rhythm_sub, androidx.compose.material.icons.Icons.Rounded.GraphicEq, pink, MoreDest.BeatRhythm))
        FocusArea.Body -> listOfNotNull(FocusLink(R.string.forge_fl_weight, R.string.forge_fl_weight_sub, androidx.compose.material.icons.Icons.Rounded.MonitorWeight, blue, MoreDest.Body),
            FocusLink(R.string.forge_fl_body, R.string.forge_fl_body_sub, I.Accessibility, teal, MoreDest.Body),
            FocusLink(R.string.forge_fl_energy, R.string.forge_fl_energy_sub, androidx.compose.material.icons.Icons.Rounded.LocalFireDepartment, orange, MoreDest.Energy),
            FocusLink(R.string.forge_fl_records, R.string.forge_fl_records_sub, androidx.compose.material.icons.Icons.Rounded.Science, c.accent, MoreDest.Biomarkers),
            FocusLink(R.string.forge_fl_cycle, R.string.forge_fl_cycle_sub, androidx.compose.material.icons.Icons.Rounded.WaterDrop, pink, action = "cycle")
                .takeIf { com.noop.ui.NoopPrefs.cycleTracking(context) })
        FocusArea.Mind -> listOf(FocusLink(R.string.forge_fl_stress, R.string.forge_fl_stress_sub, androidx.compose.material.icons.Icons.Rounded.Bolt, orange, MoreDest.Stress),
            FocusLink(R.string.forge_fl_breathe, R.string.forge_fl_breathe_sub, androidx.compose.material.icons.Icons.Rounded.Air, teal, MoreDest.Breathe),
            FocusLink(R.string.forge_fl_works, R.string.forge_fl_works_sub, androidx.compose.material.icons.Icons.Rounded.Lightbulb, yellow, MoreDest.Insights),
            FocusLink(R.string.forge_fl_journal, R.string.forge_fl_journal_sub, androidx.compose.material.icons.Icons.Rounded.Book, c.effort, MoreDest.Journal),
            FocusLink(R.string.forge_fl_momentum, R.string.forge_fl_momentum_sub, androidx.compose.material.icons.Icons.Rounded.Bolt, orange, MoreDest.Momentum))
        FocusArea.More -> listOfNotNull(
            FocusLink(R.string.forge_fl_ageless_sub, R.string.forge_fl_ageless_sub, androidx.compose.material.icons.Icons.Rounded.HourglassBottom, c.charge, MoreDest.AgeLess)
                .takeIf { MoreDest.AgeLess.shown(context) },
            FocusLink(R.string.forge_fl_trends, R.string.forge_fl_trends_sub, androidx.compose.material.icons.Icons.Rounded.ShowChart, c.charge, action = "trends"),
            FocusLink(R.string.forge_fl_all, R.string.forge_fl_all_sub, I.GridView, blue, MoreDest.Explore),
            FocusLink(R.string.forge_fl_compare, R.string.forge_fl_compare_sub, androidx.compose.material.icons.Icons.Rounded.CompareArrows, blue, MoreDest.Compare),
            FocusLink(R.string.forge_fl_rhythm_age, R.string.forge_fl_rhythm_age_sub, androidx.compose.material.icons.Icons.Rounded.WbTwilight, c.charge, MoreDest.RhythmAge)
                .takeIf { MoreDest.RhythmAge.shown(context) })
    }
}

/**
 * A focus area's own page, as iOS's `ForgeFocusView`: the area's measures as tiles with their last 30 values (Body adds
 * each finished day's burn), then the area's pages under "In this area". [onAction] handles links that are not a More
 * page: "sleep" (the Sleep tab), "trends", "cycle" and "fullDay" (the Deep Timeline, the whole day's heart rate as on
 * iOS, where this link opens `FullDayChartView`; the Health page only holds the live minutes since it opened).
 */
@Composable
internal fun FocusAreaPage(area: FocusArea, viewModel: com.noop.ui.AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit,
                           onAction: (String) -> Unit, onOpenVital: ((String) -> Unit)? = null) {
    val context = LocalContext.current
    val colors = Forge.colors
    val tint = area.tint()
    val noData = stringResource(R.string.forge_no_data)
    val series by produceState(emptyList<Pair<FocusMeasure, List<Pair<String, Double>>>>(), area) {
        value = withContext(Dispatchers.IO) {
            val today = LocalDate.now()
            val from = today.minusDays(90).toString(); val to = today.toString()
            val seen = mutableSetOf<String>()
            area.measures().mapNotNull { m ->
                if (m.key in seen) return@mapNotNull null
                // Steps from the core's one steps reader and the wearer's chosen source (`StepsSource`), as Today reads.
                val points = if (m.key == "steps") runCatching { CoreRead.open(context); CoreRead.series(CoreRead.Metric.Steps, from, to).map { it.day to it.value } }
                        .getOrDefault(emptyList())
                    // VO₂max is the measured value (`MeasuredVO2` in the core), never NOOP's estimate.
                    else if (m.key == "vo2max") runCatching {
                        com.noop.core.CoreTile.history("vo2max", manualVO2 = com.noop.core.CoreTile.manualVO2(context)).let { it.days.zip(it.values) }
                    }.getOrDefault(emptyList())
                    else runCatching { viewModel.repo.resolvedSeries(m.key, m.source, from, to, strapDeviceId = viewModel.activeStrapId).points }
                        .getOrDefault(emptyList()).filter { it.value.isFinite() }.map { it.day to it.value }
                if (points.isEmpty()) null else { seen += m.key; m to points }
            }
        }
    }
    val energy by produceState(emptyList<Double>(), area) {
        value = if (area != FocusArea.Body) emptyList() else withContext(Dispatchers.IO) {
            val today = LocalDate.now().toString()
            runCatching {
                com.noop.core.CoreEnergyDetail.read(context, today, "sevenDay", dismissedTrainingWorkouts(context))
                    ?.summaries?.filter { it.day != today }?.sortedBy { it.day }?.mapNotNull { it.total }
            }.getOrNull().orEmpty()
        }
    }
    SettingsColumn {
        PageTitle(stringResource(area.titleRes), onBack)
        if (area == FocusArea.Vitals) {
            // Each vital on its own band against the wearer's usual, as iOS's `ForgeFocusView`: the same vitals the
            // Health tab reads (`latestVitals`), so the bands and the tiles cannot disagree.
            val days by viewModel.recentDays.collectAsStateWithLifecycle()
            val spo2CandidateByDay by viewModel.spo2CandidateByDay.collectAsStateWithLifecycle()
            val hrvOverCountByDay by viewModel.hrvOverCountByDay.collectAsStateWithLifecycle()
            val vitals = remember(days, spo2CandidateByDay, hrvOverCountByDay) {
                com.noop.ui.latestVitals(days, com.noop.ui.UnitPrefs.temperature(context), spo2CandidateByDay,
                                         com.noop.ui.NoopPrefs.spo2CandidateDisplay(context), hrvOverCountByDay = hrvOverCountByDay)
            }
            ForgeVitalBandsSection(vitals)
            Spacer(Modifier.height(6.dp))
        }
        data class FocusTile(val key: String?, val label: String, val value: String, val unit: String, val values: List<Double>)
        val units = com.noop.ui.UnitPrefs.system(context)
        // On the heart page a vital the Health tab already shows as a tile is not shown twice (owner, 2026-12-06,
        // as iOS `ForgeFocusView.tiles`); it returns once the wearer takes that tile off, so nothing is out of reach.
        val onHealth = if (area == FocusArea.Vitals)
            (VitalTilePrefs.chosen(context) ?: listOf("hrv", "rhr", "spo2", "resp", "skin")).take(VitalTilePrefs.MAX).toSet()
        else emptySet()
        val tiles = series.filter { (m, _) -> VITAL_TILE_FOR_MEASURE[m.key]?.let { it !in onHealth } ?: true }.map { (m, points) ->
            val v = points.map { it.second }
            // Steps have no older figure to stand in for today's (DX23876/noop#63).
            val figure = if (m.key == "steps" && !com.noop.ui.isRunningDay(points.last().first)) noData else focusValue(v.last(), m, units)
            FocusTile(m.key, stringResource(m.titleRes), figure, focusUnit(m, units), v.takeLast(30))
        } +
            (if (energy.isNotEmpty()) listOf(FocusTile("energy", stringResource(R.string.forge_fm_energy),
                java.text.NumberFormat.getIntegerInstance(Locale.getDefault()).format(energy.last().roundToInt()), "kcal", energy.takeLast(30))) else emptyList())
        if (tiles.isNotEmpty()) {
            tiles.chunked(2).forEach { pair ->
                Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    pair.forEach { t ->
                        val key = t.key
                        val values = t.values
                        MetricTile(area.icon, tint, t.label, t.value, t.unit.ifEmpty { null }, noData,
                                   Modifier.weight(1f).fillMaxHeight().heightIn(min = METRIC_TILE_MIN_HEIGHT)
                                       .clickable(role = Role.Button) {
                                       // A measure with a page of its own opens it, as iOS opens `MetricDetailView`.
                                       val vital = key?.let(CATALOG_VITAL_PAGES::get)
                                       if (vital != null && onOpenVital != null) onOpenVital(vital)
                                       else { com.noop.ui.ExploreLaunch.pendingKey = key?.let(com.noop.ui.ExploreLaunch::exploreKey); onOpen(if (key == "energy") MoreDest.Energy else MoreDest.Explore) }
                                   },
                                   below = values.takeIf { it.size > 1 }?.let { v -> @Composable { KeyTileSpark(v, tint) } })
                    }
                    // A lone last tile takes the whole row (iOS `ForgeFocusView`, design review 2026-11-28).
                }
            }
        } else if (area.measures().isNotEmpty() && series.isEmpty()) {
            Text(stringResource(R.string.forge_fo_none), style = Forge.type.body, color = Forge.sceneInk.secondary,
                 modifier = Modifier.padding(horizontal = ForgeMetrics.space1))
        }
        val links = focusLinks(area, context).filter { it.dest == null || it.dest.shown(context) }
        if (links.isNotEmpty()) {
            Text(stringResource(R.string.forge_fo_in_area), style = Forge.type.title2, color = Forge.sceneInk.text,
                 modifier = Modifier.padding(horizontal = ForgeMetrics.space1, vertical = ForgeMetrics.space2))
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                links.forEachIndexed { i, l ->
                    TrainingGroupRow(l.icon, l.tint, if (l.titleRes == R.string.forge_fl_ageless_sub) "AgeLess" else stringResource(l.titleRes),
                                     stringResource(l.subRes), i > 0) { l.dest?.let(onOpen) ?: l.action?.let(onAction) }
                }
            }
        }
        Spacer(Modifier.height(ForgeMetrics.space6))
    }
}

/**
 * The last seven days' Charge, Effort and Rest as small nested rings under the name of the page they open, as iOS's
 * `weekInRings`: the week is the near end of Trends, so the card is its door rather than a second list row.
 */
@Composable
internal fun HealthWeekInRings(days: List<DailyMetric>, onOpen: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val week = days.takeLast(7)
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val rest by produceState(emptyMap<String, Double>(), week.firstOrNull()?.day, coreRevision) {
        val from = week.firstOrNull()?.day ?: return@produceState
        value = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreRead.series(CoreRead.Metric.Rest, from, week.last().day).associate { it.day to it.value }
        }
    }
    val locale = Locale.getDefault()
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Icon(Icons.Rounded.ShowChart, contentDescription = null, tint = colors.charge, modifier = Modifier.size(28.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(stringResource(R.string.nav_trends), style = Forge.type.headline, color = colors.text)
                Text(stringResource(R.string.forge_hh_trends_sub), style = Forge.type.caption, color = colors.textSecondary, maxLines = 2)
            }
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
        }
        if (week.isNotEmpty()) {
            Spacer(Modifier.height(14.dp))
            Column(Modifier.fillMaxWidth().background(colors.inset, RoundedCornerShape(14.dp)).padding(12.dp)
                       .clearAndSetSemantics { }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.forge_hh_last7), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold),
                     color = colors.textSecondary)
                Row(Modifier.fillMaxWidth()) {
                    week.forEach { d ->
                        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                            MiniRings(d.recovery, d.strain, rest[d.day])
                            Spacer(Modifier.height(4.dp))
                            Text(runCatching { LocalDate.parse(d.day).dayOfWeek.getDisplayName(TextStyle.NARROW, locale) }.getOrDefault(""),
                                 style = Forge.type.caption, color = colors.textSecondary, textAlign = TextAlign.Center)
                        }
                    }
                }
            }
        }
    }
}

/**
 * The read-backs of the long view, as iOS's `longTermLinks`: the weekly report, and Daily rhythm while it is on. Two
 * sit side by side; one alone takes the row as a wide card.
 */
@Composable
internal fun HealthLongTermLinks(rhythm: Boolean, onWeekly: () -> Unit, onRhythm: () -> Unit) {
    val colors = Forge.colors
    if (rhythm) {
        Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            HealthLongTermTile(Icons.Rounded.CalendarMonth, colors.accent, R.string.forge_hv_weekly, R.string.forge_hv_weekly_sub,
                               false, Modifier.weight(1f), onWeekly)
            HealthLongTermTile(Icons.Rounded.WbTwilight, colors.food, R.string.forge_hh_daily_rhythm, R.string.forge_hh_rhythm_sub,
                               false, Modifier.weight(1f), onRhythm)
        }
    } else {
        HealthLongTermTile(Icons.Rounded.CalendarMonth, colors.accent, R.string.forge_hv_weekly, R.string.forge_hv_weekly_sub,
                           true, Modifier.fillMaxWidth(), onWeekly)
    }
}

/**
 * "Live readings" as one slim row at the top of Health, as iOS's `ForgeLiveReadingsRow` (owner 2026-12-12): it shows
 * nothing live and streams nothing itself; the page behind it streams as before.
 */
@Composable
internal fun HealthLiveReadingsRow(onClick: () -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(forgeCardSurface(colors.surface))
            .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(30.dp).background(colors.food.copy(alpha = 0.14f), CircleShape), contentAlignment = Alignment.Center) {
            Icon(Icons.Rounded.MonitorHeart, contentDescription = null, tint = colors.food, modifier = Modifier.size(17.dp))
        }
        Spacer(Modifier.width(12.dp))
        Text(stringResource(R.string.forge_hh_live_readings), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
             color = colors.text, modifier = Modifier.weight(1f))
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textSecondary, modifier = Modifier.size(18.dp))
    }
}

/** A tile in the surface with a wash of its colour from the top, as iOS's `ForgeLongTermTile` and `ForgeAreaTile`. */
@Composable
private fun WashTile(tint: Color, radius: androidx.compose.ui.unit.Dp, modifier: Modifier, onClick: () -> Unit,
                     content: @Composable () -> Unit) {
    val colors = Forge.colors
    val shape = RoundedCornerShape(radius)
    Box(modifier.clip(shape).background(forgeCardSurface(colors.surface))
            .background(Brush.verticalGradient(listOf(tint.copy(alpha = 0.16f), tint.copy(alpha = 0.02f))))
            .clickable(role = Role.Button, onClick = onClick)) { content() }
}

@Composable
private fun HealthLongTermTile(icon: ImageVector, tint: Color, titleRes: Int, subRes: Int, wide: Boolean, modifier: Modifier,
                               onClick: () -> Unit) {
    val colors = Forge.colors
    WashTile(tint, 22.dp, modifier, onClick) {
        if (wide) {
            Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(26.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(stringResource(titleRes), style = Forge.type.headline, color = colors.text)
                    Text(stringResource(subRes), style = Forge.type.caption, color = colors.textSecondary, maxLines = 2)
                }
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
            }
        } else {
            Column(Modifier.fillMaxWidth().heightIn(min = 132.dp).padding(16.dp), verticalArrangement = Arrangement.SpaceBetween) {
                Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(26.dp))
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(stringResource(titleRes), style = Forge.type.headline, color = colors.text)
                    Text(stringResource(subRes), style = Forge.type.caption, color = colors.textSecondary, maxLines = 3)
                }
            }
        }
    }
}

/** The three areas without a tab of their own, as iOS's row of `ForgeAreaTile`: heart and vitals, body, mind. */
@Composable
internal fun HealthAreaTiles(onOpen: (FocusArea) -> Unit) {
    val colors = Forge.colors
    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        listOf(FocusArea.Vitals, FocusArea.Body, FocusArea.Mind).forEach { area ->
            val tint = area.tint()
            WashTile(tint, 22.dp, Modifier.weight(1f), { onOpen(area) }) {
                Column(Modifier.fillMaxWidth().heightIn(min = 118.dp).padding(14.dp), verticalArrangement = Arrangement.SpaceBetween) {
                    Icon(area.icon, contentDescription = null, tint = tint, modifier = Modifier.size(26.dp))
                    Text(stringResource(area.titleRes), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                         color = colors.text, maxLines = 2, minLines = 2)
                }
            }
        }
    }
}

/** Charge outside, Effort in the middle, Rest inside, each a share of its own full ring. */
@Composable
private fun MiniRings(charge: Double?, effort: Double?, rest: Double?) {
    val colors = Forge.colors
    Canvas(Modifier.size(34.dp)) {
        val w = 3.dp.toPx()
        listOf(charge to colors.charge, effort to colors.effort, rest to colors.rest).forEachIndexed { i, (v, c) ->
            val inset = w / 2 + i * (w + 1.dp.toPx())
            val arc = Size(size.width - inset * 2, size.height - inset * 2)
            drawArc(c.copy(alpha = 0.18f), 0f, 360f, false, Offset(inset, inset), arc, style = Stroke(w))
            val f = ((v ?: 0.0) / 100).coerceIn(0.0, 1.0).toFloat()
            if (f > 0f) drawArc(c, -90f, 360f * f, false, Offset(inset, inset), arc, style = Stroke(w, cap = StrokeCap.Round))
        }
    }
}

/** Catalog measures (`MetricCatalog` keys) whose vital page (`VitalDetailScreen`) exists, to that page's key. */
internal val CATALOG_VITAL_PAGES = mapOf("hrv" to "hrv", "rhr" to "rhr", "resp_rate" to "resp", "skin_temp" to "skin",
    "spo2" to "spo2", "vo2max_est" to "vo2max_est", "steps" to "steps_est", "fitness_age" to "fitness_age",
    "vitality" to "vitality", "recovery" to "recovery", "strain" to "strain", "sleep_performance" to "rest",
    "active_kcal" to "active_kcal")

/** The Health tab tile (`VitalTilePrefs` keys) that shows a focus page's measure key. */
private val VITAL_TILE_FOR_MEASURE = mapOf("hrv" to "hrv", "rhr" to "rhr", "spo2" to "spo2", "resp_rate" to "resp", "skin_temp" to "skin")
