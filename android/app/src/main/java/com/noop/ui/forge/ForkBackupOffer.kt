package com.noop.ui.forge

import android.net.Uri
import android.widget.Toast
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.core.CoreImport
import com.noop.core.StudioText
import com.noop.ingest.ImportProgress
import com.noop.ui.AppViewModel
import com.noop.ui.ImportRunner

/**
 * The one place a backup file is chosen recognises a backup made in Aura and asks here whether to add what is missing
 * (owner 2026-12-31, iOS `ForkBackupOffer.swift`). Nothing is replaced, so no safety copy and no restart belong to it.
 * It runs through [ImportRunner] like every import: one at a time, kept alive when the page goes, and noted in the log.
 */
@Composable
internal fun ForkBackupOffer(uri: Uri, viewModel: AppViewModel, onDismiss: () -> Unit) {
    val context = LocalContext.current
    var adding by remember(uri) { mutableStateOf(false) }
    var outcome by remember(uri) { mutableStateOf<String?>(null) }

    val told = outcome
    when {
        told != null -> AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text(StudioText.t("Aura backup")) },
            // What was added is a list that can be longer than the screen.
            text = { Text(told, Modifier.verticalScroll(rememberScrollState())) },
            confirmButton = { TextButton(onClick = onDismiss) { Text(StudioText.t("OK")) } })
        adding -> AlertDialog(
            onDismissRequest = {}, confirmButton = {},
            text = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.size(24.dp))
                    Spacer(Modifier.width(ForgeMetrics.space4))
                    Text(StudioText.t("Importing…"))
                }
            })
        else -> AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text(StudioText.t("Add your Aura backup?")) },
            text = { Text(StudioText.t("Forge adds what it doesn't have yet: strap readings, nights, workouts, food, weight, journal and more. Your data stays. Only nights you corrected in Aura replace nights here that you never corrected.")) },
            confirmButton = {
                TextButton(onClick = {
                    val app = context.applicationContext
                    adding = ImportRunner.run(app, viewModel, onDone = { summary ->
                        outcome = summary.message
                        viewModel.loadWorkouts()
                    }) { CoreImport.importForkBackup(app, uri) }
                    if (!adding) {
                        // Another import holds the slot; its own step says so. This question stays open.
                        ImportProgress.state.value?.let {
                            Toast.makeText(context, ImportProgress.stepLabel(context, it), Toast.LENGTH_LONG).show()
                        }
                    }
                }) { Text(StudioText.t("Add")) }
            },
            dismissButton = { TextButton(onClick = onDismiss) { Text(StudioText.t("Cancel")) } })
    }
}
