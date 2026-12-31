package com.noop.ui

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Route
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.TurnLeft
import androidx.compose.material.icons.rounded.TurnRight
import androidx.compose.material.icons.rounded.TurnSharpLeft
import androidx.compose.material.icons.rounded.TurnSharpRight
import androidx.compose.material.icons.rounded.UTurnLeft
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreRoutes
import com.noop.core.CoreRunning
import com.noop.core.CoreStudio
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.core.SwiftCore
import com.noop.ui.forge.ForgeAround
import com.noop.ui.forge.ForgePlainPage
import com.noop.ui.forge.ForgeWay
import com.noop.ui.forge.ForgeWayMap
import com.noop.ui.forge.MoreDest
import com.noop.ui.forge.OwnWays
import com.noop.ui.forge.PlanRouteOverlay
import com.noop.ui.forge.PlannedRoutes
import com.noop.ui.forge.ShownWay
import com.noop.ui.forge.WayShape
import com.noop.ui.forge.WaysWindow
import com.noop.ui.forge.pageTitle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot

/*
 * What a running workout shows of a route, a running track, the reserve and the beat, and what is chosen before it starts. The
 * iPhone's `LiveWorkoutExtraLine`, `LiveWorkoutFollowCard`, `LiveWorkoutTrackSection`, `WorkoutStartExtras` and `WorkoutStepBeatSection`.
 * Analysis migration required: no. Presentation only.
 */

/** The one line under the clock for whatever matters most right now; which it is, the core decides. */
@Composable
internal fun LiveExtraLine() {
    val line = LiveExtras.shown.collectAsState().value.line ?: return
    val tint = if (line.kind == "offRoute" && line.isNews) Palette.statusWarningForeground else Palette.trainingTint
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        val turn = line.turn
        if (turn != null) Icon(Icons.Rounded.ArrowUpward, contentDescription = null, tint = tint, modifier = Modifier.size(24.dp).rotate(turn.toFloat()))
        else Icon(when (line.kind) { "turn" -> turnIcon(line.ahead); "lap" -> Icons.Rounded.Flag; "reserve" -> Icons.Rounded.Bolt; "beat" -> Icons.Rounded.MusicNote; else -> Icons.Rounded.Route },
                  contentDescription = null, tint = tint, modifier = Modifier.size(24.dp))
        Spacer(Modifier.width(12.dp))
        Column {
            Text(line.text, style = NoopType.headline, color = Palette.textPrimary)
            line.detail?.let { Text(it, style = NoopType.subhead, color = Palette.textSecondary) }
        }
    }
}

internal fun turnIcon(kind: String?) = when (kind) {
    "left" -> Icons.Rounded.TurnLeft
    "sharpLeft" -> Icons.Rounded.TurnSharpLeft
    "sharpRight" -> Icons.Rounded.TurnSharpRight
    "around" -> Icons.Rounded.UTurnLeft
    else -> Icons.Rounded.TurnRight
}

/** The way back to the start before the end, asked for with one tap: each choice with its length, or that going on is shorter. */
@Composable
private fun WaysBack() {
    val c = LocalContext.current
    val scope = rememberCoroutineScope()
    var asks by remember { mutableStateOf(false) }
    var found by remember { mutableStateOf<Pair<List<LiveExtras.WayBack>, String?>?>(null) }
    TextButton(enabled = !asks, onClick = { asks = true; scope.launch { found = LiveExtras.waysBack(c); asks = false } }, modifier = Modifier.heightIn(min = 48.dp)) {
        Text(StudioText.t("Back to the start"), color = Palette.trainingTint.legibleText())
    }
    val ways = found ?: return
    val title = StudioText.t("Back to the start")
    AlertDialog(onDismissRequest = { found = null }, title = { Text(title) },
        text = {
            Column {
                if (ways.first.isEmpty()) Text(ways.second ?: StudioText.t("No position right now"))
                ways.first.forEach { way ->
                    Act("${way.text} · ${UnitFormatter.distanceFromMeters(way.meters, UnitPrefs.distanceSystem(c))}") {
                        found = null
                        LiveExtras.startFollowing(c, LiveExtras.Follow("line:${way.line}", title, way.line))
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = { found = null }) { Text(StudioText.t("Cancel")) } })
}

/** The route that is followed: the map with the wearer on it, where they stand, and what to do about it. */
@Composable
internal fun LiveFollowCard() {
    val f = LiveExtras.shown.collectAsState().value.follow ?: return
    val c = LocalContext.current
    var showsAll by remember { mutableStateOf(false) }
    val saver = rememberBatterySaver()
    val allowed = ContextCompat.checkSelfPermission(c, android.Manifest.permission.ACCESS_FINE_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(f.follow.title, style = NoopType.subhead, color = Palette.textSecondary)
        val tint = if (f.isOff) Palette.statusWarningForeground else Palette.textPrimary
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
            f.turn?.let { Icon(Icons.Rounded.ArrowUpward, contentDescription = null, tint = tint, modifier = Modifier.size(24.dp).rotate(it.toFloat())); Spacer(Modifier.width(8.dp)) }
            Text(f.text, style = NoopType.headline, color = tint, modifier = Modifier.weight(1f))
            val far = LiveFollowText.where(c, f)
                ?: if (f.state == "finished") null else StudioText.t("%@ to go", UnitFormatter.distanceFromMeters(f.leftM, UnitPrefs.distanceSystem(c)))
            far?.let { Text(it, style = NoopType.subhead, color = Palette.textSecondary) }
        }
        if (!allowed) {
            Quiet(StudioText.t("Following needs your location."))
            Act(StudioText.t("Open Settings")) {
                runCatching { c.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", c.packageName, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            }
        } else {
            if (f.state == "noSignal") Quiet(StudioText.t("The workout goes on. Look at the map or the signs until the position is back."))
            else if (f.isRough) Quiet(StudioText.t("The position is only rough right now. The arrow can be wrong."))
            if (saver) Quiet(StudioText.t("Battery Saver is on. Your position can come late, so a wrong turn may be noticed late."))
        }
        if (f.state == "wrongWay") Act(StudioText.t("Follow it in this direction")) { LiveExtras.startFollowing(c, f.follow.copy(reversed = !f.follow.reversed)) }
        f.next?.let { next ->
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                Icon(turnIcon(next.kind), contentDescription = null, tint = Palette.trainingTint, modifier = Modifier.size(24.dp)); Spacer(Modifier.width(12.dp))
                Text(next.text, style = NoopType.headline, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                Text(LiveFollowText.far(c, next), style = NoopType.headline, color = Palette.textPrimary)
            }
        }
        f.race?.let { race ->
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Timer, contentDescription = null, tint = Palette.trainingTint, modifier = Modifier.size(24.dp)); Spacer(Modifier.width(12.dp))
                Text(race, style = NoopType.subhead, color = Palette.textPrimary)
            }
        }
        val here = f.here
        val near = remember(f.line, here, showsAll) { if (showsAll || here == null) listOf(f.line) else nearby(f.line, here).ifEmpty { listOf(f.line) } }
        ForgeWayMap(listOf(ForgeWay(near)), spoken = StudioText.t("Map of the route: %@", f.follow.title),
                    circle = here?.let { ForgeAround(it, if (showsAll) maxOf(20.0, size(f.line) * 0.02) else 14.0) })
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Act(StudioText.t(if (showsAll) "Show me close up" else "Show the whole route")) { showsAll = !showsAll }
            Act(StudioText.t("Stop following")) { LiveExtras.stopFollowing(c) }
        }
        if (f.state != "finished" && f.state != "toStart") WaysBack()
        Quiet(f.safety)
    }
}

/** The parts of the way within a few hundred metres, each with the point before and after it. */
private fun nearby(line: List<LatLng>, here: LatLng): List<List<LatLng>> {
    val shrink = cos(here.lat * PI / 180)
    val isNear = line.map { hypot((it.lat - here.lat) * 111_320, (it.lon - here.lon) * 111_320 * shrink) < 350 }
    val out = mutableListOf<MutableList<LatLng>>()
    line.forEachIndexed { i, p ->
        val keeps = isNear[i] || isNear.getOrElse(i - 1) { false } || isNear.getOrElse(i + 1) { false }
        if (!keeps) return@forEachIndexed
        val goesOn = i > 0 && (isNear[i - 1] || isNear[i] || isNear.getOrElse(i - 2) { false } && isNear.getOrElse(i + 1) { false }) && out.lastOrNull()?.lastOrNull() == line[i - 1]
        if (goesOn) out.last().add(p) else out.add(mutableListOf(p))
    }
    return out.filter { it.size > 1 }
}

/** The longer side of a way in metres. */
private fun size(line: List<LatLng>): Double {
    if (line.isEmpty()) return 0.0
    val high = (line.maxOf { it.lat } - line.minOf { it.lat }) * 111_320
    return maxOf(high, (line.maxOf { it.lon } - line.minOf { it.lon }) * 111_320 * cos(line[0].lat * PI / 180))
}

@Composable
private fun rememberBatterySaver(): Boolean {
    val c = LocalContext.current
    val power = remember { c.getSystemService(PowerManager::class.java) }
    var on by remember { mutableStateOf(power?.isPowerSaveMode == true) }
    DisposableEffect(Unit) {
        val changed = object : BroadcastReceiver() { override fun onReceive(context: Context, intent: Intent) { on = power?.isPowerSaveMode == true } }
        c.registerReceiver(changed, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED))
        onDispose { runCatching { c.unregisterReceiver(changed) } }
    }
    return on
}

/** Laps on a running track: the lane, the last lap and the last three, the button that counts one by hand, the laps newest first. */
@Composable
internal fun LiveTrackSection(isPaused: Boolean, hasPositions: Boolean) {
    val t = LiveExtras.shown.collectAsState().value.track ?: return
    val c = LocalContext.current
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(t.title, style = NoopType.headline, color = Palette.textPrimary, modifier = Modifier.weight(1f))
            LaneMenu(t.lane) { LiveExtras.changeLane(c, it) }
        }
        Quiet(t.laneText)
        Quiet(when {
            !hasPositions -> StudioText.t("Without GPS nothing counts by itself. Tap once for each lap.")
            t.state == "waiting" -> StudioText.t("Waiting for your position at the start line.")
            t.state == "tapOnly" -> t.tapText.orEmpty()
            t.laps.isEmpty() -> t.how
            else -> StudioText.t("Laps are counted. Tap if one is missing.")
        })
        t.paceText?.let { last ->
            Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                Figure(StudioText.t("Last lap"), last)
                if (t.laps.size >= 3) t.pace3Text?.let { Figure(StudioText.t("Last three laps"), it) }
            }
        }
        Button(onClick = { LiveExtras.tapLap(c) }, enabled = !isPaused, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)) {
            Icon(Icons.Rounded.Flag, contentDescription = null); Spacer(Modifier.width(8.dp)); Text(StudioText.t("Lap"), style = NoopType.headline)
        }
        t.laps.asReversed().forEach { lap ->
            Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
                Row(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                    Text(lap.text, style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                    Text(lap.paceText, style = NoopType.subhead, color = Palette.textSecondary)
                }
                lap.note?.let { Quiet(it) }
                HorizontalDivider(color = Palette.hairline)
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            if (t.laps.isNotEmpty()) Act(StudioText.t("Take back the last lap")) { LiveExtras.undoLap(c) } else Spacer(Modifier.width(1.dp))
            Act(StudioText.t("End track laps")) { LiveExtras.stopTrack(c) }
        }
    }
}

@Composable
private fun Figure(label: String, value: String) = Column(Modifier.semantics(mergeDescendants = true) {}) {
    Text(value, style = NoopType.number(28f), color = Palette.textPrimary)
    Text(label, style = NoopType.footnote, color = Palette.textSecondary)
}

@Composable
internal fun LaneMenu(lane: Int, onChoose: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Act(StudioText.t("Lane %lld", lane)) { open = true }
        DropdownMenu(open, onDismissRequest = { open = false }) {
            (1..8).forEach { n ->
                DropdownMenuItem(text = { Text(StudioText.t("Lane %lld", n)) }, onClick = { open = false; if (n != lane) onChoose(n) },
                                 trailingIcon = { if (n == lane) Icon(Icons.Rounded.Check, contentDescription = null) })
            }
        }
    }
}

/**
 * What the start panel offers beside the recording: a route to follow, and laps on a running track under "More".
 * Nothing of it shows for a sport it does not fit. A run, a walk and a ride always have the route: without one it leads to planning one.
 */
@Composable
internal fun WorkoutStartExtras(sport: String, isOutdoor: Boolean, gpsEnabled: Boolean, choice: LiveExtras.Choice, onChoice: (LiveExtras.Choice) -> Unit) {
    if (!isOutdoor) return
    val c = LocalContext.current
    var ways by remember { mutableStateOf<List<ShownWay>>(emptyList()) }
    var family by remember(sport) { mutableStateOf<String?>(null) }
    val isRun = family == "running"
    val plansRoutes = family in PlannedRoutes.FAMILIES
    var words by remember { mutableStateOf<Pair<String, String>?>(null) }
    LaunchedEffect(sport, PlannedRoutes.changes) {
        val read = withContext(Dispatchers.IO) { SwiftCore.call("workout.voice.sport", JSONObject().put("sport", sport).toString())?.let { runCatching { JSONObject(it).str("family") }.getOrNull() } }
        family = read
        withContext(Dispatchers.IO) { CoreStudio.load(c) }
        CoreRoutes.own(c).json?.let { own ->
            val all = OwnWays.of(own, UnitPrefs.distanceSystem(c))
            // What was planned first, and of each the routes of this sport.
            ways = all.planned.filter { it.canBeFollowed }.sortedBy { if (it.family == read) 0 else 1 } + all.routes.sortedBy { if (it.first == read) 0 else 1 }.map { it.second } + all.courses
        }
    }
    var picks by remember { mutableStateOf(false) }
    var plans by remember { mutableStateOf(false) }
    if (gpsEnabled && (ways.isNotEmpty() || plansRoutes)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { picks = true }, verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("Route"), style = NoopType.body, color = Palette.textPrimary, modifier = Modifier.weight(1f))
            Text(choice.follow?.title ?: StudioText.t("None"), style = NoopType.body, color = Palette.textSecondary)
        }
        choice.follow?.let { f ->
            SwitchRow(StudioText.t("The other way round"), f.reversed) { onChoice(choice.copy(follow = f.copy(reversed = it))) }
            var safety by remember { mutableStateOf("") }
            LaunchedEffect(f.id) {
                // The core's sentence comes with the route; nothing is followed yet.
                CoreRunning.Follow.open(c, f.line).json?.let { safety = it.optString("safety"); CoreRunning.Follow.close(c, it.optString("token")) }
            }
            if (safety.isNotEmpty()) Quiet(safety)
        }
    }
    if (isRun) {
        var more by remember { mutableStateOf(false) }
        Act(StudioText.t("More")) { more = !more }
        if (more) {
            SwitchRow(StudioText.t("On a running track"), choice.lane != null) { onChoice(choice.copy(lane = if (it) 1 else null)) }
            choice.lane?.let { lane ->
                LaneMenu(lane) { onChoice(choice.copy(lane = it)) }
                LaunchedEffect(lane) {
                    // The core says how long this lane is; the counting itself is not begun by asking.
                    CoreRunning.Track.open(c, lane).json?.let { o ->
                        words = o.optString("laneText") to o.optString("how")
                        CoreRunning.Track.close(c, o.optString("token"))
                    }
                }
                words?.let { Quiet("${it.first} ${it.second}") }
            }
        }
    }
    if (picks) WaysWindow({ picks = false }) {
        ForgePlainPage(StudioText.t("Route"), onBack = { picks = false }) {
            PickRow(StudioText.t("None"), null, null, choice.follow == null) { onChoice(choice.copy(follow = null)); picks = false }
            if (plansRoutes) {
                Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(role = Role.Button) { plans = true }, verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Add, contentDescription = null, tint = Palette.trainingTint); Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(MoreDest.PlanRoute.pageTitle(), style = NoopType.body, color = Palette.textPrimary)
                        if (ways.isEmpty()) Text(StudioText.t("Set points on the map and follow the line in this workout."), style = NoopType.footnote, color = Palette.textSecondary)
                    }
                }
            }
            ways.forEach { way ->
                PickRow(way.title, way.taken ?: way.summary, way.line, choice.follow?.id == way.id) {
                    onChoice(choice.copy(follow = LiveExtras.Follow(way.id, way.title, way.polyline))); picks = false
                }
            }
        }
        // A route planned from here is the one to follow.
        if (plans) PlanRouteOverlay(family = family, onSaved = { way ->
            if (way.canBeFollowed) { onChoice(choice.copy(follow = LiveExtras.Follow(way.id, way.title, way.polyline))); picks = false }
        }) { plans = false }
    }
}

@Composable
private fun PickRow(title: String, detail: String?, line: List<LatLng>?, isChosen: Boolean, onPick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(role = Role.RadioButton, onClick = onPick).semantics { selected = isChosen }, verticalAlignment = Alignment.CenterVertically) {
        line?.let { WayShape(it, Modifier.size(44.dp)); Spacer(Modifier.width(12.dp)) }
        Column(Modifier.weight(1f)) {
            Text(title, style = NoopType.body, color = Palette.textPrimary)
            detail?.takeIf { it.isNotEmpty() }?.let { Text(it, style = NoopType.footnote, color = Palette.textSecondary) }
        }
        if (isChosen) Icon(Icons.Rounded.Check, contentDescription = null, tint = Palette.trainingTint)
    }
}

/** The beat for the steps in the workout settings: the switch, what is usual and what the beat will be, or counting by hand. */
@Composable
internal fun StepBeatSection(asksForSpeaker: Boolean) {
    val c = LocalContext.current
    fun set(run: android.content.SharedPreferences.Editor.() -> Unit) = NoopPrefs.of(c).edit().apply(run).apply()
    var on by remember { mutableStateOf(StepBeatPrefs.on(c)) }
    var aim by remember { mutableStateOf(StepBeatPrefs.aim(c)) }
    var steps by remember { mutableStateOf(StepBeatPrefs.steps(c).takeIf { it > 0 }?.toString() ?: "") }
    var oneFoot by remember { mutableStateOf(StepBeatPrefs.oneFoot(c)) }
    var everySecond by remember { mutableStateOf(StepBeatPrefs.everySecond(c)) }
    var speaker by remember { mutableStateOf(WorkoutVoicePrefs.speaker(c)) }
    var read by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(aim, steps, oneFoot) { read = StepBeatPrefs.read(c) }
    val r = read ?: return
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SwitchRow(r.optString("title"), on) { on = it; set { putBoolean(StepBeatPrefs.ON, it) } }
        if (!on) return@Column
        val isReady = r.str("state") == "ready"
        // Counted by hand, as long as there are too few runs with a step count.
        if (!isReady || r.optInt("runs") == 0) {
            Quiet(r.optString("count"))
            OutlinedTextField(value = steps, onValueChange = { v -> steps = v.filter(Char::isDigit).take(3); set { putInt(StepBeatPrefs.STEPS, steps.toIntOrNull() ?: 0) } },
                              label = { Text(StudioText.t("Steps in 30 seconds")) }, singleLine = true, colors = noopFieldColors(), modifier = Modifier.fillMaxWidth(),
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
            Two(StudioText.t("Both feet"), StudioText.t("One foot"), oneFoot) { oneFoot = it; set { putBoolean(StepBeatPrefs.ONE_FOOT, it) } }
            if (!isReady && steps.isNotEmpty()) Text(StudioText.t("That is no running rhythm. Count again and check whether you counted one foot or both."),
                                                     style = NoopType.footnote, color = Palette.statusWarningForeground)
        }
        if (isReady) {
            r.str("usualText")?.let { Quiet(it) }
            Two(StudioText.t("Hold the rhythm"), StudioText.t("A little quicker"), aim == "quicker") { aim = if (it) "quicker" else "hold"; set { putString(StepBeatPrefs.AIM, aim) } }
            r.str("targetText")?.let { Quiet(it) }
            SwitchRow(StudioText.t("Only on every second step"), everySecond) { everySecond = it; set { putBoolean(StepBeatPrefs.EVERY_SECOND, it) } }
            if (asksForSpeaker) SwitchRow(StudioText.t("Allow speaker"), speaker) { speaker = it; WorkoutVoicePrefs.setBool(c, WorkoutVoicePrefs.SPEAKER, it) }
        }
        Quiet(r.optString("method"))
        Quiet(r.optString("promise"))
    }
}

@Composable
private fun Two(first: String, second: String, isSecond: Boolean, onChange: (Boolean) -> Unit) = Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
    listOf(first to false, second to true).forEach { (label, value) ->
        TextButton(onClick = { onChange(value) }, modifier = Modifier.heightIn(min = 48.dp).semantics { selected = value == isSecond }) {
            Text(label, color = if (value == isSecond) Palette.trainingTint.legibleText() else Palette.textSecondary)
        }
    }
}

@Composable
private fun SwitchRow(title: String, on: Boolean, onChange: (Boolean) -> Unit) = Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
    Text(title, style = NoopType.body, color = Palette.textPrimary, modifier = Modifier.weight(1f))
    Switch(checked = on, onCheckedChange = onChange)
}

@Composable
private fun Quiet(text: String) = Text(text, style = NoopType.footnote, color = Palette.textSecondary)

@Composable
private fun Act(label: String, onClick: () -> Unit) = TextButton(onClick = onClick, modifier = Modifier.heightIn(min = 48.dp)) { Text(label, color = Palette.trainingTint.legibleText()) }
