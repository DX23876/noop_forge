package com.noop.ui.forge

import android.text.format.Formatter
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.IosShare
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.foundation.layout.fillMaxWidth
import com.noop.R
import com.noop.core.CoreReadableExport
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Analysis migration required: no. A page that writes stored rows into files; no stored or derived value changes.

/**
 * "Export everything" (iOS `ExportEverythingView`, package E): everything NOOP holds as files a person can open, from
 * the core's `ReadableExport`, with the raw strap data as an option that says what it adds before anyone waits for
 * it. Opened from Your data and from Backup, over the page it was opened from.
 */
@Composable
internal fun ExportEverythingPage(onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val colors = Forge.colors
    var includeRaw by remember { mutableStateOf(false) }
    // Asked for every export and never kept: this file is often made to be passed on.
    var includeSober by remember { mutableStateOf(false) }
    var includeMedications by remember { mutableStateOf(false) }
    var estimating by remember { mutableStateOf(true) }
    var estimate by remember { mutableStateOf<CoreReadableExport.Estimate?>(null) }
    var running by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<Pair<String, String>?>(null) }
    var progress by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    BackHandler(enabled = !running) { onBack() }
    LaunchedEffect(running) {
        progress = null
        while (running) {
            progress = withContext(Dispatchers.IO) { CoreReadableExport.progress() } ?: progress
            delay(300)
        }
    }

    LaunchedEffect(Unit) {
        estimate = withContext(Dispatchers.IO) { runCatching { CoreReadableExport.estimate(context) }.getOrNull() }
        estimating = false
    }

    val exported = stringResource(R.string.e_export_done_title)
    val problem = stringResource(R.string.e_export_problem_title)
    val save = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/zip")) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        running = true
        scope.launch {
            val r = withContext(Dispatchers.IO) {
                runCatching {
                    context.contentResolver.openOutputStream(uri)?.use { CoreReadableExport.write(context, includeRaw, includeSober, includeMedications, it) }
                        ?: CoreReadableExport.Result.Failed("openOutput")
                }.getOrElse { CoreReadableExport.Result.Failed(it.message ?: "write") }
            }
            running = false
            result = when (r) {
                is CoreReadableExport.Result.Done -> exported to context.getString(R.string.e_export_done_text)
                is CoreReadableExport.Result.Failed -> problem to context.getString(R.string.e_export_failed_text, r.why)
            }
        }
    }

    val rawHint = when {
        estimating -> stringResource(R.string.e_export_raw_estimating)
        (estimate?.rows ?: 0L) <= 0L -> stringResource(R.string.e_export_raw_none)
        else -> stringResource(R.string.e_export_raw_size,
                               Formatter.formatShortFileSize(context, maxOf(estimate?.zippedBytes ?: 1L, 1L)))
    }

    SettingsColumn {
        PageTitle(stringResource(R.string.e_export_title), onBack = { if (!running) onBack() })
        Text(stringResource(R.string.e_export_subtitle), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
        SettingsCard(title = stringResource(R.string.e_export_what_title), blurb = null, footer = {
            MarkedNote(stringResource(R.string.e_export_what_note), warning = false)
        }) {
            Text(stringResource(R.string.e_export_what_text), style = Forge.type.body, color = colors.text,
                 modifier = Modifier.padding(vertical = ForgeMetrics.space2))
        }
        SettingsCard(title = stringResource(R.string.e_export_raw_title), blurb = null) {
            ToggleRow(stringResource(R.string.e_export_raw_toggle), rawHint, includeRaw, enabled = !running) { includeRaw = it }
        }
        SettingsCard(title = StudioText.t("Only if you want"), blurb = null, footer = {
            MarkedNote(StudioText.t("Both start off each time you open this page."), warning = false)
        }) {
            ToggleRow(StudioText.t("Include the sober counter"),
                      StudioText.t("What you count, your stretches, urges and relapses."), includeSober,
                      enabled = !running) { includeSober = it }
            ToggleRow(StudioText.t("Include medications"), StudioText.t("Your medication list and what you ticked."),
                      includeMedications, enabled = !running) { includeMedications = it }
        }
        SettingsCard(title = null, blurb = null, footer = {
            MarkedNote(stringResource(R.string.e_export_backup_note), warning = false)
        }) {
            Column {
                if (running) {
                    val files = progress
                    LinkRow(StudioText.t("Working…"),
                            files?.let { (done, total) -> StudioText.t("Writing file %lld of %lld", minOf(done + 1, total), total) },
                            busy = true) {}
                    val bar = Modifier.fillMaxWidth().padding(bottom = ForgeMetrics.space2)
                    if (files == null) LinearProgressIndicator(modifier = bar, color = colors.accent)
                    else LinearProgressIndicator(progress = { files.first.toFloat() / files.second }, modifier = bar, color = colors.accent)
                } else {
                    ActionRow(Icons.Rounded.IosShare, stringResource(R.string.e_export_title)) {
                        save.launch(CoreReadableExport.suggestedName())
                    }
                }
            }
        }
    }

    result?.let { (title, text) ->
        AlertDialog(
            onDismissRequest = { result = null },
            containerColor = Forge.colors.surface,
            title = { Text(title, style = Forge.type.title2, color = colors.text) },
            text = { Text(text, style = Forge.type.subhead, color = colors.textSecondary) },
            confirmButton = {
                TextButton(onClick = { result = null }) {
                    Text(stringResource(R.string.l10n_components_close_bbfa773e), color = colors.accent)
                }
            },
        )
    }
}
