package com.noop.ui.forge

import com.noop.location.GpsSession
import androidx.core.content.ContextCompat
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.material3.TextButton
import androidx.compose.material3.Icon
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.LocationOff
import androidx.compose.material.icons.Icons
import android.provider.Settings
import android.net.Uri
import android.location.LocationManager
import android.content.Intent
import android.Manifest
import kotlinx.coroutines.withContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.Dispatchers
import com.noop.ui.UnitFormatter
import androidx.compose.runtime.produceState
import androidx.compose.runtime.mutableStateOf
import android.content.pm.PackageManager
import com.noop.ui.Palette
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.ChartFigure
import com.noop.core.CoreTrainingSession
import com.noop.core.StudioText
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem

/*
 * What a recorded route says about a workout: its height profile (iOS `WorkoutElevationCard`) and its distance splits
 * (iOS `WorkoutRecordingSectionsView`). Every figure comes from the core (`workout.splits`).
 *
 * Analysis migration required: no.
 */

/** A small headline inside a card with what belongs to it at the end, as iOS's `forgeTitle`. */
@Composable
internal fun CardTitle(title: String, trailing: String? = null) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f).semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
        trailing?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
    }
}

/** Figures in columns of the same width, value over label (iOS's stat grid). */
@Composable
internal fun FigureGrid(figures: List<WorkoutFigure>, columns: Int = 3) {
    val perRow = if (androidx.compose.ui.platform.LocalDensity.current.fontScale >= 1.5f) 2 else columns
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        figures.chunked(perRow).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                row.forEach { f ->
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(f.value, Modifier.alignByBaseline(), style = Forge.type.headline, color = f.tint ?: Forge.colors.text)
                            f.unit?.let { Text(it, Modifier.alignByBaseline(), style = Forge.type.caption, color = Forge.colors.textSecondary) }
                        }
                        Text(f.label, style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    }
                }
                repeat(perRow - row.size) { androidx.compose.foundation.layout.Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

internal data class WorkoutFigure(val label: String, val value: String, val unit: String? = null, val tint: Color? = null)

/** The colour of a climb: level and downhill quiet, from 3 % the Effort colour, from 8 % its bright one (iOS `ElevationGradeStyle`). */
@Composable
private fun gradeColours(): (Double) -> Color {
    val level = strengthAccent()
    val climb = Palette.effortColor
    val steep = Palette.effortBright
    return { grade -> if (grade >= 0.08) steep else if (grade >= 0.03) climb else level }
}

@Composable
internal fun RouteElevationCard(e: CoreTrainingSession.Elevation) {
    val colour = gradeColours()
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            CardTitle(StudioText.t("Elevation"), "↑ " + e.climbed)
            ElevationProfile(e, colour)
            FigureGrid(listOfNotNull(
                WorkoutFigure(StudioText.t("Climbed"), e.climbed),
                WorkoutFigure(StudioText.t("Descended"), e.descended),
                e.steepest?.let { WorkoutFigure(StudioText.t("Steepest"), it, tint = if (e.steepestGrade >= 0.03) colour(e.steepestGrade) else null) },
                e.flat?.let { WorkoutFigure(StudioText.t("On the flat"), it) },
            ), columns = 2)
            Text(listOfNotNull(StudioText.t("Counted from your phone's barometer."),
                               e.flat?.let { StudioText.t("On the flat: the pace this effort equals on level ground (Minetti 2002).") })
                     .joinToString(" "),
                 style = Forge.type.footnote, color = Forge.colors.textTertiary)
        }
    }
}

/** How long the live route rests before it is counted again: five seconds at first, half a minute for a way of hours. */
internal fun liveRoutePauseMs(points: Int): Long = (5_000L + points * 2L).coerceAtMost(30_000L)

/**
 * What the route of the running workout says, read again every few seconds: the state of the GPS, the pace now, the height and the
 * kilometres so far (iOS `LiveWorkoutRouteCard`, `LiveWorkoutElevationPage`, `LiveWorkoutSectionsPage`).
 */
@Composable
internal fun LiveRouteCards(sport: String, isPaused: Boolean) {
    val c = LocalContext.current
    val imperial = UnitPrefs.distanceSystem(c) == UnitSystem.IMPERIAL
    var height by remember { mutableStateOf<Double?>(null) }
    val read by produceState<CoreTrainingSession.Splits?>(null, sport, imperial) {
        var counted = -1
        while (true) {
            // The whole way is counted each time: not without a new point, and less often the longer it is.
            val points = GpsSession.state.value.points
            if (points.size != counted) {
                value = withContext(Dispatchers.Default) {
                    CoreTrainingSession.splits(points, emptyList(), sport, imperial, live = true)
                } ?: value
                counted = points.size
            }
            height = GpsSession.seaLevelHeightM()
            delay(liveRoutePauseMs(points.size))
        }
    }
    GpsStatusLine(isPaused)
    read?.recent?.let { now ->
        ForgeCard(Modifier.fillMaxWidth()) { FigureGrid(listOf(WorkoutFigure(StudioText.t("Current · last 30 seconds"), now)), columns = 1) }
    }
    LiveElevationCard(read?.elevation, height, imperial)
    read?.let { RouteSplitsCard(it) }
}

/** One line on the GPS, there while paused and when the permission or the signal is missing, so a start with GPS never fails in silence. */
@Composable
private fun GpsStatusLine(isPaused: Boolean) {
    val c = LocalContext.current
    val s by GpsSession.state.collectAsState()
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(1_000); now = System.currentTimeMillis() } }
    val isAllowed = remember(now / 5_000) { ContextCompat.checkSelfPermission(c, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED }
    val isOn = remember(now / 5_000) { c.getSystemService(LocationManager::class.java)?.isProviderEnabled(LocationManager.GPS_PROVIDER) == true }
    val last = GpsSession.motion
    val kept = if (s.points.size > 1) "Only the captured route will be saved." else "The workout will be saved without a route."
    val isResting = isAllowed && isOn && (isPaused || s.paused)
    val (title, detail) = when {
        !isAllowed -> "Location access is off" to kept
        !isOn -> "GPS unavailable" to kept
        isResting -> "Route paused" to "No new route points are recorded while paused."
        s.points.isEmpty() -> "Finding GPS" to "Workout time is already recording."
        last?.stationary != true && (last == null || now - last.tMs > 10_000) -> "GPS interrupted" to "Waiting for location updates to resume."
        else -> "Route recording" to "Distance and pace update as you move."
    }
    val isFine = title == "Route recording" || title == "Finding GPS"
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(if (isFine) Icons.Rounded.LocationOn else if (isResting) Icons.Rounded.Pause else Icons.Rounded.LocationOff, contentDescription = null,
             tint = if (isFine) Forge.colors.textSecondary else Palette.statusWarningForeground)
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}) {
            Text(StudioText.t(title), style = Forge.type.footnote, color = Forge.colors.text)
            Text(StudioText.t(detail), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        if (!isAllowed) TextButton(onClick = {
            runCatching { c.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", c.packageName, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }) { Text(StudioText.t("Open Settings")) }
    }
}

/** The height so far; a phone without a barometer says so instead of guessing it from GPS. */
@Composable
private fun LiveElevationCard(e: CoreTrainingSession.Elevation?, height: Double?, imperial: Boolean) {
    val c = LocalContext.current
    val hasBarometer = remember { c.packageManager.hasSystemFeature(PackageManager.FEATURE_SENSOR_BAROMETER) }
    val colour = gradeColours()
    val none = if (imperial) "— ft" else "— m"
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (!hasBarometer) {
                CardTitle(StudioText.t("No barometer"))
                Text(StudioText.t("This device has no barometer, so Forge shows no elevation rather than guessing it from GPS."),
                     style = Forge.type.footnote, color = Forge.colors.textSecondary)
            } else {
                CardTitle(StudioText.t("Elevation"))
                FigureGrid(listOf(
                    WorkoutFigure(StudioText.t("Elevation gain"), e?.climbed ?: none),
                    WorkoutFigure(StudioText.t("Elevation loss"), e?.descended ?: none),
                    WorkoutFigure(StudioText.t("Current elevation"),
                                  height?.let { UnitFormatter.elevationFromMeters(it, if (imperial) UnitSystem.IMPERIAL else UnitSystem.METRIC) } ?: none),
                    WorkoutFigure(StudioText.t("Grade · last 50 m"), e?.currentGrade ?: "— %", tint = e?.currentSlope?.takeIf { it >= 0.03 }?.let(colour)),
                ), columns = 2)
                e?.let { ElevationProfile(it, colour) }
            }
        }
    }
}

/** Height over distance; held, it reads out the distance, the height and the grade there. */
@Composable
private fun ElevationProfile(e: CoreTrainingSession.Elevation, colour: (Double) -> Color) {
    val points = e.points
    if (points.size < 2) return
    val imperial = UnitPrefs.distanceSystem(LocalContext.current) == UnitSystem.IMPERIAL
    val low = points.minOf { it.heightM }
    // A flat route stays flat instead of filling the card with its last few decimetres.
    val span = maxOf(points.maxOf { it.heightM } - low, 10.0)
    val level = colour(0.0)
    val reader = rememberChartReader(e)
    val spots = remember(e) { ForgeChartReadingMath.spots(points.map { it.share.toDouble() to it.heightM }) }
    // The core's words for a place: its distance first, then the height and the grade there.
    val read = { i: Int -> points.getOrNull(i)?.let { ChartReading(it.said, "") } }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        ForgeChartReadout(reader, null, reading = read)
        Text(e.high, style = Forge.type.caption, color = Forge.colors.textTertiary)
        Canvas(Modifier.fillMaxWidth().height(130.dp)
            .forgeChartReading(reader, spots.size) { at, size -> ForgeChartReadingMath.spot((at.x / size.width.coerceAtLeast(1)).toDouble(), spots) }
            .forgeChartMark(reader) { i ->
                points.getOrNull(i)?.let { p ->
                    ChartMark(size.width * p.share, size.height * (1 - ((p.heightM - low) / span).toFloat()), colour(p.grade))
                }
            }
            .forgeChartSteps(reader, spots.size, read)
            .spokenChart(StudioText.t("Elevation"), points.map { if (imperial) it.heightM * 3.28084 else it.heightM },
                         ChartFigure.Number(unit = if (imperial) "ft" else "m"))) {
            fun at(p: CoreTrainingSession.ProfilePoint) =
                Offset(size.width * p.share, size.height * (1 - ((p.heightM - low) / span).toFloat()))
            val area = Path().apply {
                moveTo(at(points.first()).x, size.height)
                points.forEach { p -> at(p).let { lineTo(it.x, it.y) } }
                lineTo(at(points.last()).x, size.height)
                close()
            }
            drawPath(area, Brush.verticalGradient(listOf(level.copy(alpha = 0.28f), level.copy(alpha = 0f))))
            for (i in 1 until points.size) {
                drawLine(colour(points[i].grade), at(points[i - 1]), at(points[i]), 2.5.dp.toPx(), StrokeCap.Round)
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(e.low, style = Forge.type.caption, color = Forge.colors.textTertiary)
            Text(e.distance, style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
    }
}

/** Every kilometre (or mile) of the route: its time, its pace, its climb and its pulse. */
@Composable
internal fun RouteSplitsCard(splits: CoreTrainingSession.Splits) {
    if (splits.rows.isEmpty()) return
    ForgeCard(Modifier.fillMaxWidth()) {
        CardTitle(splits.title)
        splits.rows.forEachIndexed { i, r ->
            if (i > 0) HorizontalDivider(color = Forge.colors.divider)
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp).semantics(mergeDescendants = true) {},
                verticalAlignment = Alignment.CenterVertically) {
                Text(r.index.toString(), Modifier.width(28.dp.withText()), style = Forge.type.subhead, color = Forge.colors.textSecondary)
                Column(Modifier.weight(1f)) {
                    Text(r.distance, style = Forge.type.body, color = Forge.colors.text)
                    listOfNotNull(r.note, r.climb).joinToString(" · ").takeIf { it.isNotEmpty() }?.let {
                        Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary)
                    }
                }
                Column(horizontalAlignment = Alignment.End) {
                    Text(r.pace ?: r.time, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    Text(listOfNotNull(r.time.takeIf { r.pace != null }, r.bpm).joinToString(" · "),
                         style = Forge.type.caption, color = Forge.colors.textSecondary)
                    r.flat?.let {
                        Text(StudioText.t("%@ on the flat", it), style = Forge.type.caption, color = Forge.colors.textSecondary)
                    }
                }
            }
        }
    }
}
