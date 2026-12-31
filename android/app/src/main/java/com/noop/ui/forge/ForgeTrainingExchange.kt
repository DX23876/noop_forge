package com.noop.ui.forge

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.PictureAsPdf
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.noop.core.CoreTrainingExchange
import com.noop.core.StudioText
import com.noop.ui.solidButtonColors
import java.io.File
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.launch

/**
 * "Import & export" of the training plan, as the iPhone's "Add" page has it: the plan as a file or a PDF, a plan file read
 * in, and a FitNotes or Strong history. A history and an OpenGym plan are reviewed on a page of their own first.
 */
@Composable
internal fun TrainingExchangeCard(onHistory: (CoreTrainingExchange.History) -> Unit, onOpenGym: (String) -> Unit,
                                  onPlanImported: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var said by remember { mutableStateOf<String?>(null) }
    fun work(block: suspend () -> String?) {
        if (busy) return
        busy = true; said = null
        scope.launch { try { said = block() } finally { busy = false } }
    }
    fun read(uri: Uri?, use: suspend (String) -> String?) {
        if (uri != null) work {
            core(context) { CoreTrainingExchange.text(context, uri) }?.let { use(it) } ?: StudioText.t("The selected file could not be opened.")
        }
    }
    val planPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        read(uri) { text ->
            when (core(context) { CoreTrainingExchange.importPlan(text) }) {
                "ok" -> { onPlanImported(); StudioText.t("The training plan was imported.") }
                "openGym" -> { onOpenGym(text); "" }
                "notSaved" -> StudioText.t("Not saved. Try again.")
                else -> StudioText.t("The training plan could not be imported.")
            }
        }
    }
    val historyPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        read(uri) { text ->
            val preview = core(context) { CoreTrainingExchange.previewHistory(text) }
            if (preview == null) StudioText.t("The workout history could not be imported.") else { onHistory(preview); "" }
        }
    }
    SettingsCard(StudioText.t("Import & export"), said?.takeIf { it.isNotEmpty() }) {
        ActionRow(Icons.Rounded.Share, StudioText.t("Share training plan")) {
            work {
                val file = core(context) {
                    CoreTrainingExchange.planFile(context)?.let { text -> export(context, "Forge-Training-Plan-${LocalDate.now()}.json") { it.writeText(text) } }
                }
                share(context, file, "application/json")
            }
        }
        HubDivider()
        ActionRow(Icons.Rounded.PictureAsPdf, StudioText.t("Export plan as PDF")) {
            work {
                val today = LocalDate.now().format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG))
                share(context, core(context) { CoreTrainingExchange.planSheet(context, today)?.let { TrainingPlanPdf.write(context, it) } }, "application/pdf")
            }
        }
        HubDivider()
        ActionRow(Icons.Rounded.FileDownload, StudioText.t("Import training plan")) { planPicker.launch(arrayOf("*/*")) }
        HubDivider()
        ActionRow(Icons.Rounded.History, StudioText.t("Import FitNotes or Strong history")) { historyPicker.launch(arrayOf("*/*")) }
    }
}

private fun export(context: Context, name: String, write: (File) -> Unit): File? = runCatching {
    File(File(context.cacheDir, "exports").apply { mkdirs() }, name).also(write)
}.getOrNull()

/** Opens the share sheet; the sentence to show when that did not work. */
private fun share(context: Context, file: File?, type: String): String? = runCatching {
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file!!)
    val send = Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    context.startActivity(Intent.createChooser(send, null))
    null
}.getOrElse { StudioText.t("The training plan could not be shared.") }

/** What a history file holds, before any of it is stored (iOS `TrainingHistoryImportPreviewView`). */
@Composable
internal fun TrainingHistoryReview(preview: CoreTrainingExchange.History, onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var saving by remember { mutableStateOf(false) }
    var stored by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val close = { if (!saving) onClose() }
    BackHandler(onBack = close)
    SettingsColumn {
        PageTitle(StudioText.t("Import preview"), close)
        if (stored) {
            ReportNote(if (preview.skipped > 0) StudioText.t("The history was imported. Some incomplete rows were skipped.")
                       else StudioText.t("The history was imported."))
            return@SettingsColumn
        }
        SettingsCard(StudioText.t("Ready to import"), null) {
            CountRow(StudioText.t("Workouts"), "${preview.workouts}")
            HubDivider(inset = 0.dp)
            CountRow(StudioText.t("Exercises"), "${preview.exercises}")
            HubDivider(inset = 0.dp)
            CountRow(StudioText.t("Sets"), "${preview.sets}")
        }
        SettingsCard(StudioText.t("Muscle mapping"),
                     StudioText.t("Mapped exercises flow directly into Strength, Training Load and the shared muscle map. Unknown exercises keep their original sets and can be assigned later.")) {
            CountRow(StudioText.t("Mapped automatically"), StudioText.t("%@ of %@", "${preview.mapped}", "${preview.exercises}"))
        }
        preview.assumedUnit?.let {
            ReportNote(StudioText.t("The file does not say its weight unit. The weights are read in %@, your unit for training.", it))
        }
        if (preview.skipped > 0) {
            Text(StudioText.t("%lld incomplete rows will be skipped", preview.skipped), style = Forge.type.subhead,
                 color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
        }
        if (failed) ReportNote(StudioText.t("The workout history could not be imported."))
        Button(colors = solidButtonColors(), enabled = !saving, modifier = Modifier.fillMaxWidth(), onClick = {
            saving = true; failed = false
            scope.launch {
                stored = core(context) { CoreTrainingExchange.importHistory(context, preview.token) }
                failed = !stored
                saving = false
            }
        }) { Text(StudioText.t("Import")) }
        ReportNote(StudioText.t("Only the normalized exercises and completed sets are stored. The selected import file is not copied into Forge."))
    }
}

@Composable
private fun CountRow(label: String, value: String) =
    Row(Modifier.fillMaxWidth().heightIn(min = 40.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
        Text(value, style = Forge.type.subhead.copy(fontFeatureSettings = "tnum"), color = Forge.colors.text)
    }
