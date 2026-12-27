package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.analytics.WorkoutSport
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs
import com.noop.ui.WorkoutEditing
import com.noop.ui.WorkoutsHost

/**
 * What belongs to "Start or finish a workout" as the double tap (iOS `DoubleTapWorkoutRows`): which sport it starts,
 * what the strap answers, and what the phone can and cannot do from a pocket.
 */
@Composable
internal fun DoubleTapWorkoutRows() {
    val context = LocalContext.current
    // Empty is "Last used".
    var sport by remember { mutableStateOf(WorkoutsHost.chosenSport(context)) }
    val sports = remember { listOf("") + WorkoutSport.all.map { it.name }.filter { it.lowercase() !in STRENGTH_SPORTS } }
    val label = @Composable { name: String -> if (name.isEmpty()) StudioText.t("Last used") else WorkoutEditing.shownSport(name) }
    RowDivider()
    SettingRow(StudioText.t("Workout it starts")) {
        MenuPicker(label(sport), sports, label = label, onSelect = { sport = it; WorkoutsHost.setChosenSport(context, it) })
    }
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Note(StudioText.t("One buzz: the workout runs. Three buzzes: it is finished. No buzz: nothing happened."))
        Note(StudioText.t("Tapped by mistake? Double-tap again within 10 seconds. The workout goes on, or the start is taken back. Under a minute is not kept."))
        Note(StudioText.t("Your phone records a route from the pocket only if you opened the workout on the phone before: choose it and tap “Start with a double tap”. Otherwise time and heart rate are recorded, and the route begins when you open Forge."))
        Note(StudioText.t("A running strength workout keeps the double tap for its sets."))
        if (!NoopPrefs.backgroundConnection(context)) {
            Note(StudioText.t("“Keep connected in the background” is off, so the double tap only works while Forge is open."))
        }
    }
}

@Composable
private fun Note(text: String) = Text(text, style = Forge.type.footnote, color = Forge.colors.textSecondary)

/** The waiting workout over the tabs, wherever it was opened, and the live one once the tap started it. */
@Composable
internal fun ForgeStrapWorkoutHost(viewModel: AppViewModel, covers: ForgeCovers) {
    val control = viewModel.strapWorkout
    val ready by control.ready.collectAsStateWithLifecycle()
    val started by control.startToShow.collectAsStateWithLifecycle()
    ready?.let { waiting ->
        ForgeOverlayPage(onDismiss = control::endReady) { com.noop.ui.ActiveWorkoutReadyPage(control, waiting) }
    }
    LaunchedEffect(started) {
        if (!started) return@LaunchedEffect
        control.startShown()
        if (viewModel.activeWorkout.value != null) covers.liveWorkout = true
    }
}
