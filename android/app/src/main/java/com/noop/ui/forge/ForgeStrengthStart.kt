package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreTraining
import com.noop.core.StudioText
import kotlinx.coroutines.launch

/*
 * One strength workout at a time (iOS `ActiveSessionController`, `ActiveSessionPresentation`). Every start goes through
 * `StrengthStarts`: the core starts nothing over an unfinished workout but names it, and the question below asks what
 * becomes of it. Analysis migration required: no.
 */

/** Opens the logger of the running strength workout from wherever it is asked for. */
internal fun openRunningWorkout(select: (ForgeTab) -> Unit) {
    ForgeDesign.openTraining = "session"
    select(ForgeTab.Training)
}

/** Whether a strength workout is unfinished. */
internal suspend fun runsStrengthWorkout(context: Context): Boolean = core(context) { CoreTraining.draft() } != null

internal object StrengthStarts {
    /** A start that met a running workout. [open] shows the logger, whichever of the two workouts it holds then. */
    data class Asked(val routineIds: List<String>, val running: CoreTraining.Running, val open: () -> Unit)

    var asked by mutableStateOf<Asked?>(null)
    /** A start did not work and its page has no place to say so. */
    var failed by mutableStateOf(false)

    /**
     * Starts these routines, none meaning a free workout, then [open]s the logger. With a workout running nothing starts
     * and [StrengthStartHost] asks. False when it did not start and nobody was asked, for a page that says so itself.
     */
    suspend fun start(context: Context, routineIds: List<String>, open: () -> Unit): Boolean =
        take(core(context) { CoreTraining.start(routineIds, TrainingStepPrefs.roundArgs(context)) }, routineIds, open)

    /** [start] for a page without a line for a start that failed: the host says it. */
    suspend fun startOrSay(context: Context, routineIds: List<String>, open: () -> Unit) {
        failed = !start(context, routineIds, open)
    }

    /** The wearer's answer about the running workout, and the start behind it. */
    suspend fun answer(context: Context, of: Asked, choice: String): Boolean {
        val result = core(context) {
            CoreTraining.start(of.routineIds, TrainingStepPrefs.roundArgs(context), CoreTraining.Answer(choice, of.running.id))
        }
        // The old one can be settled although the new one did not start.
        val settled = result is CoreTraining.Start.Started ||
            result is CoreTraining.Start.Failed && core(context) { CoreTraining.draft() }?.id != of.running.id
        if (settled) workoutSettled(context, saved = choice == "save")
        return take(result, of.routineIds, of.open)
    }

    private fun take(result: CoreTraining.Start, routineIds: List<String>, open: () -> Unit): Boolean = when (result) {
        is CoreTraining.Start.Started -> { asked = null; open(); true }
        is CoreTraining.Start.InTheWay -> { asked = Asked(routineIds, result.running, open); true }
        CoreTraining.Start.Failed -> false
    }
}

/** A workout was saved or dropped away from its page: its rest is over and every reader of the store reads again. */
internal fun workoutSettled(context: Context, saved: Boolean) {
    KeptRest.end(context)
    com.noop.core.CoreShadow.noteDataChanged()
    // intervals.icu: the core uploads the workout now when uploads are on and automatic.
    if (saved) com.noop.ui.IntervalsICUAutoScheduler.afterWorkoutSaved(context)
}

/** "A workout is already running": back to it, save its done sets and start, drop it and start, or neither. */
@Composable
internal fun StrengthStartHost() {
    if (StrengthStarts.failed) ForgeAskDialog(StudioText.t("The workout could not be started."), text = null,
        onDismiss = { StrengthStarts.failed = false }, choices = listOf(AskChoice(StudioText.t("OK")) { StrengthStarts.failed = false }))
    val asked = StrengthStarts.asked ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember(asked) { mutableStateOf(false) }
    var failed by remember(asked) { mutableStateOf(false) }
    fun answer(choice: String) {
        if (busy) return
        busy = true
        scope.launch {
            failed = !StrengthStarts.answer(context, asked, choice)
            busy = false
        }
    }
    val text = when {
        asked.running.problem != null -> StudioText.t("The workout could not be saved.")
        failed -> StudioText.t("The workout could not be started.")
        else -> StudioText.t("Only one workout can run at a time.")
    }
    ForgeAskDialog(StudioText.t("A workout is already running"), text, enabled = !busy, onDismiss = { StrengthStarts.asked = null },
        choices = listOfNotNull(
            AskChoice(StudioText.t("Return to %@", asked.running.title)) { StrengthStarts.asked = null; asked.open() },
            // Without a done set there is nothing to save.
            AskChoice(StudioText.t("Finish it and start")) { answer("save") }.takeIf { asked.running.holdsWork },
            AskChoice(StudioText.t("Discard it and start"), danger = true) { answer("discard") },
            AskChoice(StudioText.t("Cancel")) { StrengthStarts.asked = null }))
}

internal data class AskChoice(val text: String, val danger: Boolean = false, val onClick: () -> Unit)

/** A question with more than two answers, one under the other. */
@Composable
internal fun ForgeAskDialog(title: String, text: String?, choices: List<AskChoice>, enabled: Boolean = true, onDismiss: () -> Unit) {
    AlertDialog(onDismissRequest = { if (enabled) onDismiss() }, title = { Text(title) }, text = text?.let { { Text(it) } },
        confirmButton = {
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End) {
                choices.forEach { choice ->
                    TextButton(onClick = choice.onClick, enabled = enabled, modifier = Modifier.heightIn(min = 48.dp)) {
                        if (choice.danger) Text(choice.text, color = ForgeTokens.Color.systemRed.resolve(), textAlign = TextAlign.End)
                        else Text(choice.text, textAlign = TextAlign.End)
                    }
                }
            }
        })
}
