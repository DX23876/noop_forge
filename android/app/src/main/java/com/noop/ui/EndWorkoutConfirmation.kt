package com.noop.ui

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import com.noop.R
import com.noop.core.StudioText

/** A recording below this many seconds asks whether it was meant, as iOS's `AppModel.minimumWorkoutSeconds`. */
private const val SHORT_RECORDING_SECONDS = 60L

/**
 * The one confirmation before a workout ends (#517), for the compact cards and the full screen alike.
 *
 * Under one minute it offers to keep the short recording or to throw it away, as the iPhone does; [workout] is read once
 * when the question opens, so its buttons never change under the finger.
 */
@Composable
internal fun EndWorkoutConfirmationDialog(
    workout: AppViewModel.ActiveWorkout,
    onConfirm: () -> Unit,
    onDiscard: () -> Unit,
    onDismiss: () -> Unit,
) {
    val isShort = remember(workout.startMs) {
        ActiveWorkoutClock.activeElapsedSeconds(startMs = workout.startMs, pausedAtMs = workout.pausedAtMs,
            pausedDurationMs = workout.pausedDurationMs, nowMs = System.currentTimeMillis()) < SHORT_RECORDING_SECONDS
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Palette.surfaceOverlay,
        title = {
            Text(uiString(R.string.l10n_live_workout_screen_end_this_workout_4869c76a),
                 style = NoopType.title2, color = Palette.textPrimary)
        },
        text = {
            Text(if (isShort) StudioText.t("Less than one minute recorded. Save it if this was intentional, or discard it.")
                 else uiString(R.string.l10n_live_workout_screen_this_stops_recording_and_saves_what_3e17a23e),
                 style = NoopType.subhead, color = Palette.textSecondary)
        },
        confirmButton = {
            if (isShort) TextButton(onClick = onDiscard) {
                Text(StudioText.t("Discard workout"), style = NoopType.body, color = Palette.statusCritical)
            }
            TextButton(onClick = onConfirm) {
                Text(if (isShort) StudioText.t("Save short recording") else uiString(R.string.l10n_live_workout_screen_end_workout_3e8d6238),
                     style = NoopType.body, color = if (isShort) Palette.trainingTint.legibleText() else Palette.statusCritical)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(uiString(R.string.l10n_live_workout_screen_cancel_77dfd213),
                     style = NoopType.body, color = Palette.textSecondary)
            }
        },
    )
}
