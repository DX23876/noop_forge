package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.IosShare
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.HeartRateRecovery
import com.noop.analytics.RouteMath
import com.noop.analytics.WorkoutSport
import com.noop.core.CoreGoals
import com.noop.core.CoreRead
import com.noop.core.CoreSensors
import com.noop.core.CoreTrainingSession
import com.noop.core.CoreWorkouts
import com.noop.core.StudioText
import com.noop.data.HrBucket
import com.noop.data.WorkoutRow
import com.noop.ingest.RouteExport
import com.noop.location.RoutePointStore
import com.noop.ui.AppViewModel
import com.noop.ui.IntervalCore
import com.noop.ui.Palette
import com.noop.ui.ProfileStore
import com.noop.ui.RouteCanvas
import com.noop.ui.RouteExportShare
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import com.noop.ui.WorkoutEditing
import com.noop.ui.WorkoutSource
import com.noop.ui.parseZonePercents
import com.noop.ui.workoutSourceLabel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

/*
 * One recorded workout, in the order and words of iOS's workout page (`WorkoutDetailView.forgeBody`): the figures, the
 * route, its heights, its splits, the pulse with its zones, the recovery, the night after, the rating and the export.
 * Figures that need arithmetic come from the core; this file only lays them out.
 *
 * Analysis migration required: no.
 */

/**
 * Opens [row]'s page over the tabs. [actions] is the "•••" of the place that opened it, for the row the page shows by now, with what to
 * call when it changed the workout's times: the page then goes on with the row in force.
 */
@Composable
internal fun ForgeWorkoutDetail(vm: AppViewModel, row: WorkoutRow, onDismiss: () -> Unit,
                                actions: (@Composable (WorkoutRow, (WorkoutRow) -> Unit) -> Unit)? = null) {
    var now by remember(row) { mutableStateOf(row) }
    val menu: (@Composable () -> Unit)? = if (actions == null) null else ({ actions(now) { now = it } })
    ForgeOverlayPage(onDismiss) {
        // A page brings its own ground: drawn bare, the list underneath showed through it.
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
            // A logged strength session opens its own page, with its exercises and sets (iOS `ForgeWorkoutDetailHost`).
            when (val logged = rememberLoggedStrength(row)) {
                null -> Column(Modifier.fillMaxSize().statusBarsPadding().padding(ForgeMetrics.screenPadding)) { ForgePageLoading(cards = 3) }
                "" -> WorkoutDetailPage(vm, now, onDismiss, { now = it }, menu)
                else -> ForgeTrainingSessionDetailPage(logged, actions = actions, onClose = onDismiss)
            }
        }
    }
}

/** The id of the strength session logged behind [row]; empty when there is none, null while it is looked up. */
@Composable
private fun rememberLoggedStrength(row: WorkoutRow): String? {
    val context = LocalContext.current
    val asks = row.sport.trim().lowercase() in STRENGTH_SPORTS
    var found by remember(row) { mutableStateOf(if (asks) null else "") }
    LaunchedEffect(row) {
        if (asks) found = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreTrainingSession.read(CoreTrainingSession.startingAt(row.startTs), ProfileStore.from(context).hrMax.toDouble(), null,
                                     dismissedTrainingWorkouts(context))?.takeIf { it.summary != null }?.id.orEmpty()
        }
    }
    return found
}

@Composable
private fun WorkoutDetailPage(vm: AppViewModel, row: WorkoutRow, onClose: () -> Unit, changed: (WorkoutRow) -> Unit,
                              actions: (@Composable () -> Unit)?) {
    val context = LocalContext.current
    val units = UnitPrefs.distanceSystem(context)
    val id = CoreTrainingSession.startingAt(row.startTs)
    val seconds = row.durationS ?: (row.endTs - row.startTs).toDouble()

    var curve by remember(row) { mutableStateOf<List<HrBucket>>(emptyList()) }
    var zones by remember(row) { mutableStateOf<List<Double>?>(null) }
    var zonesImported by remember(row) { mutableStateOf(false) }
    var recovery by remember(row) { mutableStateOf<HeartRateRecovery.Result?>(null) }
    var steps by remember(row) { mutableStateOf<Int?>(null) }
    var peak by remember(row) { mutableStateOf(row.maxHr) }
    var heartRead by remember(row) { mutableStateOf(false) }
    LaunchedEffect(row) {
        curve = vm.workoutHrBuckets(row.startTs, row.endTs, row.source, row.deviceId)
        // A split the source measured stands; only a row without one is counted from the strap's pulse.
        val imported = parseZonePercents(row.zonesJSON)
        zonesImported = imported != null && seconds > 0
        zones = if (zonesImported) imported?.map { seconds / 60 * it / 100 }
                else vm.workoutZoneMinutes(row.startTs, row.endTs, row.source, row.deviceId)
        heartRead = true
        // From the readings themselves: the curve holds averages, whose highest stays below the real peak.
        if (row.maxHr == null) peak = vm.workoutPeakHr(row.startTs, row.endTs, row.source, row.deviceId)
        steps = if (WorkoutSport.isOnFoot(row.sport)) vm.workoutSteps(row.startTs, row.endTs) else null
        recovery = vm.workoutHeartRateRecovery(row.startTs, row.endTs, row.source, row.deviceId)
    }

    var energy by remember(row) { mutableStateOf<CoreWorkouts.ShownEnergy?>(null) }
    var energyRead by remember(row) { mutableStateOf(false) }
    var splits by remember(row) { mutableStateOf<CoreTrainingSession.Splits?>(null) }
    var laps by remember(row) { mutableStateOf<org.json.JSONObject?>(null) }
    var measures by remember(row) { mutableStateOf<org.json.JSONObject?>(null) }
    var goals by remember(row) { mutableStateOf<List<String>>(emptyList()) }
    LaunchedEffect(row, units) {
        val imperial = units == UnitSystem.IMPERIAL
        energy = withContext(Dispatchers.IO) {
            CoreWorkouts.shownEnergy(context, row.startTs, row.endTs, row.sport, row.source, row.durationS, row.energyKcal,
                                     row.avgHr, row.distanceM)
        }
        energyRead = true
        splits = withContext(Dispatchers.IO) {
            RoutePointStore.load(context, row.startTs, row.sport)?.let { points ->
                val heart = vm.workoutHrBuckets(row.startTs, row.endTs, row.source, row.deviceId)
                    .map { CoreTrainingSession.HeartPoint(it.bucket, it.avgBpm) }
                CoreTrainingSession.splits(RoutePointStore.within(points, row.startTs, row.endTs), heart, row.sport, imperial)
            }
        }
        laps = withContext(Dispatchers.Default) { IntervalCore.laps(row.deviceId, row.startTs, row.sport, imperial) }
        goals = withContext(Dispatchers.IO) {
            CoreGoals.lines(context, dismissedTrainingWorkouts(context), workoutId = id)?.workout.orEmpty()
        }
        // Last: it looks at many earlier sessions for the comparison.
        measures = withContext(Dispatchers.IO) { CoreSensors.workoutCard(context, row.startTs) }
    }

    var revision by remember { mutableIntStateOf(0) }
    var session by remember(row) { mutableStateOf<CoreTrainingSession.Output?>(null) }
    LaunchedEffect(row, revision) {
        session = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreTrainingSession.read(id, ProfileStore.from(context).hrMax.toDouble(), null, dismissedTrainingWorkouts(context))
        }
        if (revision > 0) withContext(Dispatchers.IO) { com.noop.notif.SessionRatingReminderWorker.synchronize(context) }
    }
    val echo = rememberSessionEcho(row.startTs, revision)
    val usual = rememberActivityUsual(row.sport)
    val route = remember(row.routePolyline) { row.routePolyline?.let { RouteMath.decode(it) }.orEmpty() }

    BackHandler { onClose() }
    SettingsColumn {
        PageTitle(rememberSessionName(row), onClose, trailing = actions)
        Text(whenLine(row), style = Forge.type.subhead, color = Forge.sceneInk.secondary,
             modifier = Modifier.padding(horizontal = ForgeMetrics.space1))
        WorkoutStopSlot(vm, row, changed)
        ForgeGoalLines(goals)
        WorkoutFigures(row, seconds, curve, peak, energy, energyRead, steps, units)
        WorkoutBestTimesLine(row)
        if (route.size >= 2) RouteCard(row, route.size, seconds, units)
        WorkoutWaysLink(row)
        splits?.let { s ->
            s.elevation?.let { RouteElevationCard(it) }
            RouteSplitsCard(s)
        }
        laps?.let { LapsCard(it) }
        measures?.let { WorkoutMeasuresCards(it) }
        ReserveRideCard(row)
        HeartCard(row, curve, zones, zonesImported, heartRead)
        recovery?.let { RecoveryCard(it) }
        echo?.let { ForgeCard(Modifier.fillMaxWidth()) { SessionEchoContent(it) } }
        usual?.let { ForgeCard(Modifier.fillMaxWidth()) { ActivityUsualLine(it) } }
        session?.let { s -> SessionRatingCard(id, s.rating) { revision++ } }
        row.notes?.takeIf { it.isNotBlank() }?.let { note ->
            ForgeCard(Modifier.fillMaxWidth()) {
                CardTitle(StudioText.t("Notes"))
                Spacer(Modifier.height(ForgeMetrics.space2))
                Text(UnitFormatter.volumeNoteInUnit(note, strengthUnits()), style = Forge.type.body, color = Forge.colors.text)
            }
        }
        SharePictureRow(row)
        if (route.size >= 2 || curve.isNotEmpty() || row.avgHr != null) ExportRow(row, route)
        IntervalsICUWorkoutAction(row)
    }
}

/** "Sunday, 1 November · 18:36 to 20:03" in the reader's language. */
@Composable
private fun whenLine(row: WorkoutRow): String {
    val clock = rememberClockFormatter()
    val start = Instant.ofEpochSecond(row.startTs).atZone(ZoneId.systemDefault())
    val locale = Locale.getDefault()
    val day = start.format(DateTimeFormatter.ofPattern(
        android.text.format.DateFormat.getBestDateTimePattern(locale, "EEEEdMMMM"), locale))
    if (row.endTs <= row.startTs) return "$day · ${start.format(clock)}"
    val end = Instant.ofEpochSecond(row.endTs).atZone(ZoneId.systemDefault())
    return StudioText.t("%@ · %@ to %@", day, start.format(clock), end.format(clock))
}

private fun length(seconds: Double): String {
    if (seconds <= 0) return "–"
    val total = seconds.roundToInt()
    val h = total / 3600
    val m = total % 3600 / 60
    return if (h > 0) StudioText.t("%lldh %lldm", h, m) else StudioText.t("%lldm", m)
}

private fun whole(value: Int): String = NumberFormat.getIntegerInstance(Locale.getDefault()).format(value)

/** A ride reads in speed, everything else in pace (iOS `showsSpeed`). */
internal fun showsSpeed(sport: String): Boolean =
    sport.lowercase(Locale.ROOT).let { s -> listOf("cycl", "bik", "ride", "spin").any { it in s } }

/** The pace or speed over the whole workout, or a dash. */
private fun motion(row: WorkoutRow, seconds: Double, units: UnitSystem): String {
    val metres = row.distanceM?.takeIf { it > 0 } ?: return "–"
    if (seconds <= 0) return "–"
    return if (showsSpeed(row.sport)) UnitFormatter.speedFromKilometersPerHour(metres / 1000 / (seconds / 3600), units) ?: "–"
           else UnitFormatter.paceFromSecPerKm(seconds / (metres / 1000), units)
}

@Composable
private fun WorkoutFigures(row: WorkoutRow, seconds: Double, curve: List<HrBucket>, peak: Int?,
                           energy: CoreWorkouts.ShownEnergy?, energyRead: Boolean, steps: Int?, units: UnitSystem) {
    val effort = rememberEffortFormat()
    val distance = row.distanceM?.takeIf { it > 0 }
    // A source that stored no pulse of its own still has the readings of the curve below.
    val average = row.avgHr ?: curve.takeIf { it.isNotEmpty() }?.map { it.avgBpm }?.average()?.roundToInt()
    fun pulse(label: String, bpm: Int?) = WorkoutFigure(StudioText.t(label), bpm?.toString() ?: "–", unit = bpm?.let { "bpm" })
    ForgeCard(Modifier.fillMaxWidth()) {
        FigureGrid(listOfNotNull(
            WorkoutFigure(StudioText.t("time"), length(seconds)),
            distance?.let { WorkoutFigure(StudioText.t("distance"), UnitFormatter.distanceFromMeters(it, units)) },
            distance?.let { WorkoutFigure(StudioText.t(if (showsSpeed(row.sport)) "speed" else "pace"), motion(row, seconds, units)) },
            pulse("avg heart", average),
            if (distance == null) pulse("peak heart", peak) else null,
            row.strain?.let { WorkoutFigure(StudioText.t("Effort"), effort(it), tint = Palette.effortColor) },
            WorkoutFigure(StudioText.t("kcal"), energy?.text ?: if (energyRead) "–" else "…"),
            steps?.let { WorkoutFigure(StudioText.t("steps"), whole(it)) },
        ))
        Spacer(Modifier.height(14.dp))
        Text(listOfNotNull(sourceWord(row), energy?.source).joinToString(" · "), style = Forge.type.footnote,
             color = Forge.colors.textTertiary)
    }
}

/** Where the workout came from, in iOS's words; Health Connect, Hevy and WHOOP are names and stay as they are. */
private fun sourceWord(row: WorkoutRow): String = when (WorkoutEditing.classify(row.source)) {
    WorkoutSource.DETECTED -> StudioText.t("Detected")
    WorkoutSource.MANUAL -> StudioText.t("Manual")
    WorkoutSource.LIFTING -> if (CoreWorkouts.isHevyAccount(row.source)) "Hevy" else StudioText.t("Lifting")
    WorkoutSource.ACTIVITY_FILE -> StudioText.t("File")
    else -> workoutSourceLabel(row.deviceId, row.source).let { if (it == "HC") "Health Connect" else it }
}

@Composable
private fun RouteCard(row: WorkoutRow, points: Int, seconds: Double, units: UnitSystem) {
    val imported = WorkoutEditing.classify(row.source).let { it != WorkoutSource.MANUAL && it != WorkoutSource.DETECTED }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            CardTitle(StudioText.t("Route"), StudioText.t(if (imported) "Imported" else "Recorded on device"))
            RouteCanvas(row.routePolyline.orEmpty(), Modifier.semantics {
                contentDescription = StudioText.t("Route") + ", " + UnitFormatter.distanceFromMeters(row.distanceM ?: 0.0, units)
            })
            FigureGrid(listOf(
                WorkoutFigure(StudioText.t("Distance"), row.distanceM?.let { UnitFormatter.distanceFromMeters(it, units) } ?: "–"),
                WorkoutFigure(StudioText.t(if (showsSpeed(row.sport)) "Avg speed" else "Avg pace"), motion(row, seconds, units)),
                WorkoutFigure(StudioText.t("Points"), whole(points)),
            ))
            if (!imported) Text(
                StudioText.t("Your GPS route for this session, recorded and stored on your device. Nothing leaves your phone."),
                style = Forge.type.footnote, color = Forge.colors.textTertiary)
        }
    }
}

/** The phases of a guided workout, one line each, from the core. */
@Composable
internal fun LapsCard(laps: org.json.JSONObject) {
    val list = laps.optJSONArray("laps")?.takeIf { it.length() > 0 } ?: return
    ForgeCard(Modifier.fillMaxWidth()) {
        CardTitle(laps.optString("title"))
        for (i in 0 until list.length()) {
            val lap = list.optJSONObject(i) ?: continue
            if (i > 0) HorizontalDivider(color = Forge.colors.divider)
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp).semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(lap.optString("title"), Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                Text(lap.optString("line"), Modifier.weight(1f), style = Forge.type.footnote, textAlign = TextAlign.End,
                     color = if (lap.optBoolean("skipped")) Forge.colors.textTertiary else Forge.colors.textSecondary)
            }
        }
    }
}

@Composable
private fun HeartCard(row: WorkoutRow, curve: List<HrBucket>, zones: List<Double>?, zonesImported: Boolean, read: Boolean) {
    val split = zones?.takeIf { it.sum() > 0 }
    // With an average from its source, "nothing was recorded" would contradict the figure above.
    if (curve.size < 2 && split == null && (!read || row.avgHr != null)) return
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            when {
                curve.size > 1 -> {
                    CardTitle(StudioText.t("Heart rate"), row.avgHr?.let { StudioText.t("avg %lld", it) })
                    HeartCurve(row, curve)
                    split?.let { ZoneBand(it, zonesImported) }
                    // The stored average can be corrected by hand while the curve stays the recorded one.
                    val captured = row.strain != null || !row.zonesJSON.isNullOrEmpty()
                    if (captured && row.avgHr != null && abs(row.avgHr - curve.map { it.avgBpm }.average()) > 3) {
                        Quiet("The average above was edited. The graph, zones and Effort stay from the recorded session.")
                    }
                }
                split != null -> {
                    CardTitle(StudioText.t("Heart rate zones"))
                    ZoneBand(split, zonesImported)
                }
                else -> Quiet("No heart-rate samples were recorded over this session's window.")
            }
        }
    }
}

@Composable
private fun Quiet(key: String) = Text(StudioText.t(key), style = Forge.type.footnote, color = Forge.colors.textTertiary)

@Composable
private fun HeartCurve(row: WorkoutRow, curve: List<HrBucket>) {
    val context = LocalContext.current
    val clock = rememberClockFormatter()
    var inZones by rememberSaveable(row.startTs) { mutableStateOf(false) }
    val values = remember(curve) { curve.map { it.avgBpm } }
    val zoneSet = remember { ProfileStore.from(context.applicationContext).hrZoneSet }
    val quiet = Forge.colors.textTertiary
    fun at(ts: Long) = Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault()).format(clock)
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(StudioText.t("%lld bpm", values.max().roundToInt()), style = Forge.type.caption, color = quiet)
        com.noop.ui.LineChart(
            values = values,
            modifier = Modifier.fillMaxWidth().height(150.dp),
            color = Palette.effortColor,
            fill = true,
            selectionEnabled = true,
            timestamps = remember(curve) { curve.map { it.bucket } },
            gaps = remember(curve) { com.noop.core.CoreCharts.gaps(com.noop.core.CoreCharts.Kind.PULSE, curve.map { it.bucket }).map { it.mark() } },
            pointColors = if (inZones) values.map { v ->
                zoneSet.zoneNumber(v).let { if (it > 0) Palette.hrZoneColor(it) else quiet }
            } else null,
            formatValue = { v -> StudioText.t("%lld bpm", v.roundToInt()) },
        )
        Row(Modifier.fillMaxWidth()) {
            Text(at(curve.first().bucket), style = Forge.type.caption, color = quiet)
            Text(StudioText.t("%lld bpm", values.min().roundToInt()), Modifier.weight(1f), textAlign = TextAlign.Center,
                 style = Forge.type.caption, color = quiet)
            Text(at(curve.last().bucket), style = Forge.type.caption, color = quiet)
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.l10n_workouts_screen_hr_zones_293d7175), Modifier.weight(1f), style = Forge.type.footnote,
                 color = Forge.colors.textSecondary)
            Switch(checked = inZones, onCheckedChange = { inZones = it })
        }
    }
}

/** The split as one band, with the minutes of every zone the session reached under it (iOS `forgeZoneBand`). */
@Composable
private fun ZoneBand(minutes: List<Double>, imported: Boolean) {
    val shown = minutes.mapIndexed { i, m -> (i + 1) to m }.filter { it.second > 0 }
    val total = shown.sumOf { it.second }
    val spoken = StudioText.t("Heart rate zones") + ": " + shown.joinToString(", ") { (zone, m) -> zoneWord(zone) + " " + length(m * 60) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Column(Modifier.clearAndSetSemantics { contentDescription = spoken }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth().height(12.dp).clip(CircleShape), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                shown.forEach { (zone, m) ->
                    Box(Modifier.weight((m / total).toFloat().coerceAtLeast(0.01f)).height(12.dp).background(Palette.hrZoneColor(zone)))
                }
            }
            // Two columns of whole names: five zones in one row cut every name to three letters.
            shown.chunked(2).forEach { pair ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    pair.forEach { (zone, m) ->
                        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Box(Modifier.size(8.dp).background(Palette.hrZoneColor(zone), CircleShape))
                            Text(zoneWord(zone), Modifier.weight(1f), style = Forge.type.caption, color = Forge.colors.textSecondary)
                            Text(length(m * 60), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                        }
                    }
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
        Quiet(if (imported) "WHOOP's imported per-zone split for this session."
              else "Time in each heart-rate zone, from the strap's pulse during this session. Approximate.")
    }
}

@Composable
private fun RecoveryCard(r: HeartRateRecovery.Result) {
    if (!r.hasMeasurement) return
    // A drop reads as "−32"; a pulse that went on rising stands without a sign, as on iOS.
    fun drop(value: Int?) = value?.let { if (it > 0) "−$it" else "${-it}" }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            CardTitle(StudioText.t("Recovery after"), StudioText.t("Peak %lld bpm", r.endHr))
            Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(drop(r.after1Minute) ?: "–", Modifier.alignByBaseline(), style = Forge.type.title1, color = Forge.colors.text)
                Text(StudioText.t("bpm in the first minute"), Modifier.alignByBaseline(), style = Forge.type.subhead,
                     color = Forge.colors.textSecondary)
            }
            FigureGrid(listOf("after 2 min" to r.after2Minutes, "after 5 min" to r.after5Minutes).map { (label, value) ->
                WorkoutFigure(StudioText.t(label), drop(value) ?: "–", unit = value?.let { "bpm" })
            }, columns = 2)
            Quiet("How far your heart rate fell after the end of the effort. A larger drop is a sign of fitness.")
        }
    }
}

/** The picture of this workout, to send or to post (iOS's row beside "Export workout"). */
@Composable
private fun SharePictureRow(row: WorkoutRow) {
    var sharing by rememberSaveable(row.startTs) { mutableStateOf(false) }
    ActionRow(Icons.Rounded.Image, StudioText.t("Share a picture"), StudioText.t("To send or post, with the way around your home hidden")) { sharing = true }
    if (sharing) WorkoutPictureSheet(row, onDismiss = { sharing = false })
}

@Composable
private fun ActionRow(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, detail: String, menu: @Composable () -> Unit = {}, onClick: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick),
            horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, tint = Forge.colors.textSecondary, modifier = Modifier.size(20.dp))
            Column(Modifier.weight(1f)) {
                Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                Text(detail, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
            // A menu opens at the end of the row it belongs to.
            Box {
                Icon(Icons.Rounded.ChevronRight, null, tint = Forge.colors.textTertiary)
                menu()
            }
        }
    }
}

@Composable
private fun ExportRow(row: WorkoutRow, route: List<RouteMath.LatLng>) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var choosing by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(choosing) { if (choosing) note = com.noop.core.CoreWayPlan.files(context).json?.optString("noteText") }
    fun export(format: RouteExport.Format) {
        choosing = false
        scope.launch { RouteExportShare.share(context, format, route, row) }
    }
    ActionRow(Icons.Rounded.IosShare, StudioText.t("Export workout"), StudioText.t("For Strava, Garmin Connect and other apps"), menu = {
        DropdownMenu(expanded = choosing, onDismissRequest = { choosing = false }) {
            if (route.size >= 2) {
                // Whether the file leaves out home: said before it is sent.
                note?.let { Text(it, Modifier.widthIn(max = 280.dp).padding(horizontal = 12.dp, vertical = 8.dp),
                                  style = Forge.type.caption, color = Forge.colors.textSecondary) }
                DropdownMenuItem(text = { Text(StudioText.t("GPX — Strava, Garmin, most apps")) }, onClick = { export(RouteExport.Format.GPX) })
            }
            DropdownMenuItem(text = { Text(StudioText.t("FIT — Garmin Connect")) }, onClick = { export(RouteExport.Format.FIT) })
        }
    }) { choosing = true }
}
