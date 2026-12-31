package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAfterWorkout
import com.noop.core.CoreAnswer
import com.noop.core.CoreSpan
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWorkoutKey
import com.noop.core.CoreWorkouts
import com.noop.core.StudioText
import com.noop.core.jsonObjects
import com.noop.core.jsonStrings
import com.noop.data.WorkoutRow
import com.noop.ui.AppViewModel
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.WorkoutEditing
import com.noop.ui.WorkoutSource
import com.noop.ui.WorkoutsController
import java.time.Instant
import java.time.ZoneId
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject

/*
 * What a workout needs once it is over (iOS `StrandiOS/Forge/Workout`): the question whether the stop was forgotten, its start and end with
 * the way back to the full one, the best time it brought, and a recording that did not reach the database. Every number and sentence is the
 * core's (`CoreSpan`, `CoreAfterWorkout`).
 *
 * Analysis migration required: no.
 */

/** Whether the times of this kind of workout can be changed at all (iOS `Repository.spanCanMove`). The core decides for the single one. */
internal fun workoutSpanCanMove(row: WorkoutRow): Boolean = when (WorkoutEditing.classify(row.source)) {
    WorkoutSource.MANUAL -> true
    WorkoutSource.DETECTED, WorkoutSource.WHOOP, WorkoutSource.LIFTING -> false
    WorkoutSource.APPLE, WorkoutSource.ACTIVITY_FILE -> CoreWorkouts.canRemove(row.source) && !CoreWorkouts.isStrengthImport(row.source)
}

private fun shown(row: WorkoutRow) = CoreSpan.Shown(row.startTs, row.sport, row.source)
internal fun JSONObject.number(key: String): Double? = if (has(key) && !isNull(key)) optDouble(key).takeIf { it.isFinite() } else null

/** "3:45:10", or "48:12" under an hour (iOS `RaceUnits.clock`). */
internal fun workoutClock(seconds: Double): String {
    val s = max(0, seconds.roundToInt())
    return if (s >= 3_600) "%d:%02d:%02d".format(s / 3_600, s % 3_600 / 60, s % 60) else "%d:%02d".format(s / 60, s % 60)
}

@Composable
private fun rememberHourMinute(): (Long) -> String {
    val clock = rememberClockFormatter()
    return remember(clock) { { ts -> Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault()).format(clock) } }
}

/**
 * "Did you forget to stop?": where the workout probably ended, and the three answers. It stands on the summary and on the workout's own page
 * until it is answered, and nothing is celebrated before that. Nothing is cut without a tap. [stop] is `CoreSpan.stop`'s answer with a
 * suggestion; [answered] gets the row in force: the shorter workout, or the same one.
 */
@Composable
internal fun WorkoutStopCard(vm: AppViewModel, row: WorkoutRow, stop: JSONObject, answered: (WorkoutRow) -> Unit) {
    val end = stop.optJSONObject("suggestion")?.optLong("endTs") ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val at = rememberHourMinute()
    var busy by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var choosing by remember { mutableStateOf(false) }
    fun act(work: suspend () -> WorkoutsController.SpanDone) {
        busy = true; failure = null
        scope.launch {
            val done = work()
            busy = false
            if (done.row != null) answered(done.row) else failure = done.refusal
        }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stop.str("title").orEmpty(), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            stop.str("line")?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
            Fact(stop.str("endText").orEmpty(), at(end))
            stop.str("unsureText")?.let { Note(it) }
            failure?.let { Text(it, style = Forge.type.caption, color = Forge.colors.text) }
            ForgeCardButtons(stop.str("shortenText").orEmpty(), stop.str("keepText"), tint = Forge.colors.trainingAccent, busy = busy,
                             onSecond = { act {
                                 val kept = CoreSpan.keepEnd(context, shown(row))
                                 if (kept.ok) WorkoutsController.SpanDone(row) else WorkoutsController.SpanDone(null, kept.refusalText ?: StudioText.t("Changes could not be saved."))
                             } }) { act { vm.shortenWorkout(row, row.startTs, end) } }
            StrengthButton(stop.str("chooseText").orEmpty(), Modifier.fillMaxWidth(), tinted = false, enabled = !busy) { choosing = true }
        }
    }
    if (choosing) WorkoutSpanSheet(vm, row, suggestedEnd = end, onDismiss = { choosing = false }, changed = answered)
}

/** The card where it is due and "Shortened. The full workout is kept.", for a page that shows one workout; takes no room without either. */
@Composable
internal fun WorkoutStopSlot(vm: AppViewModel, row: WorkoutRow, changed: (WorkoutRow) -> Unit) {
    val context = LocalContext.current
    var stop by remember(row) { mutableStateOf<JSONObject?>(null) }
    var shortened by remember(row) { mutableStateOf<String?>(null) }
    // A reading that fails leaves the page as it is: the question is an offer, never a gap in the workout.
    LaunchedEffect(row) {
        stop = CoreSpan.stop(context, shown(row)).json?.takeIf { it.optJSONObject("suggestion") != null }
        shortened = CoreSpan.read(context, shown(row)).json?.str("shortenedText")
    }
    stop?.let { WorkoutStopCard(vm, row, it) { now -> stop = null; if (now != row) changed(now) } }
    shortened?.let { Text(it, style = Forge.type.caption, color = Forge.sceneInk.secondary) }
}

/** What one workout brought, right after it: the question whether the stop was forgotten, else the best time (iOS `WorkoutAfterCard`). */
@Composable
internal fun WorkoutAfterCard(vm: AppViewModel, row: WorkoutRow, answer: JSONObject, changed: (WorkoutRow) -> Unit) {
    answer.optJSONObject("stop")?.takeIf { it.optJSONObject("suggestion") != null }?.let { WorkoutStopCard(vm, row, it, changed); return }
    val bests = answer.optJSONArray("bests").jsonObjects()
    val best = bests.firstOrNull() ?: return
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    fun distance(o: JSONObject) = UnitFormatter.distanceFromMeters(o.optDouble("distanceM"), units)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(StudioText.t("Your best time"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            Text(workoutClock(best.optDouble("seconds")), style = forgeFigureStyle(34f), color = Forge.colors.text)
            Text(StudioText.t("over %@", distance(best)), style = Forge.type.body, color = Forge.colors.textSecondary)
            if (bests.size > 1) Note(StudioText.t("Also your best over %@", android.icu.text.ListFormatter.getInstance().format(bests.drop(1).map(::distance))))
        }
    }
}

/** The best recorded split of a workout beside the one before it, and what was compared (iOS `WorkoutPersonalBestView`). */
@Composable
internal fun BestSplitCard(best: com.noop.core.CoreTrainingSession.PersonalBest) {
    val seconds = best.numbers["seconds"] ?: return
    val previous = best.numbers["previousSeconds"] ?: return
    val length = if (best.numbers["meters"] == 1_000.0) "1 km" else "1 mi"
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(StudioText.t("New best recorded split"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            Text(workoutClock(seconds) + " · " + length, style = forgeFigureStyle(34f), color = Forge.colors.text)
            Text(StudioText.t("Previous: %@", workoutClock(previous)), style = Forge.type.body, color = Forge.colors.textSecondary)
            Note(StudioText.t("Compared with your earlier Forge recordings of this sport and split distance. Paused workouts and GPS gaps are excluded."))
        }
    }
}

/** null when it could not be read: the summary then shows what it always showed. */
internal suspend fun workoutAfter(context: android.content.Context, row: WorkoutRow): JSONObject? =
    CoreAfterWorkout.read(context, CoreWorkoutKey(row.deviceId, row.startTs, row.sport), row.source).json

/** "Change start or end": two sliders within the recorded workout, what the shorter one then holds, and the way back to the full one. */
@Composable
internal fun WorkoutSpanSheet(vm: AppViewModel, row: WorkoutRow, suggestedEnd: Long? = null, onDismiss: () -> Unit, changed: (WorkoutRow) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val at = rememberHourMinute()
    var read by remember { mutableStateOf<CoreAnswer?>(null) }
    var round by remember { mutableIntStateOf(0) }
    var from by remember { mutableFloatStateOf(0f) }
    var to by remember { mutableFloatStateOf(1f) }
    var seen by remember { mutableStateOf<CoreAnswer?>(null) }
    var busy by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    val state = read?.json?.optJSONObject("state")
    val first = state?.optLong("originalStartTs") ?: 0L
    val last = state?.optLong("originalEndTs") ?: 0L
    val refused = state?.str("refusal") != null
    // Whole minutes from the recorded start; the last step is the recorded end itself, also when it lies between two minutes.
    val steps = max(1f, ceil((last - first) / 60f))
    fun time(step: Float): Long = min(last, first + step.roundToInt() * 60L)
    LaunchedEffect(round) {
        read = null
        val answer = CoreSpan.read(context, shown(row))
        answer.json?.optJSONObject("state")?.let { s ->
            val a = s.optLong("originalStartTs"); val z = s.optLong("originalEndTs"); val most = max(1f, ceil((z - a) / 60f))
            fun step(ts: Long) = if (ts == z) most else min(most, ((ts - a) / 60f).roundToInt().toFloat())
            from = min(step(s.optLong("startTs")), most - 1)
            to = max(from + 1, step(suggestedEnd?.coerceIn(min(s.optLong("startTs") + 60, z), z) ?: s.optLong("endTs")))
        }
        read = answer
    }
    LaunchedEffect(from, to, read) {
        if (state == null || refused) return@LaunchedEffect
        // The slider passes many minutes; only the one it rests on is worked out.
        delay(250)
        seen = CoreSpan.preview(context, shown(row), time(from), time(to))
    }
    fun write(work: suspend () -> WorkoutsController.SpanDone) {
        busy = true; failure = null
        scope.launch {
            val done = work()
            busy = false
            if (done.row != null) { onDismiss(); changed(done.row) } else failure = done.refusal
        }
    }
    WorkoutSheet(StudioText.t("Change start or end"), onDismiss = { if (!busy) onDismiss() }) {
        when {
            read == null -> ForgePageLoading(cards = 2)
            state == null -> {
                Note(read?.refusalText ?: StudioText.t("This could not be read."))
                ForgeTextAction(StudioText.t("Try again")) { round++ }
            }
            refused -> Note(read?.json?.str("refusalText").orEmpty())
            else -> {
                val words = read?.json ?: JSONObject()
                Note(words.str("explainText").orEmpty())
                ForgeCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                        TimeSlider(StudioText.t("Start"), from, steps, at(time(from)), !busy) { from = min(it, steps - 1); if (from > to - 1) to = from + 1 }
                        TimeSlider(StudioText.t("time.end"), to, steps, at(time(to)), !busy) { to = max(it, 1f); if (to < from + 1) from = to - 1 }
                    }
                }
                SpanValues(seen)
                failure?.let { Note(it) }
                val shortened = state.optBoolean("isShortened")
                // At both ends of the recording there is nothing to shorten, only the full workout to bring back.
                val whole = time(from) == first && time(to) == last
                val moved = time(from) != state.optLong("startTs") || time(to) != state.optLong("endTs")
                if (!(whole && shortened)) StrengthButton(words.str("title").orEmpty(), Modifier.fillMaxWidth(), enabled = !busy && moved && seen?.json != null) {
                    write { vm.shortenWorkout(row, time(from), time(to)) }
                }
                if (shortened) StrengthButton(words.str("restoreText").orEmpty(), Modifier.fillMaxWidth(), tinted = false, enabled = !busy) { write { vm.restoreWorkout(row) } }
            }
        }
    }
}

@Composable
private fun TimeSlider(label: String, value: Float, steps: Float, time: String, enabled: Boolean, onChange: (Float) -> Unit) {
    Column {
        Fact(label, time, Modifier.clearAndSetSemantics {})
        Slider(value, { onChange(it.roundToInt().toFloat()) }, valueRange = 0f..steps, enabled = enabled,
               colors = SliderDefaults.colors(thumbColor = Forge.colors.trainingAccent, activeTrackColor = Forge.colors.trainingAccent),
               modifier = Modifier.semantics { contentDescription = label; stateDescription = time })
    }
}

/** What the shorter workout holds, and what cannot be known for a part of it. */
@Composable
private fun SpanValues(seen: CoreAnswer?) {
    val units = UnitPrefs.distanceSystem(LocalContext.current)
    val json = seen?.json
    val v = json?.optJSONObject("values")
    when {
        seen == null -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(3)) }
        json == null || v == null -> Note(seen.refusalText ?: StudioText.t("This could not be read."))
        else -> {
            ForgeCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    v.number("activeSeconds")?.let { Fact(StudioText.t("Active time"), workoutClock(it)) }
                    v.number("distanceM")?.let { Fact(StudioText.t("Distance"), UnitFormatter.distanceFromMeters(it, units)) }
                    v.number("avgHr")?.let { Fact(StudioText.t("Average heart rate"), "${it.roundToInt()} bpm") }
                    v.number("energyKcal")?.let { Fact(StudioText.t("Calories"), "${it.roundToInt()} kcal") }
                    v.number("climbM")?.let { Fact(StudioText.t("Climb"), workoutHeight(it, units)) }
                }
            }
            (json.optJSONArray("typedTexts").jsonStrings() + json.optJSONArray("unknownTexts").jsonStrings()).forEach { Note(it) }
        }
    }
}

/** A recording that ended without reaching the database: it waits on this phone, and here it is saved again. */
@Composable
internal fun UnsavedWorkoutsCard(vm: AppViewModel) {
    val waiting by vm.unsavedWorkouts.collectAsState()
    if (waiting.isEmpty()) return
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(StudioText.t("Not saved yet"), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            val at = rememberHourMinute()
            waiting.forEach { Fact(WorkoutEditing.shownSport(it.sport), at(it.startTs)) }
            Note(StudioText.t("Your recording is kept on this device. Try saving again."))
            ForgeCardButtons(StudioText.t("Try saving again"), tint = Forge.colors.trainingAccent) { vm.retryUnsavedWorkouts() }
        }
    }
}

/**
 * A workout with a way that was still running when the phone ended the app. It stands paused at its last known moment; whether it goes on
 * is the wearer's word. Put aside, it waits as a paused workout.
 */
@Composable
internal fun InterruptedWorkoutSheet(vm: AppViewModel, onContinued: () -> Unit) {
    val asks by vm.asksAboutInterrupted.collectAsState()
    val w = vm.activeWorkout.collectAsState().value
    val until = w?.interruptedAtMs
    if (!asks || w == null || until == null) return
    val context = LocalContext.current
    WorkoutSheet(StudioText.t("Your workout was interrupted"), onDismiss = vm::interruptedWorkoutAsked) {
        val at = rememberHourMinute()
        Text(StudioText.t("Forge was closed while it was running. Everything up to %@ is still here.", at(until / 1000)), style = Forge.type.body, color = Forge.colors.text)
        Fact(WorkoutEditing.shownSport(w.sport.name), at(w.startMs / 1000))
        Fact(StudioText.t("Active time"), workoutClock(max(0L, until - w.startMs - w.pausedDurationMs) / 1000.0))
        if (w.distanceM > 0) Fact(StudioText.t("Distance"), UnitFormatter.distanceFromMeters(w.distanceM, UnitPrefs.distanceSystem(context)))
        Note(StudioText.t("If you go on, the time and the way since then do not count."))
        ForgeCardButtons(StudioText.t("Resume workout"), StudioText.t("Save workout"), tint = Forge.colors.trainingAccent, onSecond = { vm.endWorkout() }) {
            vm.toggleWorkoutPause()
            onContinued()
        }
    }
}

/** A sheet that is only read or answered in place: its title and the way out. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun WorkoutSheet(title: String, onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    ForgeBottomSheet(onDismissRequest = onDismiss, containerColor = Forge.colors.canvas, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).navigationBarsPadding().padding(horizontal = ForgeMetrics.screenPadding).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(title, Modifier.weight(1f).semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
                TextButton(onClick = onDismiss) { Text(StudioText.t("Close"), color = Forge.colors.textSecondary) }
            }
            content()
        }
    }
}

@Composable
private fun Fact(label: String, value: String, modifier: Modifier = Modifier) =
    Row(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(label, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.textSecondary)
        Text(value, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum"), color = Forge.colors.text)
    }

@Composable
private fun Note(text: String) = Text(text, Modifier.fillMaxWidth(), style = Forge.type.caption, color = Forge.colors.textSecondary)
