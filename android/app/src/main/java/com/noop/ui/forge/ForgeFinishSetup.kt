package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Checklist
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreFinishSetup
import com.noop.core.CoreLooks
import com.noop.core.StudioText
import com.noop.ui.BackupSyncPrefs
import com.noop.ui.NoopPrefs
import com.noop.ui.legibleText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/*
 * Fork (DX23876), usability round 2026-12-26, as iOS's `ForgeFinishSetup.swift`: what the setup leaves for later and the notes
 * about what moved. The rules and the words are the core's (`setup.finish`, `moved.take`).
 */

/** What this phone knows about the points: which are set up now. Which there are is the core's. */
internal object ForgeFinishSetup {
    /** Moves on when a point changed, so the lines on Today and You read again. */
    val revision = MutableStateFlow(0)

    fun changed() { revision.value += 1 }

    /** Blocking; off the main thread. */
    fun read(context: Context): CoreFinishSetup.Page? = CoreFinishSetup.page(com.noop.ui.BottomBarStyleStore.coachEnabled, buildList {
        if (BackupSyncPrefs.treeUri(context) != null) add("backup")
        if (NoopPrefs.smartAlarmEnabled(context)) add("alarm")
        if (com.noop.ai.CoachMemoryModel.isDownloaded(context)) add("coachMemory")
    }, demo = ForgeDemoStart.finishSetup)
}

@Composable
internal fun rememberFinishSetup(): CoreFinishSetup.Page? {
    val app = LocalContext.current.applicationContext
    val revision by ForgeFinishSetup.revision.collectAsState()
    // Every return to the app or to the page reads again: a folder or an alarm may have been set meanwhile.
    val shown = rememberShownCount()
    val page by produceState<CoreFinishSetup.Page?>(null, revision, shown) { value = withContext(Dispatchers.IO) { ForgeFinishSetup.read(app) } }
    return page
}

/** Counts how often the screen came to the front, so what the system or another page changed is read again. */
@Composable
internal fun rememberShownCount(): Int {
    var count by remember { mutableStateOf(0) }
    val owner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    androidx.compose.runtime.DisposableEffect(owner) {
        val observer = androidx.lifecycle.LifecycleEventObserver { _, event -> if (event == androidx.lifecycle.Lifecycle.Event.ON_RESUME) count += 1 }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    return count
}

/** One line with how far the setup is, on Today and on You; gone once every point is done or put aside. */
@Composable
internal fun ForgeFinishSetupLine(onOpen: () -> Unit) {
    val page = rememberFinishSetup()?.takeIf { it.progress.isNotEmpty() } ?: return
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
        HubRow(Icons.Rounded.Checklist, MenuTopic.goals.symbol(), page.title, page.progress, onClick = onOpen)
    }
}

/**
 * The points left over from the setup, each with what it is good for. A row opens the page the point lives on; one that is not
 * wanted is put aside and can be taken back.
 */
@Composable
internal fun ForgeFinishSetupPage(onBack: () -> Unit, onOpen: (ForgeSettingsSub) -> Unit, onOpenPage: (ForgeSettingsPage) -> Unit) {
    val page = rememberFinishSetup()
    val scope = rememberCoroutineScope()
    var asking by remember { mutableStateOf<CoreFinishSetup.Row?>(null) }
    val colors = Forge.colors
    val open: (String) -> Unit = { target ->
        when (target) {
            "backupSync" -> onOpen(ForgeSettingsSub.BackupSync)
            "dataSources" -> onOpen(ForgeSettingsSub.DataSources)
            "appearance" -> onOpen(ForgeSettingsSub.ReadyLooks)
            "coachSettings" -> onOpenPage(ForgeSettingsPage.Coach)
            else -> ForgeHelpRequest.target = target
        }
    }
    fun change(run: () -> Unit) { scope.launch { withContext(Dispatchers.IO) { run() }; ForgeFinishSetup.changed() } }
    SettingsColumn {
        PageTitle(StudioText.t("Finish setting up"), onBack)
        Text(StudioText.t("Each point is quick and nothing here is a must."), style = Forge.type.footnote, color = colors.textSecondary)
        page?.rows?.forEach { row ->
            ForgeCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                        Text(row.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text, modifier = Modifier.weight(1f))
                        if (row.status != "open") {
                            Icon(if (row.status == "done") Icons.Rounded.Check else Icons.Rounded.Remove, contentDescription = null,
                                 tint = colors.textSecondary, modifier = Modifier.size(16.dp))
                            val statusWord = if (row.status == "done") "Done" else "Not interested"
                            Text(StudioText.t(statusWord), style = Forge.type.footnote, color = colors.textSecondary)
                        }
                    }
                    Text(if (row.status == "declined" && row.id == "backup") page.withoutBackup else row.reason,
                         style = Forge.type.footnote, color = colors.textSecondary)
                    Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
                        when (row.status) {
                            "open" -> {
                                PointAction(StudioText.t("Set up"), colors.accent) { open(row.target) }
                                PointAction(StudioText.t("Not interested"), colors.textSecondary) {
                                    if (row.asks) asking = row else change { CoreFinishSetup.decline(row.id) }
                                }
                            }
                            "done" -> PointAction(StudioText.t("Open"), colors.textSecondary) { open(row.target) }
                            else -> PointAction(StudioText.t("Undo"), colors.textSecondary) { change { CoreFinishSetup.undo(row.id) } }
                        }
                    }
                }
            }
        }
    }
    asking?.let { row ->
        AlertDialog(
            onDismissRequest = { asking = null },
            title = { Text(StudioText.t("Do without a backup?")) },
            text = { Text(page?.withoutBackup.orEmpty()) },
            confirmButton = { TextButton(onClick = { asking = null; open(row.target) }) { Text(StudioText.t("Set up a backup")) } },
            dismissButton = {
                TextButton(onClick = { asking = null; change { CoreFinishSetup.decline(row.id) } }) { Text(StudioText.t("No backup")) }
            })
    }
}

@Composable
private fun PointAction(text: String, tint: Color, onClick: () -> Unit) {
    Box(Modifier.clickable(role = Role.Button, onClick = onClick).heightIn(min = ForgeMetrics.minHitTarget), contentAlignment = Alignment.CenterStart) {
        Text(text, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleText())
    }
}

/**
 * Where a thing that moved is now, one line at the head of the page it left ("today", "health", "settings"). Said once to people
 * who used the app before and never again, closed or not.
 */
@Composable
internal fun ForgeMovedNote(place: String) {
    var note by remember(place) { mutableStateOf<String?>(null) }
    LaunchedEffect(place) {
        note = withContext(Dispatchers.IO) {
            // Whoever is in the app without having ended the setup under this version knew it before. The first answer counts, so
            // a setup that ended today has already said no (iOS asks the same at launch).
            CoreFinishSetup.begin(usedBefore = true)
            CoreFinishSetup.movedNote(place)
        }
    }
    val text = note ?: return
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space3) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Icon(Icons.AutoMirrored.Rounded.ArrowForward, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(18.dp))
            Text(text, style = Forge.type.footnote, color = Forge.colors.text, modifier = Modifier.weight(1f))
            val hide = StudioText.t("Hide tip")
            Box(Modifier.offset(x = 12.dp).size(ForgeMetrics.minHitTarget).clickable(role = Role.Button) { note = null }.semantics { contentDescription = hide },
                contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Close, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(16.dp))
            }
        }
    }
}

/**
 * The four ready looks of the setup (onboarding round 7), now a page of their own under Settings, Appearance: one tap writes the
 * colours, the background and the cards together, and every one of them stays adjustable (iOS `ForgeReadyLooksView`).
 */
@Composable
internal fun ForgeReadyLooksPage(onBack: () -> Unit, onOpenAppearance: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val looks by produceState(emptyList<CoreLooks.Look>()) { value = withContext(Dispatchers.IO) { CoreLooks.list() } }
    var chosen by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(looks) { if (looks.isNotEmpty()) chosen = CoreLooks.current(context, looks) }
    // Looking at them is what the setup's list asks for: whoever stays with the look they have is done too.
    LaunchedEffect(Unit) { withContext(Dispatchers.IO) { CoreFinishSetup.done("appearance") }; ForgeFinishSetup.changed() }
    SettingsColumn {
        PageTitle(StudioText.t("Ready looks"), onBack)
        Text(StudioText.t("One tap sets the colours, the background and the cards. The whole app follows at once."),
             style = Forge.type.footnote, color = colors.textSecondary)
        looks.forEach { look ->
            val on = chosen == look.id
            val shape = RoundedCornerShape(ForgeMetrics.cardRadius)
            ForgeCard(Modifier.fillMaxWidth().then(if (on) Modifier.border(2.dp, colors.accent, shape) else Modifier)
                          .selectable(selected = on, role = Role.RadioButton) { CoreLooks.apply(context, look); chosen = look.id },
                      contentPadding = ForgeMetrics.space3) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    com.noop.ui.OnboardingIcon(look.symbol, look.color, 40.dp)
                    Column(Modifier.weight(1f)) {
                        Text(look.title, style = Forge.type.body.copy(fontWeight = FontWeight.Medium), color = colors.text)
                        Text(look.blurb, style = Forge.type.footnote, color = colors.textSecondary)
                    }
                    Icon(if (on) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, contentDescription = null,
                         tint = if (on) colors.accent else colors.textTertiary, modifier = Modifier.size(24.dp))
                }
            }
        }
        if (looks.isNotEmpty() && chosen == null) {
            Text(StudioText.t("You have set your own look. A tap on one of these replaces it."), style = Forge.type.footnote,
                 color = colors.textSecondary, modifier = Modifier.padding(horizontal = ForgeMetrics.space4))
        }
        // Light or dark has its one place there too.
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            HubRow(ForgeSettingsPage.Appearance.icon, MenuTopic.neutral.symbol(), androidx.compose.ui.res.stringResource(ForgeSettingsPage.Appearance.titleRes),
                   StudioText.t("Light or dark, colours, background and cards"), onClick = onOpenAppearance)
        }
    }
}
