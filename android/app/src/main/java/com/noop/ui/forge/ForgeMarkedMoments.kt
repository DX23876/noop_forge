package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import com.noop.analytics.ClockFormat
import com.noop.core.CoreMoments
import com.noop.core.CoreShadow
import com.noop.core.StudioText
import com.noop.ui.ClockPrefs
import com.noop.ui.NoopCard
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** What the open screens share about marked moments (iOS `MarkedMomentsModel`): the ones waiting on an undo bar. */
internal object MarkedMomentsUi {
    val hidden = MutableStateFlow<Set<Long>>(emptySet())

    /** Hides a moment at once and deletes it when the undo bar goes (decision 7). */
    fun delete(context: Context, ts: Long, undo: ForgeUndoState) {
        val app = context.applicationContext
        hidden.update { it + ts }
        undo.offer(StudioText.t("Deleted: marked moment"), failure = StudioText.t("Not deleted. It is still there."),
                   undo = { hidden.update { it - ts } },
                   commit = { withContext(Dispatchers.IO) { CoreMoments.delete(app, ts) } })
    }
}

/** A marked moment opened: when it was, the pulse then, a short note and Delete (iOS `MarkedMomentSheet`). */
@Composable
internal fun MarkedMomentDialog(moment: CoreMoments.Line, undo: ForgeUndoState, onClose: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var note by remember(moment.ts) { mutableStateOf(moment.note.orEmpty()) }
    var notSaved by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(StudioText.t("Marked moment")) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Text(listOfNotNull(momentTime(context, moment.ts, day = true), moment.pulse?.let { StudioText.t("%lld bpm", it) }).joinToString(" · "),
                     style = Forge.type.subhead, color = Forge.colors.textSecondary)
                OutlinedTextField(note, { note = it }, label = { Text(StudioText.t("What was it?")) }, maxLines = 4,
                                  modifier = Modifier.fillMaxWidth())
                if (notSaved) Text(StudioText.t("Not saved. Try again."), style = Forge.type.footnote,
                                   color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
                TextButton(onClick = { MarkedMomentsUi.delete(context, moment.ts, undo); onClose() }) {
                    Text(StudioText.t("Delete"), color = ForgeTokens.Color.systemRed.resolve())
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                scope.launch {
                    notSaved = !withContext(Dispatchers.IO) { CoreMoments.setNote(context, moment.ts, note) }
                    if (!notSaved) onClose()
                }
            }) { Text(StudioText.t("Save")) }
        },
        dismissButton = { TextButton(onClick = onClose) { Text(StudioText.t("Cancel")) } },
    )
}

/** Marked moments as rows: the time, the note and the pulse then. A tap opens one (iOS `MarkedMomentRows`). */
@Composable
internal fun MarkedMomentRows(moments: List<CoreMoments.Line>, undo: ForgeUndoState, namesDay: Boolean = false) {
    val context = LocalContext.current
    var opened by remember { mutableStateOf<CoreMoments.Line?>(null) }
    Column(Modifier.fillMaxWidth()) {
        moments.forEach { moment ->
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { opened = moment },
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                Text(momentTime(context, moment.ts, day = namesDay), style = Forge.type.captionNumber, color = Forge.colors.textSecondary)
                Text(moment.note ?: StudioText.t("Add a note"), style = Forge.type.subhead, maxLines = 2,
                     color = if (moment.note == null) Forge.colors.textTertiary else Forge.colors.text, modifier = Modifier.weight(1f))
                moment.pulse?.let { Text(StudioText.t("%lld bpm", it), style = Forge.type.captionNumber, color = Forge.colors.textSecondary) }
            }
        }
    }
    opened?.let { MarkedMomentDialog(it, undo) { opened = null } }
}

/** The moments from [from] to [to] without the ones on an undo bar, read again whenever the core has new data. */
@Composable
internal fun rememberMarkedMoments(from: Long, to: Long, limit: Int = 100): List<CoreMoments.Line> {
    val context = LocalContext.current
    val revision by CoreShadow.dataRevision.collectAsState()
    val hidden by MarkedMomentsUi.hidden.collectAsState()
    var read by remember(from, to) { mutableStateOf<List<CoreMoments.Line>>(emptyList()) }
    LaunchedEffect(from, to, limit, revision) {
        read = withContext(Dispatchers.IO) { CoreMoments.lines(context, from, to, limit) }
    }
    return read.filter { it.ts !in hidden }
}

/** The full day's list of its marked moments with its own undo bar; absent on a day without one. */
@Composable
internal fun MarkedMomentsCard(moments: List<CoreMoments.Line>) {
    val undo = rememberForgeUndoState()
    if (moments.isNotEmpty()) NoopCard {
        Column {
            Text(StudioText.t("Marked moments"), style = Forge.type.headline, color = Forge.colors.text)
            MarkedMomentRows(moments, undo)
        }
    }
    ForgeUndoBarHost(undo)
}

/** The latest moments under the double tap's setting, on any day (iOS `RecentMarkedMoments`). */
@Composable
internal fun RecentMarkedMoments() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val undo = rememberForgeUndoState()
    // No end: a mark made while the page is open belongs to the list.
    val moments = rememberMarkedMoments(0, Int.MAX_VALUE.toLong(), limit = 10)
    var askingToClear by remember { mutableStateOf(false) }
    if (moments.isNotEmpty()) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("Recent moments"), style = Forge.type.footnote, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
            TextButton(onClick = { askingToClear = true }) { Text(StudioText.t("Clear"), color = Forge.colors.accent) }
        }
        MarkedMomentRows(moments.take(5), undo, namesDay = true)
    }
    ForgeUndoBarHost(undo)
    if (askingToClear) AlertDialog(
        onDismissRequest = { askingToClear = false },
        title = { Text(StudioText.t("Delete all marked moments?")) },
        text = { Text(StudioText.t("Their notes go with them. They also leave the timeline and the full day.")) },
        confirmButton = {
            TextButton(onClick = {
                askingToClear = false
                scope.launch { withContext(Dispatchers.IO) { CoreMoments.deleteAll(context) } }
            }) { Text(StudioText.t("Delete all"), color = ForgeTokens.Color.systemRed.resolve()) }
        },
        dismissButton = { TextButton(onClick = { askingToClear = false }) { Text(StudioText.t("Cancel")) } },
    )
}

private fun momentTime(context: Context, ts: Long, day: Boolean): String {
    val clock = ClockFormat.hourMinutePattern(ClockPrefs.uses24Hour(context))
    return Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern(if (day) "EEE d MMM · $clock" else clock, Locale.getDefault()))
}
