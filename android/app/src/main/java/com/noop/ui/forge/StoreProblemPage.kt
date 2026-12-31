package com.noop.ui.forge

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import com.noop.R
import com.noop.core.BackupFailures
import com.noop.core.CoreBackup
import com.noop.core.CoreShadow
import com.noop.core.CoreStoreRescue
import com.noop.core.StudioText
import com.noop.core.SwiftCore
import com.noop.ui.AppViewModel
import com.noop.ui.NoopButton
import com.noop.ui.NoopButtonKind
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Over the whole app while the core's store does not open: what happened, that the strap keeps its history meanwhile,
 * and what the wearer can do; after a rebuild, once, what came over (iOS `StoreProblemHost`). Reasons, words and the
 * rebuild are the core's ([CoreStoreRescue]). Nothing here changes a file without a tap.
 *
 * It asks once a second until a store is open in this process, then never again. Only seconds with the app in front
 * count towards a passing problem's patience.
 */
@Composable
fun StoreProblemOverlay() {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    val demo = ForgeDemoStart.storeProblem
    var state by remember { mutableStateOf<CoreStoreRescue.State?>(null) }
    var work by remember { mutableStateOf<StoreWork?>(null) }
    var dismissed by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        if (!withContext(Dispatchers.IO) { SwiftCore.available }) return@LaunchedEffect
        var seen = 0
        while (true) {
            val inFront = owner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)
            if (inFront) seen += 1
            if (work == null) {
                val next = withContext(Dispatchers.IO) { CoreStoreRescue.state(context, seen, demo) }
                if (next != null && next != state) state = next
                if (demo != null && next != null) break
                if (next?.opened == true) break
                // A file that is only locked opens as soon as the system allows it; a broken one answers at once.
                if (inFront && seen % 5 == 0) withContext(Dispatchers.IO) { CoreShadow.openStore(context) }
            }
            delay(1_000)
        }
    }

    val shown = state ?: return
    val result = shown.result
    val page = shown.page
    if (dismissed || (result == null && page == null)) return
    // A window of its own: it lies over any page already open, and TalkBack reads nothing behind it.
    Dialog(onDismissRequest = { },
           properties = DialogProperties(dismissOnBackPress = false, dismissOnClickOutside = false,
                                         usePlatformDefaultWidth = false)) {
        ForgeHostedClassic {
            Surface(Modifier.fillMaxSize(), color = Forge.colors.canvas) {
                if (result != null) {
                    ResultPage(result) {
                        dismissed = true
                        if (demo == null) Thread { CoreStoreRescue.seen(context.applicationContext) }.start()
                    }
                } else if (page != null) {
                    ProblemPage(page, work, demo != null) { work = it }
                }
            }
        }
    }
}

private enum class StoreWork { RETRY, COPY, RESTORE, REBUILD }

private sealed interface StoreAsk {
    data class Rebuild(val text: String) : StoreAsk
    data class StartEmpty(val text: String) : StoreAsk
    data object RestoreLarge : StoreAsk
    data class Notice(val text: String) : StoreAsk
}

@Composable
private fun ProblemPage(page: CoreStoreRescue.Page, work: StoreWork?, inert: Boolean, onWork: (StoreWork?) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var ask by remember { mutableStateOf<StoreAsk?>(null) }
    var percent by remember { mutableIntStateOf(0) }
    var reporting by rememberSaveable { mutableStateOf(false) }
    var draft by rememberSaveable { mutableStateOf("") }

    /** One thing at a time, off the main thread, and none of them in a demo start. */
    fun <T> begin(kind: StoreWork, job: () -> T, done: (T) -> Unit) {
        if (work != null || inert) return
        onWork(kind)
        scope.launch {
            try {
                done(withContext(Dispatchers.IO) { job() })
            } finally {
                onWork(null)
            }
        }
    }

    fun finishRestore(end: CoreBackup.Result) {
        when (end) {
            CoreBackup.Result.Imported -> ForgeUi.restart(context)
            is CoreBackup.Result.TooLarge -> ask = StoreAsk.RestoreLarge
            is CoreBackup.Result.Failed -> ask = StoreAsk.Notice(BackupFailures.say(context, end.why, restoring = true))
            CoreBackup.Result.Done -> Unit
        }
    }

    // The app was built without its store, so an opened one starts it again, as after a restore.
    fun retry() = begin(StoreWork.RETRY, { CoreStoreRescue.retry(context) }) { open ->
        if (open) ForgeUi.restart(context) else ask = StoreAsk.Notice(StudioText.t("Your data still can't be opened."))
    }

    fun rebuild(allowEmpty: Boolean) {
        percent = 0
        begin(StoreWork.REBUILD, { CoreStoreRescue.rebuild(context, allowEmpty) }) { end ->
            when (end.error) {
                null -> ForgeUi.restart(context)
                "nothingReadable" -> ask = StoreAsk.StartEmpty(end.message)
                else -> ask = StoreAsk.Notice(end.message)
            }
        }
    }

    val copy = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/zip")) { uri ->
        if (uri != null) begin(StoreWork.COPY, { CoreStoreRescue.saveCopy(context, uri) }) { problem ->
            if (problem != null) ask = StoreAsk.Notice(problem)
        }
    }
    val restore = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) begin(StoreWork.RESTORE, {
            // No copy of the present data first: that copy is written from an open store. The core keeps the file.
            runCatching { context.contentResolver.openInputStream(uri) }.getOrNull()
                ?.use { CoreBackup.import(context, it, withSafetyCopy = false) } ?: CoreBackup.Result.Failed("openInput")
        }, ::finishRestore)
    }

    if (work == StoreWork.REBUILD) {
        val view = LocalView.current
        DisposableEffect(Unit) {
            view.keepScreenOn = true
            onDispose { view.keepScreenOn = false }
        }
        LaunchedEffect(Unit) {
            while (true) {
                percent = withContext(Dispatchers.IO) { CoreStoreRescue.progress(context) }
                delay(500)
            }
        }
    }

    StoreColumn {
        Words(page.title, page.lines)
        if (work == StoreWork.REBUILD) {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(StudioText.t("Rebuilding your data"), style = Forge.type.headline, color = Forge.colors.text)
                    Text(stringResource(R.string.forge_migration_percent, percent), style = Forge.type.captionNumber, color = Forge.colors.textSecondary)
                }
                LinearProgressIndicator(progress = { percent.coerceIn(0, 100) / 100f }, color = Forge.colors.accent,
                                        trackColor = Forge.colors.inset, modifier = Modifier.fillMaxWidth())
                Text(StudioText.t("Keep Forge open. If it is interrupted, your old file is still there."),
                     style = Forge.type.subhead, color = Forge.colors.textSecondary)
            }
        } else {
            NoopButton(text = if (work == StoreWork.RETRY) StudioText.t("Working…")
                              else page.actions.firstOrNull { it.step == "retry" }?.title.orEmpty(),
                       kind = NoopButtonKind.Primary, fullWidth = true, enabled = work == null) { retry() }
            val rows = page.actions.filter { it.step != "retry" }
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                rows.forEachIndexed { index, action ->
                    if (index > 0) HorizontalDivider(color = Forge.colors.divider,
                                                     modifier = Modifier.padding(start = ForgeMetrics.space4))
                    val busy = (action.step == "copy" && work == StoreWork.COPY) ||
                        (action.step == "restore" && work == StoreWork.RESTORE)
                    ActionLine(action, busy, enabled = work == null) {
                        when (action.step) {
                            "copy" -> if (!inert) copy.launch(CoreStoreRescue.copyName())
                            "restore" -> if (!inert) restore.launch(arrayOf("*/*"))
                            "report" -> {
                                if (draft.isEmpty()) draft = page.reportDraft
                                reporting = true
                            }
                            "rebuild" -> ask = StoreAsk.Rebuild(page.question)
                        }
                    }
                }
            }
        }
    }

    ask?.let { question ->
        StoreAskDialog(question, onDismiss = { ask = null }) {
            ask = null
            when (question) {
                is StoreAsk.Rebuild -> rebuild(allowEmpty = false)
                is StoreAsk.StartEmpty -> rebuild(allowEmpty = true)
                StoreAsk.RestoreLarge -> begin(StoreWork.RESTORE, { CoreBackup.importStagedAnyway(context) }, ::finishRestore)
                is StoreAsk.Notice -> Unit
            }
        }
    }

    if (reporting) {
        val close = { reporting = false }
        Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Surface(Modifier.fillMaxSize(), color = Forge.colors.canvas) {
                ProblemReportPage(viewModel<AppViewModel>(), draft, onDraft = { draft = it }, picture = null, onBack = close)
            }
        }
    }
}

@Composable
private fun StoreAskDialog(ask: StoreAsk, onDismiss: () -> Unit, onYes: () -> Unit) {
    val title = when (ask) {
        is StoreAsk.Rebuild -> StudioText.t("Rebuild your data?")
        is StoreAsk.StartEmpty -> StudioText.t("Start with empty data?")
        StoreAsk.RestoreLarge -> StudioText.t("Backup problem")
        is StoreAsk.Notice -> StudioText.t("That did not work")
    }
    val text = when (ask) {
        is StoreAsk.Rebuild -> ask.text
        is StoreAsk.StartEmpty -> ask.text
        StoreAsk.RestoreLarge -> stringResource(R.string.forge_backup_too_large)
        is StoreAsk.Notice -> ask.text
    }
    val yes = when (ask) {
        is StoreAsk.Rebuild -> StudioText.t("Rebuild")
        is StoreAsk.StartEmpty -> StudioText.t("Start with empty data")
        StoreAsk.RestoreLarge -> StudioText.t("Restore")
        is StoreAsk.Notice -> StudioText.t("OK")
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(text) },
        confirmButton = { TextButton(onClick = onYes) { Text(yes) } },
        dismissButton = if (ask is StoreAsk.Notice) null else {
            { TextButton(onClick = onDismiss) { Text(StudioText.t("Cancel")) } }
        },
    )
}

@Composable
private fun ResultPage(result: CoreStoreRescue.Result, onContinue: () -> Unit) {
    StoreColumn {
        Words(result.title, listOf(result.text))
        if (result.carried.isNotEmpty()) ResultRows(StudioText.t("Carried over"), result.carried)
        if (result.left.isNotEmpty()) ResultRows(StudioText.t("Left behind"), result.left)
        NoopButton(text = StudioText.t("Continue"), kind = NoopButtonKind.Primary, fullWidth = true, onClick = onContinue)
    }
}

@Composable
private fun ResultRows(title: String, rows: List<CoreStoreRescue.Row>) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(title, style = Forge.type.headline, color = Forge.colors.textSecondary, modifier = Modifier.semantics { heading() })
        ForgeCard(Modifier.fillMaxWidth()) {
            rows.forEach { row ->
                Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space1).semantics(mergeDescendants = true) { },
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    Text(row.name, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                    Text(row.value, style = Forge.type.bodyNumber, color = Forge.colors.textSecondary)
                }
            }
        }
    }
}

@Composable
private fun ActionLine(action: CoreStoreRescue.Action, busy: Boolean, enabled: Boolean, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Column(Modifier.weight(1f)) {
            Text(action.title, style = Forge.type.headline, color = Forge.colors.text)
            if (action.detail != null) Text(action.detail, style = Forge.type.subhead, color = Forge.colors.textSecondary)
        }
        if (busy) CircularProgressIndicator(Modifier.size(20.dp), color = Forge.colors.accent, strokeWidth = 2.dp)
    }
}

@Composable
private fun Words(title: String, lines: List<String>) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Text(title, style = Forge.type.title1, color = Forge.colors.text, modifier = Modifier.semantics { heading() })
        lines.forEach { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
    }
}

@Composable
private fun StoreColumn(content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())
               .padding(horizontal = ForgeMetrics.screenPadding, vertical = ForgeMetrics.space8)
               .widthIn(max = ForgeMetrics.maxContentWidth),
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space6), content = content)
}
