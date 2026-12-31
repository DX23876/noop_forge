package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import com.noop.R
import com.noop.core.StudioText

/**
 * The way to say that an exercise is wrong (iOS `ExerciseReportButton`): the problem report with the exercise named in it. The
 * wearer writes and sends it; nothing goes out by itself.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ExerciseReportButton(id: String, title: String) {
    var open by rememberSaveable(id) { mutableStateOf(false) }
    ForgeTextAction(StudioText.t("Something wrong with this exercise?"), Forge.colors.textSecondary) { open = true }
    if (!open) return
    val close: () -> Unit = { open = false }
    ForgeOverlayPage(onDismiss = close) {
        BackHandler { close() }
        ForgeSceneBackdrop(ForgeBackdrop.Canvas) {
            val viewModel = activityViewModel()
            val first = StudioText.t("Exercise: %@ (%@)", title, id) + "\n"
            var draft by rememberSaveable(id) { mutableStateOf(first) }
            ForgePlainPage(stringResource(R.string.project_report_open), close) {
                if (viewModel != null) ReportForm(viewModel, draft, onDraft = { draft = it }, onDone = close)
            }
        }
    }
}
