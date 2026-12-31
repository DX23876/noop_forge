package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath
import com.noop.core.CoreAnswer
import com.noop.core.CoreShare
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWays
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.core.jsonObjects
import com.noop.core.jsonStrings
import com.noop.data.WorkoutRow
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import com.noop.ui.WorkoutEditing
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.launch
import org.json.JSONObject

private const val WHOLE = "wholeDistance"
private const val ENDS = "showEnds"

/** A height in the wearer's unit (iOS `RaceUnits.height`). */
internal fun workoutHeight(metres: Double, units: UnitSystem): String =
    if (units == UnitSystem.IMPERIAL) "${(metres * 3.28084).roundToInt()} ft" else "${metres.roundToInt()} m"

/**
 * "Share a picture" of any workout (iOS `WorkoutPictureSheet`): the wearer sees it first and decides what stands on it. Which line may be
 * drawn and which figures fit it comes from the core (`ShareBook`), so the way around home never leaves the phone.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun WorkoutPictureSheet(row: WorkoutRow, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val key = CoreWorkoutKey(row.deviceId, row.startTs, row.sport)
    var round by remember { mutableIntStateOf(0) }
    var question by remember { mutableStateOf<JSONObject?>(null) }
    var refusal by remember { mutableStateOf<CoreAnswer?>(null) }
    // What the wearer asks for (null: the core's own start), and the picture with what it was made for. Nothing is shared while they differ.
    var asked by remember { mutableStateOf<Set<String>?>(null) }
    var made by remember { mutableStateOf<Pair<Set<String>?, JSONObject>?>(null) }
    var options by remember { mutableStateOf<List<ForgePictureOption>>(emptyList()) }
    var busy by remember { mutableStateOf(false) }
    var saveFailed by remember { mutableStateOf(false) }

    suspend fun picture() {
        val wanted = asked
        val answer = CoreShare.picture(context, key, fields = wanted?.filter { it != WHOLE && it != ENDS }, distance = if (wanted != null && WHOLE in wanted) "whole" else "drawn",
                                       showEnds = wanted != null && ENDS in wanted)
        val p = answer.json
        if (p == null) { made = null; refusal = answer; return }
        refusal = null
        if (options.isEmpty()) {
            val route = p.optJSONArray("polylines").jsonStrings().isNotEmpty() || p.optBoolean("allHidden")
            options = p.optJSONArray("fields").jsonObjects().map { ForgePictureOption(it.getString("key"), it.getString("text"), it.optBoolean("onByDefault")) } +
                (if (route) listOf(ForgePictureOption(WHOLE, p.str("wholeDistanceText").orEmpty(), false), ForgePictureOption(ENDS, p.str("showEndsText").orEmpty(), false)) else emptyList())
            // The first picture stands for exactly the switches the sheet opens with.
            asked = options.filter { it.startsOn }.map { it.id }.toSet()
        }
        if (wanted == null || wanted == asked) made = asked to p
    }
    LaunchedEffect(round) {
        refusal = null
        val place = CoreShare.place(context, key)
        // Without the answer it is not known whether a private place lies there, so there is no picture.
        if (!place.ok) { refusal = place; return@LaunchedEffect }
        question = place.json?.takeIf { it.optBoolean("ask") }
        if (question == null) picture()
    }
    LaunchedEffect(asked) { if (question == null && asked != null && made?.first != asked) picture() }

    val shown = made
    if (question == null && refusal == null && options.isNotEmpty()) {
        ForgeShareSheet("forge-workout-${row.startTs}", onDismiss, options = options, note = shown?.second?.str("noteText"),
                        allowed = shown != null && shown.first == asked, onOptions = { asked = it }) { _, format ->
            if (shown != null) WorkoutPictureCard(shown.second, format, speed = showsSpeed(row.sport)) else Box(Modifier.fillMaxSize().background(Forge.colors.inset))
        }
        return
    }
    WorkoutSheet(StudioText.t("Share a picture"), onDismiss) {
        val q = question
        val no = refusal
        when {
            no != null -> {
                ForgeQuietText(no.refusalText ?: StudioText.t("This could not be read."))
                ForgeTextAction(StudioText.t("Try again")) { round++ }
            }
            q == null -> ForgePageLoading(cards = 2)
            // Asked once for a spot, before the first picture that would show it.
            else -> {
                val lat = q.optDouble("lat"); val lon = q.optDouble("lon"); val radius = q.optDouble("radiusM")
                Text(q.str("text").orEmpty(), style = Forge.type.headline, color = Forge.colors.text)
                ForgeWayMap(emptyList(), spoken = q.str("text").orEmpty(), circle = ForgeAround(RouteMath.LatLng(lat, lon), radius), height = 220.dp)
                q.str("whatText")?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
                if (saveFailed) Text(StudioText.t("Changes could not be saved."), style = Forge.type.caption, color = Forge.colors.text)
                fun answer(isPrivate: Boolean) {
                    busy = true; saveFailed = false
                    scope.launch {
                        val saved = if (isPrivate) CoreWays.savePlace(context, StudioText.t("Private place"), lat, lon, radius) else CoreShare.notPrivate(context, lat, lon)
                        busy = false
                        if (saved.ok) { question = null; picture() } else saveFailed = true
                    }
                }
                ForgeCardButtons(q.str("yesText").orEmpty(), q.str("noText"), busy = busy, onSecond = { answer(false) }) { answer(true) }
            }
        }
    }
}

/** Always dark over the photo of the sport. The way is a line without a map: no street name, no place. */
@Composable
private fun WorkoutPictureCard(p: JSONObject, format: ForgePictureFormat, speed: Boolean) {
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    val lines = remember(p) { p.optJSONArray("polylines").jsonStrings().map { RouteMath.decode(it) } }
    val words = remember(p) { p.optJSONArray("fields").jsonObjects().associate { it.getString("key") to it.getString("text") } }
    val facts = buildList<Pair<String, String>> {
        fun fact(key: String, value: String?) { value?.let { add(it to words[key].orEmpty()) } }
        fact("distance", p.number("distanceM")?.let { UnitFormatter.distanceFromMeters(it, units) })
        fact("time", p.number("seconds")?.let(::workoutClock))
        val pace = p.number("secondsPerKm")?.takeIf { it > 0 }
        if (speed && pace != null) add(UnitFormatter.speedFromKilometersPerHour(3_600 / pace, units).orEmpty() to StudioText.t("Speed"))
        else fact("pace", pace?.let { UnitFormatter.paceFromSecPerKm(it, units) })
        fact("climb", p.number("climbM")?.let { workoutHeight(it, units) })
        fact("pulse", p.number("pulse")?.let { "${it.roundToInt()} bpm" })
    }
    Box(Modifier.fillMaxSize().semantics(mergeDescendants = true) {}) {
        com.noop.ui.forge.studio.StudioPhotoImage(when (p.optString("family")) {
            "running" -> wearerPhoto("goalPhoto_run", "goalPhoto_run_f")
            "walking" -> wearerPhoto("trainingPlanWalk", "trainingPlanWalkFemale")
            "hiking" -> "studioPhoto_hiking"
            "cycling" -> "goalPhoto_ride"
            "swimming" -> "goalPhoto_swim"
            "strength" -> "goalPhoto_strength"
            "hiit" -> wearerPhoto("studioPhoto_hiit_m", "studioPhoto_hiit_f")
            "rowing" -> wearerPhoto("studioPhoto_hybrid", "studioPhoto_hybrid_f")
            "mobility" -> wearerPhoto("studioPhoto_mobility", "studioPhoto_mobility_f")
            else -> "goalPhoto_fitness"
        }, Modifier.fillMaxSize())
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(
            ForgePhoto.shade.copy(alpha = 0.6f), ForgePhoto.shade.copy(alpha = 0.45f), ForgePhoto.shade.copy(alpha = 0.85f)))))
        Column(Modifier.fillMaxSize().padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            p.str("sport")?.let { PictureText(WorkoutEditing.shownSport(it), 22, FontWeight.SemiBold, lines = 2) }
            p.str("day")?.let { day -> runCatching { LocalDate.parse(day) }.getOrNull() }?.let {
                PictureText(it.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(Locale.getDefault())), 14, alpha = 0.8f)
            }
            if (lines.any { it.size > 1 }) WayLine(lines, Modifier.weight(1f).fillMaxWidth().padding(8.dp)) else Spacer(Modifier.weight(1f))
            facts.firstOrNull()?.let { Figure(it, size = if (format == ForgePictureFormat.tall) 56f else 40f, label = 14) }
            facts.drop(1).chunked(2).forEach { pair ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    pair.forEach { Figure(it, size = 20f, label = 12, Modifier.weight(1f)) }
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
            PictureText("NOOP Forge", 12, FontWeight.Medium, alpha = 0.7f)
        }
    }
}

@Composable
private fun Figure(fact: Pair<String, String>, size: Float, label: Int, modifier: Modifier = Modifier) = Column(modifier) {
    ForgeFigureText(fact.first, forgeFigureStyle(size), ForgePhoto.ink, unitColor = ForgePhoto.ink.copy(alpha = 0.8f))
    PictureText(fact.second, label, alpha = 0.8f)
}

/** The parts of a way fitted into the frame, north up, with the same scale in both directions. */
@Composable
private fun WayLine(lines: List<List<RouteMath.LatLng>>, modifier: Modifier) = Canvas(modifier) {
    val all = lines.flatten()
    val south = all.minOf { it.lat }; val north = all.maxOf { it.lat }; val west = all.minOf { it.lon }; val east = all.maxOf { it.lon }
    val narrow = cos(Math.toRadians((south + north) / 2))
    val wide = max((east - west) * narrow, 1e-6); val high = max(north - south, 1e-6)
    val scale = min(size.width / wide, size.height / high)
    val left = size.width / 2 - wide * scale / 2; val top = size.height / 2 - high * scale / 2
    fun at(p: RouteMath.LatLng) = Offset((left + (p.lon - west) * narrow * scale).toFloat(), (top + (north - p.lat) * scale).toFloat())
    lines.filter { it.size > 1 }.forEach { line ->
        val path = Path().apply { line.forEachIndexed { i, p -> val o = at(p); if (i == 0) moveTo(o.x, o.y) else lineTo(o.x, o.y) } }
        drawPath(path, ForgePhoto.ink, style = Stroke(4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}
