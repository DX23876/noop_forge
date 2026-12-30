package com.noop.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowDropDown
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** The running plan split at its current phase: that phase's id and the ones after it. Null once it is complete. */
internal fun upcomingPhases(guidance: String?): Pair<String, List<JSONObject>>? = runCatching {
    val plan = JSONObject(guidance ?: return null)
    val phases = plan.getJSONArray("phases")
    val index = plan.optInt("index")
    if (index !in 0 until phases.length()) return null
    phases.getJSONObject(index).getString("id") to (index + 1 until phases.length()).map { phases.getJSONObject(it) }
}.getOrNull()

/** The phases still to come of a running guided workout, as iOS's `WorkoutUpcomingPhasesView`; the core puts them in. */
@Composable
internal fun UpcomingPhasesDialog(vm: AppViewModel, workout: AppViewModel.ActiveWorkout, onDismiss: () -> Unit) {
    val c = LocalContext.current
    val imperial = UnitPrefs.distanceSystem(c) == UnitSystem.IMPERIAL
    val scope = rememberCoroutineScope()
    var words by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(Unit) { words = withContext(Dispatchers.IO) { IntervalCore.words() } }
    // Read once and again on "Reload": the plan ticks on underneath, and the edit must not jump with it.
    var edited by remember { mutableStateOf(upcomingPhases(workout.guidance)) }
    var hasMovedOn by remember { mutableStateOf(false) }
    var isApplying by remember { mutableStateOf(false) }
    val phases = edited?.second.orEmpty()
    fun set(list: List<JSONObject>) { edited = edited?.copy(second = list) }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Palette.surfaceOverlay,
        title = { Text(StudioText.t("Upcoming phases"), style = NoopType.title2, color = Palette.textPrimary) },
        text = {
            Column(Modifier.heightIn(max = 560.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(StudioText.t("Only upcoming phases change. The current phase and recorded sections stay unchanged."),
                     style = NoopType.subhead, color = Palette.textSecondary)
                words?.let { w ->
                    phases.forEachIndexed { i, p ->
                        HorizontalDivider()
                        UpcomingPhase(p, w, workout.gpsEnabled, imperial,
                                      onRemove = { set(phases.filterIndexed { at, _ -> at != i }) }) { new ->
                            set(phases.mapIndexed { at, old -> if (at == i) new else old })
                        }
                    }
                }
                TextButton(enabled = edited != null && phases.size < 60, onClick = {
                    set(phases + newPhase("work", 180.0, null) + newPhase("recovery", 120.0, null))
                }) { Text(StudioText.t("Add work and recovery")) }
                if (hasMovedOn) {
                    Text(StudioText.t("The phase changed while editing. Reload before applying your changes."),
                         style = NoopType.subhead, color = Palette.statusWarningForeground)
                    TextButton(onClick = { edited = upcomingPhases(vm.activeWorkout.value?.guidance); hasMovedOn = false }) {
                        Text(StudioText.t("Reload upcoming phases"))
                    }
                }
            }
        },
        confirmButton = {
            TextButton(enabled = edited != null && !isApplying, onClick = {
                val (id, list) = edited ?: return@TextButton
                isApplying = true
                scope.launch {
                    val isDone = vm.replaceUpcomingPhases(id, JSONArray(list).toString())
                    isApplying = false
                    if (isDone) onDismiss() else hasMovedOn = true
                }
            }) { Text(StudioText.t("Apply plan")) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(uiString(com.noop.R.string.l10n_live_workout_screen_cancel_77dfd213), color = Palette.textSecondary)
            }
        },
    )
}

@Composable
private fun UpcomingPhase(p: JSONObject, words: JSONObject, hasGps: Boolean, imperial: Boolean, onRemove: () -> Unit,
                          set: (JSONObject) -> Unit) {
    val c = LocalContext.current
    fun copy(block: JSONObject.() -> Unit) = set(JSONObject(p.toString()).apply(block))
    val kinds = listOf("warmup", "work", "recovery", "cooldown")
    val kind = p.optString("kind")
    var isChoosing by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) {
            TextButton(onClick = { isChoosing = true }) {
                Text(words.optString(kind), style = NoopType.headline)
                Icon(Icons.Rounded.ArrowDropDown, contentDescription = null)
            }
            DropdownMenu(expanded = isChoosing, onDismissRequest = { isChoosing = false }) {
                kinds.forEach { k ->
                    DropdownMenuItem(text = { Text(words.optString(k)) }, onClick = { isChoosing = false; copy { put("kind", k) } })
                }
            }
        }
        TextButton(onClick = onRemove) { Text(words.optString("delete"), color = Palette.statusWarningForeground, style = NoopType.caption) }
    }
    PhaseEditor(p, words, c, imperial, hasGps, set)
    val pace = p.optJSONObject("targetPace")
    fun around(middle: Double) = JSONObject().put("fastSecPerKm", middle - 10).put("slowSecPerKm", middle + 10)
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(StudioText.t("Pace target"), style = NoopType.body, color = Palette.textPrimary, modifier = Modifier.weight(1f))
        Switch(checked = pace != null, onCheckedChange = { on -> copy { if (on) put("targetPace", around(360.0)) else remove("targetPace") } })
    }
    if (pace != null) {
        val middle = (pace.optDouble("fastSecPerKm") + pace.optDouble("slowSecPerKm")) / 2
        PhaseStepper(UnitFormatter.paceFromSecPerKm(middle, UnitPrefs.distanceSystem(c)),
                { copy { put("targetPace", around((middle - 5).coerceIn(180.0, 900.0))) } },
                { copy { put("targetPace", around((middle + 5).coerceIn(180.0, 900.0))) } })
    }
}
