package com.noop.ui.forge

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.noop.analytics.RouteMath
import com.noop.analytics.WorkoutSport
import com.noop.core.CoreRunning
import com.noop.core.CoreStudio
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.LiveExtras
import com.noop.ui.LiveWorkoutScreen
import com.noop.ui.WorkoutEditing
import com.noop.ui.WorkoutVoicePrefs
import com.noop.ui.rememberRequestLocation
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * "Follow" on the page of a way: which sport, which direction, then the workout starts with the way on its map. With a workout
 * running that records its route, that one follows it. [wayId] is `session:<device|start|sport>`, `course:<id>` or `line:<polyline>`.
 * [family] is the sport the way is meant for, where that is known.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun FollowRouteButton(wayId: String, title: String, family: String? = null) {
    var open by remember { mutableStateOf(false) }
    val vm = activityViewModel() ?: return
    ForgeCardButtons(StudioText.t("Follow this route"), tint = Forge.colors.trainingAccent) { open = true }
    if (open) WaysWindow({ open = false }) { FollowPage(vm, wayId, title, family) { open = false } }
}

private val SPORTS = listOf("Running", "Walking", "Hiking", "Cycling")
/** The same as `PlannedDay.Family` names them. */
private val FAMILIES = listOf("running", "walking", "hiking", "cycling")

@Composable
internal fun FollowPage(vm: AppViewModel, wayId: String, title: String, family: String?, onClose: () -> Unit) {
    val c = LocalContext.current
    var line by remember { mutableStateOf<String?>(null) }
    var safety by remember { mutableStateOf("") }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    var reversed by remember { mutableStateOf(false) }
    var sport by remember { mutableStateOf(wayId.substringAfterLast("|", "").takeIf { it in SPORTS } ?: SPORTS.getOrNull(FAMILIES.indexOf(family)) ?: "Running") }
    var live by remember { mutableStateOf(false) }
    LaunchedEffect(attempt) {
        failed = false
        withContext(Dispatchers.IO) { CoreStudio.load(c) }
        val parts = wayId.removePrefix("session:").split("|", limit = 3)
        val answer = when {
            wayId.startsWith("line:") -> CoreRunning.Follow.open(c, wayId.removePrefix("line:"))
            wayId.startsWith("course:") -> CoreRunning.Follow.openCourse(c, wayId.removePrefix("course:"))
            parts.size == 3 && parts[1].toLongOrNull() != null -> CoreRunning.Follow.openWorkout(c, CoreWorkoutKey(parts[0], parts[1].toLong(), parts[2]))
            else -> null
        }
        val json = answer?.json
        line = json?.optString("line")?.takeIf { it.isNotEmpty() }
        safety = json?.optString("safety").orEmpty()
        failed = line == null
        // Only read here; the workout opens it for itself.
        json?.optString("token")?.let { CoreRunning.Follow.close(c, it) }
    }
    val running = vm.activeWorkout.collectAsState().value?.takeIf { it.gpsEnabled }
    val start = rememberRequestLocation { granted ->
        val chosen = WorkoutSport.all.first { it.name == sport }
        // Without the location the workout starts all the same; the live page says what following needs.
        line?.let { if (granted) LiveExtras.arm(LiveExtras.Choice(LiveExtras.Follow(wayId, title, it, reversed)), sport) }
        vm.startWorkout(chosen, gpsEnabled = granted, targetZone = WorkoutVoicePrefs.targetZone(c)) { live = true }
    }
    if (live) Dialog(onDismissRequest = { live = false; onClose() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        LiveWorkoutScreen(vm = vm, onClose = { live = false; onClose() })
    }
    ForgePlainPage(title, onBack = onClose) {
        val way = line
        if (way == null) { ForgeStateLine(if (failed) ForgeShown.Failed { attempt += 1 } else ForgeShown.Loading(4)); return@ForgePlainPage }
        val points = remember(way) { runCatching { RouteMath.decode(way) }.getOrDefault(emptyList()) }
        ForgeWayMap(listOf(ForgeWay(listOf(points))), spoken = StudioText.t("Map of the route: %@", title), height = 220.dp)
        if (running == null) WaysChips(StudioText.t("Sport"), SPORTS.map { it to WorkoutEditing.shownSport(it) }, sport) { sport = it }
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("The other way round"), Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
            Switch(checked = reversed, onCheckedChange = { reversed = it })
        }
        ForgeQuietText(safety)
        ForgeCardButtons(StudioText.t(if (running != null) "Follow in the running workout" else "Start"), tint = Forge.colors.trainingAccent) {
            if (running != null) { LiveExtras.startFollowing(c, LiveExtras.Follow(wayId, title, way, reversed)); live = true } else start()
        }
    }
}
