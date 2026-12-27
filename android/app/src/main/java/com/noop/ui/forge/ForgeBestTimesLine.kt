package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Route
import androidx.compose.material.icons.rounded.Thermostat
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.CoreHeat
import com.noop.core.CorePastWeather
import com.noop.core.CoreRoutes
import com.noop.core.CoreRunning
import com.noop.core.CoreStudio
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWorkoutKey
import com.noop.core.StudioText
import com.noop.data.WorkoutRow
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * The one best time a workout holds, and the way to make a stretch of a part of it (iOS `WorkoutBestTimesLine`). Nothing for a
 * workout without a timed way, and no best time while there is nothing to compare it with.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun WorkoutBestTimesLine(row: WorkoutRow) {
    val context = LocalContext.current
    val key = remember(row.deviceId, row.startTs, row.sport) { CoreWorkoutKey(row.deviceId, row.startTs, row.sport) }
    var bests by remember(key) { mutableStateOf<List<JSONObject>>(emptyList()) }
    var speed by remember { mutableStateOf(false) }
    var marks by remember { mutableStateOf(false) }
    LaunchedEffect(key) { bests = CoreRoutes.session(context, key).rows.objects() }
    if (bests.isEmpty()) return
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        bests.firstNotNullOfOrNull { it.str("headline") }?.let { headline ->
            HubRow(Icons.Rounded.Timer, Forge.colors.trainingAccent, headline, "") { speed = true }
            HubDivider(MenuRowLabelInset)
        }
        HubRow(Icons.Rounded.Route, Forge.colors.trainingAccent, StudioText.t("Make a stretch"), "") { marks = true }
    }
    if (speed) SpeedWindow { speed = false }
    if (marks) WaysWindow({ marks = false }) { MarkStretchPage(key) { marks = false } }
}

/**
 * On Endurance, where "Your running times" stood: the answer in one sentence and the way to the page "Speed and best times", and
 * under it the heat form, only while there is one (iOS `CardioSpeedCard`).
 */
@Composable
internal fun CardioSpeedCard() {
    val context = LocalContext.current
    var answer by remember { mutableStateOf<String?>(null) }
    var heat by remember { mutableStateOf<JSONObject?>(null) }
    var speed by remember { mutableStateOf(false) }
    var hot by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        withContext(Dispatchers.IO) { CoreStudio.load(context) }
        answer = CoreRunning.answer(context).json?.str("text")
        for (pass in 0 until 2) {
            val read = CoreHeat.read(context).json ?: break
            heat = read
            if (!CorePastWeather.fetch(context, read.optJSONObject("page")?.optJSONArray("needs"))) break
        }
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        HubRow(Icons.Rounded.Timer, Forge.colors.trainingAccent, MoreDest.Speed.pageTitle(), answer.orEmpty()) { speed = true }
        heat?.takeIf { it.heatPhase() != "none" }?.let { h ->
            HubDivider(MenuRowLabelInset)
            HubRow(Icons.Rounded.Thermostat, Forge.colors.trainingAccent, h.optString("title"), h.optString("daysText")) { hot = true }
        }
    }
    if (speed) SpeedWindow { speed = false }
    if (hot) WaysWindow({ hot = false }) { activityViewModel()?.let { vm -> ForgeHeatPage(vm, { hot = false }) {} } }
}

/** `none` while no heat was gathered. */
internal fun JSONObject.heatPhase(): String = optJSONObject("page")?.optJSONObject("state")?.str("phase") ?: "none"
