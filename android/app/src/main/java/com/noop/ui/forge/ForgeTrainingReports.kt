package com.noop.ui.forge

import com.noop.core.ChartFigure
import androidx.compose.foundation.layout.height
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.Spa
import androidx.compose.runtime.remember

import androidx.compose.runtime.mutableStateOf

import androidx.compose.runtime.setValue

import androidx.compose.runtime.getValue

import androidx.compose.foundation.layout.fillMaxWidth

import androidx.compose.foundation.layout.padding

import androidx.compose.foundation.layout.Arrangement

import androidx.compose.foundation.layout.Column

import androidx.compose.foundation.layout.Row

import androidx.compose.foundation.layout.Spacer

import androidx.compose.foundation.layout.width

import androidx.compose.foundation.layout.size

import androidx.compose.foundation.layout.Box

import androidx.compose.material3.Icon

import androidx.compose.foundation.layout.heightIn

import androidx.compose.material.icons.rounded.Timer

import androidx.compose.material.icons.rounded.Flag

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.material.icons.rounded.Route
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreRead
import com.noop.core.CoreTrainingLoad
import com.noop.core.CoreTrainingReports
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import com.noop.ui.ProfileStore
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.roundToInt

private const val ALL_HISTORY_DAYS = 20 * 365 + 5 // TrainingHistoryWindow.allDays in StrandCore.
private val windows = listOf(120, 365, ALL_HISTORY_DAYS)

/** Strength uses the same prepared readings, compact editor and mapping as the Apple page. */
@Composable
fun ForgeStrengthPage(onClose: () -> Unit) {
    val context = LocalContext.current
    val massUnits = strengthUnits()
    var history by rememberSaveable { mutableStateOf(false) }
    var days by rememberSaveable { mutableIntStateOf(120) }
    // Null until the wearer steps: the core opens on last week while this one holds no session yet.
    var weekOffset by rememberSaveable { mutableStateOf<Int?>(null) }
    var exerciseId by rememberSaveable { mutableStateOf<String?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    var report by remember { mutableStateOf<CoreTrainingReports.Strength?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var detail by remember { mutableStateOf<String?>(null) }
    var editor by remember { mutableStateOf<CoreTrainingReports.GenericSession?>(null) }
    var mapping by remember { mutableStateOf<String?>(null) }
    var feedback by remember { mutableStateOf<String?>(null) }
    var hevy by rememberSaveable { mutableStateOf(false) }
    var hevyRoutines by rememberSaveable { mutableStateOf(false) }
    // Null without a Hevy account; else whether its sync runs or waits for the wearer (iOS `syncStatusBar`).
    val hevyRuns by produceState<Boolean?>(null, revision, hevy) {
        value = withContext(Dispatchers.IO) { runCatching {
            if (com.noop.core.CoreHevyImport.connected(context)) com.noop.core.CoreHevyImport.autoBlocked(context) == null else null
        }.getOrNull() }
    }
    val mayAsk = rememberMayAskCoach("workouts")
    val openTab = LocalForgeTabSelect.current
    var allSessions by rememberSaveable { mutableStateOf(false) }
    val sundayFirst = WeekStartPrefs.sundayFirst(context)
    LaunchedEffect(days, weekOffset, exerciseId, revision, sundayFirst) {
        loaded = false
        report = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreTrainingReports.strength(days, weekOffset, exerciseId,
                firstWeekday = if (sundayFirst) 1 else 2,
                dismissedWorkouts = dismissedTrainingWorkouts(context))
        }
        loaded = true
    }
    fun openSession(id: String) { detail = id }
    if (history) { ForgeTrainingHistoryPage(initialFocus = "strength", onClose = { history = false }); return }
    if (hevyRoutines) { ForgeHevyRoutines(onClose = { hevyRoutines = false; revision++ }); return }
    if (hevy) {
        BackHandler { hevy = false }
        SettingsColumn { PageTitle(stringResource(R.string.forge_hevy_title), { hevy = false }); ForgeHevyCard { hevyRoutines = true } }
        return
    }
    BackHandler {
        when { detail != null -> detail = null; editor != null -> editor = null; else -> onClose() }
    }
    detail?.let { ForgeTrainingSessionDetailPage(it) { detail = null; revision++ }; return }
    editor?.let { session ->
        StrengthDetailsPage(session, report?.muscles.orEmpty().map { it.id }, onClose = { editor = null }) {
            editor = null; revision++
        }
        return
    }
    mapping?.let { title ->
        StrengthMappingDialog(title, report?.muscles.orEmpty().map { it.id }, onClose = { mapping = null }) {
            mapping = null; revision++
        }
    }
    feedback?.let { muscle ->
        MuscleFeedbackDialog(muscle, onClose = { feedback = null }) { feedback = null; revision++ }
    }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_th_strength), onClose, trailing = askCoachButton(report?.coach, mayAsk, openTab))
        hevyRuns?.let { HevySyncLine(it) { hevy = true } }
        ReportRange(days) { days = it; weekOffset = null; exerciseId = null }
        // The line runs over a report that stands; before the first one the page shows its cards' shapes.
        if (!loaded && report == null) { ForgePageLoading(cards = 3); return@SettingsColumn }
        if (!loaded) LinearProgressIndicator(Modifier.fillMaxWidth())
        val r = report ?: run { ReportUnavailable { revision++ }; return@SettingsColumn }
        ReportWeek(r.selection) { weekOffset = it }
        if (r.recentSessions.isEmpty() && r.genericSessions.isEmpty()) { StrengthNothingYet(hevyRuns != null, r.selection.days); return@SettingsColumn }
        val lane = r.lane
        LoadHeroCard(TrainingLane.Strength, lane.percent, LoadPill.of(lane.band, lane.guardState),
            strengthLoadFigure(lane.sevenDayWorkingSets, lane.sevenDayTotal),
            r.ratios.mapNotNull { it.strength }, strengthEvidence(lane),
            if (r.thinlyRated) stringResource(R.string.forge_tl_caveat_rpe, lane.measuredCount, lane.possibleCount) else null,
            capNote(lane),
            stringResource(R.string.forge_tl_strength_load))
        ForgeCard(Modifier.fillMaxWidth()) {
            ReportFact(StudioText.t("Sessions"), integer(r.sessions))
            ReportFact(StudioText.t("Working sets"), integer(r.workingSets))
            ReportFact(StudioText.t("Volume"), if (r.volumeSets > 0) mass(r.volumeKg, massUnits) else "—")
            if (r.volumeSets < r.workingSets) ReportNote(stringResource(R.string.forge_report_volume_coverage, r.volumeSets, r.workingSets))
            if (r.bodyweightSets > 0 || r.unpricedBodyweightSets > 0) {
                ReportFact(StudioText.t("Bodyweight volume"), if (r.bodyweightKg > 0) mass(r.bodyweightKg, massUnits) else "—")
                ReportNote(if (r.unpricedBodyweightSets > 0) StudioText.t("%lld sets unpriced", r.unpricedBodyweightSets)
                           else StudioText.t("%lld sets", r.bodyweightSets))
            }
            r.effort?.let { ReportFact(stringResource(R.string.forge_effort), decimal(it, 0)) }
            r.charge?.let { ReportFact(stringResource(R.string.forge_report_charge), integer(it.roundToInt())) }
            r.weekDay?.let { ReportNote(StudioText.t("day %lld of 7 — the week is still running", it)) }
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) { OverlineHeader(StudioText.t("Working sets"), weekLabel(r.selection)) }
            Text(StudioText.t("Counted / your usual"), style = Forge.type.caption, color = Forge.sceneInk.secondary)
            ExplainerInfoButton(StudioText.t("Working sets / your usual"), strengthExplanation("muscles")) { }
        }
        StrengthMuscleSets(r) { feedback = it }
        if (r.unmappedExercises.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
            ReportHeading(StudioText.t("Assign imported exercises"))
            ReportNote(StudioText.t("Choose muscles once for exercises the file could not match to the Hevy catalogue."))
            r.unmappedExercises.forEach { title -> ReportRow(title, stringResource(R.string.forge_report_map_exercise)) { mapping = title } }
        }
        r.loadBars?.let { bars ->
            LoadHistoryCard(bars, TrainingLane.Strength, stringResource(R.string.forge_tl_strength_load)) { decimal(it, 1) + " " + StudioText.t("weighted sets") }
        }
        TrainingHistoryButton { history = true }
        if (r.balance.any { it.setsA + it.setsB > 0 }) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { OverlineHeader(StudioText.t("Balance"), StudioText.t("Counted sets")) }
                ExplainerInfoButton(StudioText.t("Balance"), strengthExplanation("balance")) { }
            }
            StrengthBalanceCard(r)
        }
        OverlineHeader(stringResource(R.string.forge_report_strength_history), rangeLabel(r.selection.days))
        StrengthSpanCard(r.overview, massUnits, ::openSession)
        OverlineHeader(stringResource(R.string.forge_report_exercise_progress), StudioText.t("Per movement"))
        ForgeCard(Modifier.fillMaxWidth()) {
            ReportPicker(r.exercise.choices.firstOrNull { it.id == r.exercise.selectedId }?.title
                ?: StudioText.t("Pick an exercise"), r.exercise.choices.map { "${it.title} · ${integer(it.sessions)}×" }) {
                exerciseId = r.exercise.choices[it].id
            }
            if (r.exercise.points.count { it.value != null } < 2) ReportNote(strengthNoLine(r.exercise))
            else {
                ReportChart(r.exercise.points, TrainingLane.Strength.color,
                    if (r.exercise.isVolume) StudioText.t("Volume per session trend") else StudioText.t("Estimated one-rep max trend"),
                    ChartFigure.Mass(massUnits == UnitSystem.IMPERIAL), format = { mass(it, massUnits) })
                StrengthMovementFacts(r.exercise, massUnits, ::openSession)
            }
        }
        OverlineHeader(stringResource(R.string.forge_th_consistency), stringResource(R.string.forge_th_past_year))
        ForgeCard(Modifier.fillMaxWidth()) {
            ActivityHeatmap(r.activity)
            ReportNote(stringResource(R.string.forge_th_consistency_caption))
        }
        OverlineHeader(stringResource(R.string.forge_report_recent_sessions), rangeLabel(r.selection.days))
        ForgeCard(Modifier.fillMaxWidth()) {
            if (r.recentSessions.isEmpty() && r.genericSessions.isEmpty()) ReportNote(stringResource(R.string.forge_no_data))
            r.genericSessions.take(6).forEach { session ->
                val known = session.manualWorkoutId != null
                ReportRow(session.title, sessionDate(session.startTs) + " · " +
                    (if (known) StudioText.t("Your exercises and work sets are saved with this session.") + " " + StudioText.t("Edit details")
                     else stringResource(R.string.forge_report_add_details))) { editor = session }
            }
            r.recentSessions.filter { session -> r.genericSessions.none { it.manualWorkoutId == session.id } }.take(if (allSessions) Int.MAX_VALUE else 10).forEach { session ->
                ReportRow(session.title.ifEmpty { StudioText.t("Strength session") }, sessionDate(session.startTs)) { detail = session.id } }
        }
        // iOS's two ways on: the sessions in full, and a routine the coach drafts and the wearer sends.
        ForgeCard(Modifier.fillMaxWidth()) {
            if (!allSessions && r.recentSessions.size > 10) {
                ReportRow(StudioText.t("Analyse training"), StudioText.t("your data in full")) { allSessions = true }
            }
            if (r.recentSessions.size <= 10 || allSessions) ReportRow(StudioText.t("Analyse training"), StudioText.t("your data in full")) { history = true }
            r.coach?.takeIf { mayAsk }?.let { card ->
                ReportRow(StudioText.t("Adjust routine"), StudioText.t("coach suggests, you send")) { handToCoach(card, r.routineQuestions, openTab) }
            }
        }
        StrengthExplainers()
        Spacer(Modifier.height(ForgeMetrics.space4))
    }
}

/**
 * The words for the core's decision about this week's cardio load (`CardioLoadReadout`). The branch is
 * not made here: Kotlin only puts the words to the case the core named.
 */
@Composable
private fun cardioStatement(r: CoreTrainingReports.Cardio, lane: CoreTrainingLoad.Lane): LoadHeroStatement? =
    when (r.loadReadout) {
        "comparison" -> LoadHeroStatement(
            signedPercent(lane.percent ?: 0.0),
            stringResource(when (lane.band) {
                "below" -> R.string.forge_cardio_easier
                "usual" -> R.string.forge_cardio_about_as_hard
                "muchHigher" -> R.string.forge_cardio_much_harder
                "higher" -> R.string.forge_cardio_harder
                else -> if ((lane.percent ?: 0.0) >= 1) R.string.forge_cardio_harder
                        else if ((lane.percent ?: 0.0) <= -1) R.string.forge_cardio_easier
                        else R.string.forge_cardio_about_as_hard
            }))
        "noHeartRate" -> LoadHeroStatement(stringResource(R.string.forge_cardio_nothing_to_compare),
            stringResource(R.string.forge_cardio_nothing_caption), isFigure = false)
        "notEnoughWeeks" -> LoadHeroStatement(stringResource(R.string.forge_cardio_not_enough_weeks),
            stringResource(R.string.forge_cardio_not_enough_weeks_caption), isFigure = false)
        "tooFewMeasured" -> LoadHeroStatement(stringResource(R.string.forge_cardio_too_few_measured),
            stringResource(R.string.forge_cardio_too_few_measured_caption), isFigure = false)
        else -> null
    }

/** Cardio keeps measured zone time separate from average-HR estimates. */
@Composable
fun ForgeCardioPage(onClose: () -> Unit, onStartTest: ((String) -> Unit)? = null) {
    val context = LocalContext.current
    val units = UnitPrefs.distanceSystem(context)
    var history by rememberSaveable { mutableStateOf(false) }
    var days by rememberSaveable { mutableIntStateOf(120) }
    // Null until the wearer steps: the core opens on last week while this one holds no session yet.
    var weekOffset by rememberSaveable { mutableStateOf<Int?>(null) }
    var sport by rememberSaveable { mutableStateOf<String?>(null) }
    var retry by remember { mutableIntStateOf(0) }
    var report by remember { mutableStateOf<CoreTrainingReports.Cardio?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var detail by remember { mutableStateOf<CoreTrainingReports.CardioSession?>(null) }
    val mayAsk = rememberMayAskCoach("workouts")
    val openTab = LocalForgeTabSelect.current
    LaunchedEffect(days, weekOffset, sport, retry) {
        loaded = false
        report = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val profile = ProfileStore.from(context)
            val maxHR = profile.hrMax.toDouble()
            val edges = profile.hrZoneLowerBounds?.let { it + maxOf(maxHR, it.last()) }
            CoreTrainingReports.cardio(maxHR, profile.sex, edges, days, weekOffset, sport,
                dismissedTrainingWorkouts(context), com.noop.core.CoreFitness.stored(context))
        }
        loaded = true
    }
    if (history) { ForgeTrainingHistoryPage(initialFocus = "cardio", onClose = { history = false }); return }
    BackHandler { if (detail != null) detail = null else onClose() }
    detail?.let { ForgeTrainingSessionDetailPage(it.id) { detail = null; retry++ }; return }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_tl_cardio), onClose, trailing = askCoachButton(report?.coach, mayAsk, openTab))
        ReportRange(days) { days = it; weekOffset = null; sport = null }
        // The line runs over a report that stands; before the first one the page shows its cards' shapes.
        if (!loaded && report == null) { ForgePageLoading(cards = 3); return@SettingsColumn }
        if (!loaded) LinearProgressIndicator(Modifier.fillMaxWidth())
        val r = report ?: run { ReportUnavailable { retry++ }; return@SettingsColumn }
        ReportWeek(r.selection) { weekOffset = it }
        if (r.sessions.isEmpty()) { CardioNothingYet(r.selection.days); return@SettingsColumn }
        r.lane?.let { lane ->
            // The card leads with what the page can say in words, never with the heart-rate load
            // behind it: that figure means nothing outside the app. Which of the four it says is
            // decided in the core (`CardioLoadReadout`), so this card and iOS's cannot differ.
            val measured = stringResource(R.string.forge_cardio_measured_in, lane.measuredCount, lane.possibleCount)
            val statement = cardioStatement(r, lane)
            LoadHeroCard(TrainingLane.Cardio, lane.percent, LoadPill.of(lane.band, lane.guardState),
                figure = null,
                trend = r.ratios.mapNotNull { it.cardio },
                // Only the two cases whose words do not already count the sessions carry the line,
                // and a lane that has been under its usual for days says that instead: the since-date
                // is the one thing the measured count cannot say.
                coverage = when (r.loadReadout) {
                    "comparison" -> cardioBelowSince(lane) ?: measured
                    "notEnoughWeeks" -> measured
                    else -> null
                },
                caveat = if (r.loadReadsLow) stringResource(R.string.forge_cardio_reads_low) else null,
                note = capNote(lane),
                title = stringResource(R.string.forge_tl_cardiovascular_load),
                statement = statement)
        }
        ReportNote(stringResource(R.string.forge_report_rolling_through, shortDate(r.selection.readingDay)))
        val forge = ForgeDesign.preview
        // The new design puts the load chart under the hero and the week's figures in one card, as iOS's `forgeBody`.
        r.loadBars?.let { LoadHistoryCard(it, TrainingLane.Cardio, stringResource(R.string.forge_tl_cardiovascular_load), figure = null) }
        if (forge) {
            CardioWeekFigures(r, units)
        } else {
            ReportFacts(listOf(
                stringResource(R.string.forge_report_sessions) to integer(r.weekSessions),
                stringResource(R.string.forge_report_duration) to minutes(r.minutes),
                stringResource(R.string.forge_report_distance) to UnitFormatter.distanceFromMeters(r.distanceM, units)))
            ReportNote(stringResource(R.string.forge_report_distance_coverage, r.sessionsWithDistance, r.weekSessions))
        }
        if (!forge) {
            TrainingHistoryButton { history = true }
        }
        // A week with no time in zones shows no zone card, as iOS's `intensityCard` does. It used to
        // print "no usable heart-rate trace, so cardiovascular load is not estimated", which is the
        // headline card's sentence about a different thing, said a second time further down.
        val zones = r.zones
        if (zones != null && zones.minutes.sum() > 0) {
            OverlineHeader(stringResource(R.string.forge_report_intensity), stringResource(R.string.forge_report_time_in_zone))
            CardioZones(zones)
        }
        if (r.sports.size > 1 && r.minutes > 0) {
            OverlineHeader(stringResource(R.string.forge_report_week_spent), stringResource(R.string.forge_report_moving_time))
            CardioSportMix(r, units)
        }
        CardioWeekTiles(r, units) { sport = it }
        CardioSpeedCard()
        OverlineHeader(stringResource(R.string.forge_report_progress), rangeLabel(r.selection.days))
        ForgeCard(Modifier.fillMaxWidth()) {
            val progress = r.progress
            ReportPicker(progress.selectedSport?.let(com.noop.ui.WorkoutEditing::shownSport) ?: StudioText.t("Pick a sport"),
                         progress.choices.map(com.noop.ui.WorkoutEditing::shownSport)) { sport = progress.choices[it] }
            val format: (Double) -> String = if (progress.metric == "speed") {
                { UnitFormatter.speedFromKilometersPerHour(it, units) ?: "—" }
            } else { { reportPace(it, progress.modality, units) } }
            val enough = progress.metric != "none" && progress.pace.count { it.value != null } >= 2
            if (enough) ReportChart(progress.pace, TrainingLane.Cardio.color,
                if (progress.metric == "speed") StudioText.t("Average speed per session") else StudioText.t("Average pace per session"),
                null, format = format)
            else ReportNote(StudioText.t("Not enough sessions of this sport with a distance to draw a trend. Pace needs both a distance and a duration."))
            if (progress.efficiency.isNotEmpty()) {
                Spacer(Modifier.height(ForgeMetrics.space4))
                ReportChart(progress.efficiency, TrainingLane.Cardio.color,
                    stringResource(R.string.forge_report_heart_cost),
                    ChartFigure.Number(unit = "/${UnitFormatter.distanceUnit(units)}"),
                    spoken = { if (units == UnitSystem.IMPERIAL) it / UnitFormatter.MILES_PER_KILOMETER else it }) { value ->
                    val converted = if (units == UnitSystem.IMPERIAL) value / UnitFormatter.MILES_PER_KILOMETER else value
                    "${decimal(converted, 0)} /${UnitFormatter.distanceUnit(units)}"
                }
            }
            CardioTrendFacts(progress, units)
            if (enough) ReportNote(cardioLineNote(progress))
            if (ForgeDesign.preview) {
                // As iOS's `forgeBests`: farthest and longest first, then the fastest per distance band, each a tile row
                // with its day under the title and the figure at the end.
                fun open(best: CoreTrainingReports.Best) { detail = r.sessions.firstOrNull { it.startTs == best.startTs && it.sport == best.sport } }
                if (progress.farthest != null || progress.longest != null || progress.paceBests.isNotEmpty()) {
                    Spacer(Modifier.height(ForgeMetrics.space4))
                    ReportHeading(stringResource(R.string.forge_cd_bests))
                    progress.farthest?.let { b -> CardioBestRow(Icons.Rounded.Route, stringResource(R.string.forge_cd_farthest), shortDate(b.day),
                                                                UnitFormatter.distanceFromMeters(b.value, units)) { open(b) } }
                    progress.longest?.let { b -> CardioBestRow(Icons.Rounded.Schedule, stringResource(R.string.forge_cd_longest), shortDate(b.day),
                                                               minutes(b.value / 60)) { open(b) } }
                    progress.paceBests.entries.sortedBy { cardioBands.indexOf(it.key) }.forEach { (band, best) ->
                        val session = r.sessions.firstOrNull { it.startTs == best.startTs && it.sport == best.sport }
                        val value = if (progress.metric == "speed") UnitFormatter.speedFromKilometersPerHour(session?.speedKmh, units) ?: "—"
                            else reportPace(best.value, progress.modality, units)
                        CardioBestRow(Icons.Rounded.Bolt, cardioFastest(band), shortDate(best.day), value) { detail = session }
                    }
                }
            } else {
            if (progress.paceBests.isNotEmpty()) {
                    ReportHeading(stringResource(if (ForgeDesign.preview) R.string.forge_cd_bests else R.string.forge_report_bests))
                    progress.paceBests.entries.sortedBy { cardioBands.indexOf(it.key) }.forEach { (band, best) ->
                        val session = r.sessions.firstOrNull { it.startTs == best.startTs && it.sport == best.sport }
                        val value = if (progress.metric == "speed") UnitFormatter.speedFromKilometersPerHour(session?.speedKmh, units) ?: "—"
                            else reportPace(best.value, progress.modality, units)
                        ReportRow(distanceBandName(band), "$value · ${shortDate(best.day)}") { detail = session }
                    }
                }
                progress.farthest?.let { best ->
                    ReportRow(stringResource(if (ForgeDesign.preview) R.string.forge_cd_farthest else R.string.forge_report_distance),
                              "${UnitFormatter.distanceFromMeters(best.value, units)} · ${shortDate(best.day)}") {
                        detail = r.sessions.firstOrNull { it.startTs == best.startTs && it.sport == best.sport }
                    }
                }
                progress.longest?.let { best ->
                    ReportRow(stringResource(if (ForgeDesign.preview) R.string.forge_cd_longest else R.string.forge_report_duration),
                              "${minutes(best.value / 60)} · ${shortDate(best.day)}") {
                        detail = r.sessions.firstOrNull { it.startTs == best.startTs && it.sport == best.sport }
                    }
                }
            }
            }
        // The running times stand on the page "Speed and best times" now; the fitness test (Q78) as iOS's `forgeFitnessTest`.
        if (onStartTest != null) r.fitnessTest?.let { row -> CardioFitnessTestRow(row, onStartTest) }
        if (forge) {
            // As iOS's `forgeSessions`: one heading and card per family, each session a tile row that opens it.
            listOf("endurance", "conditioning", "other").forEach { family ->
                val sessions = r.sessions.filter { (it.family.takeIf { f -> f == "endurance" || f == "conditioning" } ?: "other") == family }
                if (sessions.isNotEmpty()) {
                    TrainingSectionHead(familyName(family), null)
                    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                        sessions.take(8).forEachIndexed { i, session ->
                            CardioSessionRow(session, units, divider = i > 0) { detail = session }
                        }
                    }
                }
            }
            TrainingHistoryButton { history = true }
            CardioExplainers(r.zones)
            Spacer(Modifier.height(ForgeMetrics.space4))
            return@SettingsColumn
        }
        OverlineHeader(stringResource(R.string.forge_report_recent_sessions), rangeLabel(r.selection.days))
        if (r.sessions.isEmpty()) ForgeCard(Modifier.fillMaxWidth()) { ReportNote(stringResource(R.string.forge_no_data)) }
        r.sessions.groupBy { it.family }.forEach { (family, sessions) ->
            ForgeCard(Modifier.fillMaxWidth()) {
                ReportHeading(familyName(family))
                sessions.take(10).forEach { session -> ReportRow(session.sport, sessionDate(session.startTs)) { detail = session } }
            }
        }
        Spacer(Modifier.height(ForgeMetrics.space4))
    }
}

/** Likely race times with their range, as iOS's `RunTimesCard`, on the page "Speed and best times". */
@Composable
internal fun RunTimesCard(t: com.noop.core.CoreTrainingReports.RunTimes) {
    val colors = Forge.colors
    Text(t.source, style = Forge.type.footnote, color = colors.textSecondary)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            t.predictions.forEachIndexed { i, p ->
                if (i > 0) Box(Modifier.fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
                Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space2).semantics(mergeDescendants = true) {},
                    verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(40.dp).background(TrainingLane.Cardio.color, RoundedCornerShape(11.dp)),
                        contentAlignment = Alignment.Center) {
                        Icon(Icons.Rounded.Flag, contentDescription = null, tint = Color.White, modifier = Modifier.size(20.dp))
                    }
                    Spacer(Modifier.width(ForgeMetrics.space3))
                    Column(Modifier.weight(1f)) {
                        Text(p.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                        p.note?.let { Text(it, style = Forge.type.caption, color = colors.textSecondary) }
                    }
                    Column(horizontalAlignment = Alignment.End) {
                        Text(p.time, style = Forge.type.headline, color = colors.text)
                        Text(p.range, style = Forge.type.caption, color = colors.textSecondary)
                    }
                }
            }
            t.agedNote?.let { ReportNote(it) }
        }
    }
}

/** The four pace zones as one ladder, as iOS's `PaceZonesCard`. */
@Composable
internal fun PaceZonesCard(t: com.noop.core.CoreTrainingReports.RunTimes, units: UnitSystem) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            ReportHeading(t.pacesTitle)
            // One ladder, as iOS's `pacesCard`: each zone's symbol on its heart-rate zone colour, and a band on one
            // shared scale with slow on the left and fast on the right.
            val slowest = t.paces.maxOfOrNull { it.slowSecPerKm } ?: 1.0
            val fastest = t.paces.minOfOrNull { it.fastSecPerKm } ?: 0.0
            val span = maxOf(1.0, slowest - fastest)
            t.paces.forEach { pace ->
                val (icon, tint) = when (pace.zone) {
                    "easy" -> Icons.Rounded.Spa to ThemeZones.of(2).resolve()
                    "marathon" -> Icons.Rounded.DirectionsRun to ThemeZones.of(3).resolve()
                    "threshold" -> Icons.Rounded.LocalFireDepartment to ThemeZones.of(4).resolve()
                    else -> Icons.Rounded.Bolt to ThemeZones.of(5).resolve()
                }
                Row(Modifier.fillMaxWidth().padding(vertical = 4.dp).semantics(mergeDescendants = true) {},
                    verticalAlignment = Alignment.CenterVertically) {
                    PlanSymbolTile(icon, tint, 40.dp)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row {
                            Text(pace.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                                 modifier = Modifier.weight(1f))
                            Text(if (units == UnitSystem.IMPERIAL) pace.rangeMi else pace.rangeKm,
                                 style = Forge.type.body, color = colors.textSecondary)
                        }
                        val left = ((slowest - pace.slowSecPerKm) / span).toFloat()
                        val right = ((slowest - pace.fastSecPerKm) / span).toFloat()
                        androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(6.dp)) {
                            val r = androidx.compose.ui.geometry.CornerRadius(size.height / 2)
                            drawRoundRect(colors.inset, cornerRadius = r)
                            drawRoundRect(tint, topLeft = androidx.compose.ui.geometry.Offset(left * size.width, 0f),
                                          size = androidx.compose.ui.geometry.Size(maxOf((right - left) * size.width, size.height), size.height),
                                          cornerRadius = r)
                        }
                    }
                }
            }
            ReportNote(t.pacesCaption)
        }
    }
}

/** The fitness test row as iOS's `forgeFitnessTest`: the last test or the offer; tapping it opens the start. */
@Composable
private fun CardioFitnessTestRow(row: com.noop.core.CoreTrainingReports.TestRow, onStart: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        HealthLinkRow(Icons.Rounded.Timer, TrainingLane.Cardio.color, row.title, row.subtitle) { open = true }
    }
    if (open) FitnessTestDialog(onDismiss = { open = false }) { kind -> open = false; onStart(kind) }
}

/** Starting the fitness test (Q78), as iOS's `FitnessTestSheet`: the two tests, how to do them, the warnings and
 *  one Start; the logger then measures the test itself. */
@Composable
private fun FitnessTestDialog(onDismiss: () -> Unit, onStart: (String) -> Unit) {
    val t = rememberCoreWords("fitnessTest") { com.noop.core.CoreFitness.texts() } ?: return
    var kind by remember { mutableStateOf(com.noop.core.CoreFitness.WALK_MILE) }
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(t.title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    listOf(com.noop.core.CoreFitness.WALK_MILE to t.walkName, com.noop.core.CoreFitness.COOPER_12 to t.runName).forEach { (k, label) ->
                        val on = kind == k
                        Box(Modifier.weight(1f).heightIn(min = ForgeMetrics.minHitTarget)
                                .background(if (on) Forge.colors.inset else Color.Transparent, RoundedCornerShape(ForgeMetrics.innerRadius))
                                .clickable(role = androidx.compose.ui.semantics.Role.RadioButton) { kind = k },
                            contentAlignment = Alignment.Center) {
                            Text(label, style = Forge.type.subhead.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                                 color = Forge.colors.text)
                        }
                    }
                }
                Text(if (kind == com.noop.core.CoreFitness.WALK_MILE) t.walkHow else t.runHow, style = Forge.type.body, color = Forge.colors.text)
                Text(t.strapNeeded, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                Text(t.warning, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        },
        confirmButton = {
            androidx.compose.material3.TextButton(onClick = { onStart(kind) }) {
                Text(t.start, color = Forge.colors.trainingAccent, fontWeight = FontWeight.SemiBold)
            }
        },
        dismissButton = { androidx.compose.material3.TextButton(onClick = onDismiss) { Text(androidx.compose.ui.res.stringResource(android.R.string.cancel)) } },
    )
}

/** One best as iOS's `forgeBestRow`: a tile in the Effort colour, the title over its day, the figure at the end. */
@Composable
private fun CardioBestRow(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, day: String, value: String, onOpen: () -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onOpen)
            .padding(vertical = ForgeMetrics.space2).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        ForgeCategoryMark(icon, colors.effort, 40.dp)
        Spacer(Modifier.width(ForgeMetrics.space3))
        Column(Modifier.weight(1f)) {
            Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text, maxLines = 1)
            Text(day, style = Forge.type.caption, color = colors.textSecondary, maxLines = 1)
        }
        Text(value, style = Forge.type.headline, color = colors.text, maxLines = 1)
    }
}

/** The week's sessions, moving time and distance as three figures in one card, as iOS's `forgeWeekFigures`. */
@Composable
private fun CardioWeekFigures(r: CoreTrainingReports.Cardio, units: UnitSystem) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            CardioFigure(integer(r.weekSessions), stringResource(R.string.forge_report_sessions))
            CardioFigure(minutes(r.minutes), stringResource(R.string.forge_report_moving_time))
            CardioFigure(if (r.distanceM > 0) UnitFormatter.distanceFromMeters(r.distanceM, units) else "—",
                         stringResource(R.string.forge_report_distance))
        }
        if (r.weekSessions > 0 && r.sessionsWithDistance < r.weekSessions)
            ReportNote(stringResource(R.string.forge_report_distance_coverage, r.sessionsWithDistance, r.weekSessions))
        if (r.energyKcal > 0) {
            Spacer(Modifier.height(ForgeMetrics.space2))
            Text(stringResource(R.string.forge_cd_kcal_burned, integer(r.energyKcal.roundToInt())), style = Forge.type.caption,
                 color = Forge.colors.textSecondary)
        }
        r.typicalMinutes?.takeIf { r.minutes > 0 }?.let { CardioAgainstUsual(r.minutes, it) }
    }
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.CardioFigure(value: String, label: String) {
    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
        Text(value, style = Forge.type.title2.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text, maxLines = 1)
        Text(label, style = Forge.type.caption, color = Forge.colors.textSecondary, maxLines = 1)
    }
}

/** One session as iOS's `ForgeTileRow`: its sport on a coloured tile, the day with time, distance and pace, a chevron. */
@Composable
private fun CardioSessionRow(session: CoreTrainingReports.CardioSession, units: UnitSystem, divider: Boolean, onOpen: () -> Unit) {
    val colors = Forge.colors
    if (divider) Box(Modifier.padding(start = 68.dp).fillMaxWidth().height(ForgeMetrics.hairline).background(colors.divider))
    val context = LocalContext.current
    val bpmAvg: (Int) -> String = { context.getString(R.string.forge_cd_bpm_avg, it) }
    val parts = buildList {
        add(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.getDefault())
                .withZone(ZoneId.systemDefault()).format(Instant.ofEpochSecond(session.startTs)))
        add(minutes((session.durationS ?: 0.0) / 60))
        session.distanceM?.takeIf { it > 0 }?.let { add(UnitFormatter.distanceFromMeters(it, units)) }
        // The sport's own readout, as iOS's `sessionDetailLine`: pace on foot and in water, speed on a bike or a rower.
        when (session.modality) {
            "foot", "swimming" -> session.paceSecPerKm?.let { add(reportPace(it, session.modality, units)) }
            "cycling", "rowing" -> UnitFormatter.speedFromKilometersPerHour(session.speedKmh, units)?.let { add(it) }
        }
        session.avgHr?.let { add(bpmAvg(it)) }
        session.beatsPerKm?.let { add(StudioText.t("%lld beats/km", it.roundToInt())) }
    }
    Row(Modifier.fillMaxWidth().clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onOpen)
            .padding(horizontal = ForgeMetrics.space4, vertical = 12.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically) {
        ForgeCategoryMark(com.noop.ui.sportIcon(session.sport), colors.effort, 40.dp)
        Spacer(Modifier.width(ForgeMetrics.space3))
        Column(Modifier.weight(1f)) {
            Text(com.noop.ui.WorkoutEditing.shownSport(session.sport), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.text, maxLines = 1)
            // Two lines, so a long readout keeps its unit instead of losing it at the edge.
            Text(parts.joinToString(" · "), style = Forge.type.caption, color = colors.textSecondary, maxLines = 2)
        }
        Icon(Icons.Rounded.KeyboardArrowRight, contentDescription = null, tint = colors.textTertiary)
    }
}

@Composable
private fun ReportRange(days: Int, choose: (Int) -> Unit) {
    ForgeSegmented(windows.map { rangeLabel(it) }, windows.indexOf(days).coerceAtLeast(0), Modifier.fillMaxWidth()) { choose(windows[it]) }
}

@Composable
private fun rangeLabel(days: Int): String = when (days) {
    120 -> stringResource(R.string.forge_report_120_days)
    365 -> stringResource(R.string.forge_th_past_year)
    else -> stringResource(R.string.forge_report_all)
}

@Composable
private fun weekLabel(selection: CoreTrainingReports.Selection) = "${reportDate(selection.monday)} – ${reportDate(selection.sunday)}"

@Composable
private fun ReportWeek(selection: CoreTrainingReports.Selection, choose: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = { choose(selection.weekOffset - 1) }, enabled = selection.weekOffset > selection.minWeekOffset) {
            Icon(Icons.Rounded.KeyboardArrowLeft, stringResource(R.string.forge_report_previous_week), tint = Forge.sceneInk.text)
        }
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
            // Said in words, since the page may open on it by itself.
            if (selection.weekOffset == -1) Text(stringResource(R.string.forge_tr_last_week), style = Forge.type.caption,
                color = Forge.sceneInk.secondary)
            Text(weekLabel(selection), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.sceneInk.text,
                textAlign = TextAlign.Center)
        }
        IconButton(onClick = { choose(selection.weekOffset + 1) }, enabled = selection.weekOffset < 0) {
            Icon(Icons.Rounded.KeyboardArrowRight, stringResource(R.string.forge_report_next_week), tint = Forge.sceneInk.text)
        }
    }
}

/**
 * Time is spaced by timestamps; a missing measurement breaks the line and never becomes zero. [figure] and [spoken]
 * are how TalkBack hears the values; a pace has no spoken figure of its own yet, so it is said by its latest value,
 * the range standing in words over the chart.
 */
@Composable
internal fun ReportChart(points: List<CoreTrainingReports.Point>, tint: Color, label: String, figure: ChartFigure?,
                         spoken: (Double) -> Double = { it }, heading: Boolean = true, date: (CoreTrainingReports.Point) -> String = { reportDate(it.day) },
                         format: (Double) -> String) {
    val ordered = points.sortedBy { it.startTs }
    val valid = ordered.filter { it.value?.isFinite() == true }
    if (heading) ReportHeading(label)
    if (valid.isEmpty()) { ReportNote(stringResource(R.string.forge_no_data)); return }
    val lo = valid.minOf { it.value!! }; val hi = valid.maxOf { it.value!! }
    val span = (hi - lo).takeIf { it > 0 } ?: maxOf(1.0, kotlin.math.abs(hi) * 0.1)
    val lower = lo - span * 0.1; val upper = hi + span * 0.1
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        ReportNote(format(lo)); ReportNote(format(hi))
    }
    val last = valid.last()
    val latest = listOf(label, date(last), format(last.value!!)).joinToString(", ")
    val grid = Forge.colors.inset
    val reader = rememberChartReader(valid)
    val first = ordered.first().startTs
    val length = (ordered.last().startTs - first).coerceAtLeast(1)
    val spots = remember(valid) { ForgeChartReadingMath.spots(valid.map { it.startTs.toDouble() to it.value!! }) }
    val read = { i: Int -> valid.getOrNull(i)?.let { ChartReading(format(it.value!!), date(it)) } }
    ForgeChartReadout(reader, valid.lastIndex, reading = read)
    Canvas(Modifier.fillMaxWidth().height(ForgeMetrics.chartHeight)
        .forgeChartReading(reader, spots.size) { at, size ->
            val pad = size.width * 0.02f
            ForgeChartReadingMath.spot(first + length * ((at.x - pad) / (size.width - 2 * pad)).toDouble(), spots)
        }
        .forgeChartMark(reader) { i ->
            valid.getOrNull(i)?.let { p ->
                val pad = ForgeMetrics.space2.toPx()
                val x = if (ordered.last().startTs == first) size.width / 2 else pad + (size.width - pad * 2) * ((p.startTs - first).toDouble() / length).toFloat()
                ChartMark(x, pad + (size.height - pad * 2) * (1 - (p.value!! - lower) / (upper - lower)).toFloat(), tint)
            }
        }
        .forgeChartSteps(reader, spots.size, read).then(
        if (figure == null) Modifier.semantics { contentDescription = latest }
        else Modifier.spokenChart(label, valid.map { spoken(it.value!!) }, figure))) {
        val padding = ForgeMetrics.space2.toPx()
        val start = ordered.first().startTs; val end = ordered.last().startTs
        val width = size.width - padding * 2; val height = size.height - padding * 2
        drawLine(grid, Offset(padding, size.height - padding), Offset(size.width - padding, size.height - padding), ForgeMetrics.hairline.toPx())
        var previous: Offset? = null
        ordered.forEach { point ->
            val value = point.value?.takeIf { it.isFinite() }
            if (value == null) previous = null else {
                val x = if (end == start) size.width / 2 else padding + width * ((point.startTs - start).toDouble() / (end - start)).toFloat()
                val y = padding + height * (1 - (value - lower) / (upper - lower)).toFloat()
                val current = Offset(x, y)
                previous?.let { drawLine(tint, it, current, ForgeMetrics.hairline.toPx() * 2) }
                drawCircle(tint, ForgeMetrics.hairline.toPx() * 3, current)
                previous = current
            }
        }
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        ReportNote(date(ordered.first())); ReportNote(date(ordered.last()))
    }
}

@Composable
private fun ReportUnavailable(retry: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        ReportNote(stringResource(R.string.forge_report_load_failed))
        TextButton(onClick = retry) { Text(stringResource(R.string.forge_report_retry)) }
    }
}

@Composable
private fun ReportFacts(items: List<Pair<String, String>>) {
    ForgeCard(Modifier.fillMaxWidth()) { items.forEach { (name, value) -> ReportFact(name, value) } }
}

@Composable
internal fun ReportFact(label: String, value: String) {
    Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
        Text(label, style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
        Text(value, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text,
            textAlign = TextAlign.End, modifier = Modifier.weight(1f))
    }
}

@Composable
internal fun ReportNote(text: String) { Text(text, style = Forge.type.caption, color = Forge.colors.textSecondary) }
@Composable
internal fun ReportHeading(text: String) { Text(text, style = Forge.type.headline, color = Forge.colors.text) }
@Composable
private fun ReportRow(title: String, subtitle: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            ReportNote(subtitle)
        }
        Icon(Icons.Rounded.KeyboardArrowRight, contentDescription = null, tint = Forge.colors.textTertiary)
    }
}
@Composable
internal fun ReportPicker(title: String, choices: List<String>, choose: (Int) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().clickable(enabled = choices.isNotEmpty()) { expanded = true }.padding(vertical = ForgeMetrics.space2),
        verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = Forge.type.headline, color = Forge.colors.text, modifier = Modifier.weight(1f))
        // The menu opens at the arrows, on the side the row is read to, and not at the row's start.
        Box {
            Icon(Icons.Rounded.UnfoldMore, null, tint = Forge.colors.textSecondary)
            DropdownMenu(expanded, { expanded = false }, Modifier.heightIn(max = ForgeMetrics.chartHeight)) {
                choices.forEachIndexed { index, choice -> DropdownMenuItem(text = { Text(choice) }, onClick = { expanded = false; choose(index) }) }
            }
        }
    }
}
@Composable
private fun ReportDivider() { Spacer(Modifier.height(ForgeMetrics.space2)) }

@Composable
internal fun strengthUnits(): UnitSystem {
    val context = LocalContext.current
    return when (NoopPrefs.of(context).getString("training.weightUnit", null)) {
        "pounds" -> UnitSystem.IMPERIAL
        "kilograms" -> UnitSystem.METRIC
        else -> UnitPrefs.system(context)
    }
}
internal fun sessionDate(ts: Long): String = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
    .withLocale(Locale.getDefault()).withZone(ZoneId.systemDefault()).format(Instant.ofEpochSecond(ts))
private fun integer(value: Int): String = NumberFormat.getIntegerInstance(Locale.getDefault()).format(value)
private fun decimal(value: Double, digits: Int): String = NumberFormat.getNumberInstance(Locale.getDefault()).apply {
    maximumFractionDigits = digits; minimumFractionDigits = digits
}.format(value)
private fun signed(value: Double, format: (Double) -> String): String = (if (value < 0) "−" else "+") + format(kotlin.math.abs(value))
private fun mass(kg: Double, units: UnitSystem): String = strengthWeight(kg, units)
private fun minutes(value: Double): String = "${integer(value.roundToInt())} min"
internal fun reportPace(secondsPerKm: Double, modality: String, units: UnitSystem): String {
    if (modality != "swimming") return UnitFormatter.paceFromSecPerKm(secondsPerKm, units)
    val seconds = (secondsPerKm / 10).roundToInt()
    return "${seconds / 60}:${(seconds % 60).toString().padStart(2, '0')} /100 m"
}
internal fun cardioRate(rate: Double, metric: String, modality: String, units: UnitSystem): String = when {
    metric == "speed" -> UnitFormatter.speedFromKilometersPerHour(rate, units) ?: "—"
    modality == "swimming" -> "${decimal(rate / 10, 1)} s/100 m"
    else -> "${decimal(if (units == UnitSystem.IMPERIAL) rate / UnitFormatter.MILES_PER_KILOMETER else rate, 1)} s/${UnitFormatter.distanceUnit(units)}"
}

private fun reportDate(day: String): String = java.time.LocalDate.parse(day)
    .format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.getDefault()))
