package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.noop.core.CoreStudio
import com.noop.core.CoreTraining
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.forge.studio.StudioGuidedSessionView
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.text.DateFormat
import java.util.Date

/** Counts guided sessions whose page went without an answer, so the question about one follows at once. */
internal object GuidedParked {
    val revision = MutableStateFlow(0)
}

/**
 * What the app was closed on, asked whenever it comes to the front: a strength workout nobody finished for four hours
 * (iOS `ActiveSessionController.restoreIfNeeded`), then a guided session (iOS `StudioGuidedReturn`). One question at a
 * time. Both rules and what saving means stand in the core. A debug launch aimed at a page is left alone.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeUnfinishedHost(viewModel: AppViewModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val select = LocalForgeTabSelect.current
    var workout by remember { mutableStateOf<CoreTraining.Running?>(null) }
    var guided by remember { mutableStateOf<JSONObject?>(null) }
    var resumed by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var asks by remember { mutableIntStateOf(0) }
    val owner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_RESUME) asks++ }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val parked by GuidedParked.revision.collectAsState()
    LaunchedEffect(asks, parked) {
        if (asks == 0 || ForgeDemoStart.requested(context) || workout != null || guided != null || resumed) return@LaunchedEffect
        failed = false
        // The open logger is still at it, as on the iPhone: nothing is asked or dropped under it.
        workout = if (RestNotification.loggerOnScreen) null else core(context) { CoreTraining.forgotten() }
        if (workout == null) guided = core(context) { CoreStudio.call(context, "studio.session.guidedWaiting") }?.optJSONObject("waiting")
    }

    workout?.let { left ->
        fun settle(choice: String) {
            if (busy) return
            busy = true
            scope.launch {
                val done = core(context) { CoreTraining.settleForgotten(left.id, choice) }
                busy = false
                failed = !done
                if (!done) return@launch
                workout = null
                if (choice == "resume") openRunningWorkout(select)
                else {
                    ForgeDesign.openTraining = "sessionOver"
                    workoutSettled(context, saved = choice == "save")
                }
                asks++
            }
        }
        val started = DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(left.startedAt * 1000))
        ForgeAskDialog(StudioText.t("Unfinished workout"),
            if (failed) StudioText.t("The workout could not be saved.")
            else StudioText.t("%@ from %@ was never finished. Saving ends it at its last logged change.", left.title, started),
            enabled = !busy,
            // Nothing is decided by a tap beside it; the question comes back when the app does.
            onDismiss = { workout = null },
            choices = listOf(AskChoice(StudioText.t("Save")) { settle("save") }, AskChoice(StudioText.t("Resume")) { settle("resume") },
                             AskChoice(StudioText.t("Discard"), danger = true) { settle("discard") }))
    }
    guided?.let { left ->
        fun settle(save: Boolean) {
            if (busy) return
            busy = true
            scope.launch {
                core(context) { CoreStudio.call(context, "studio.session.guidedSettle", JSONObject().put("save", save)) }
                busy = false
                guided = null
                if (save) com.noop.core.CoreShadow.noteDataChanged()
            }
        }
        ForgeAskDialog(left.optString("title"), left.optString("body"), enabled = !busy, onDismiss = { guided = null }, choices = listOfNotNull(
            AskChoice(left.optString("goOn")) { guided = null; resumed = true }.takeIf { left.optBoolean("canGoOn") },
            AskChoice(left.optString("save")) { settle(true) },
            AskChoice(left.optString("discard"), danger = true) { settle(false) }))
    }
    if (resumed) ForgeOverlayPage(onDismiss = { resumed = false }) {
        StudioGuidedSessionView(script = remember { JSONObject().put("resume", true) }, heartRate = { viewModel.bpm.value },
                                onFinish = { out ->
                                    resumed = false
                                    if (out.optBoolean("recorded")) com.noop.core.CoreShadow.noteDataChanged()
                                })
    }
}
