package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreRepCounter
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.forge.studio.StudioMeterBar
import com.noop.widget.RepCounterWidgets
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** What the counter's page and the card in the plus sheet do; every answer is the board after it. */
private class Counter(private val context: android.content.Context, private val scope: CoroutineScope) {
    var answer by mutableStateOf<CoreAnswer?>(null)
    var failed by mutableStateOf(false)
    val page: JSONObject? get() = answer?.json?.optJSONObject("page")

    suspend fun load() { take(CoreRepCounter.board(context, planDemo(context, "demo_counter"))) }
    fun tap(row: JSONObject) = change { CoreRepCounter.tap(context, row.optString("id"), row.optInt("amount"), UUID.randomUUID().toString()) }
    fun undo(id: String) = change { CoreRepCounter.undo(context, id) }
    fun set(row: JSONObject, amount: Int? = null, target: Int? = null, first: Boolean = false) =
        change { CoreRepCounter.change(context, row.optString("id"), amount, target, first) }

    private fun change(write: suspend () -> CoreAnswer) {
        // The sheet it stands on may close right after the tap: the tap still counts, and the widget hears of it.
        scope.launch {
            withContext(NonCancellable) {
                val next = write()
                failed = !next.ok
                take(next)
                RepCounterWidgets.refreshSoon(context)
            }
        }
    }

    private fun take(next: CoreAnswer) { if (next.ok || answer?.ok != true) answer = next }
}

@Composable
private fun rememberCounter(): Counter {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    return remember { Counter(context, scope) }
}

/**
 * The quick counter (iOS `ForgeRepCounterPage`): the movement that stands first large, the others as rows, each with one tap.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeRepCounterPage(@Suppress("UNUSED_PARAMETER") viewModel: AppViewModel, onBack: () -> Unit, @Suppress("UNUSED_PARAMETER") onOpen: (MoreDest) -> Unit) {
    val counter = rememberCounter()
    val key = rememberDataKey("strength")
    var again by remember { mutableIntStateOf(0) }
    var editing by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(key, again) { counter.load() }
    ForgePlainPage(MoreDest.RepCounter.pageTitle(), onBack) {
        val words = counter.answer?.json
        val rows = counter.page?.optJSONArray("rows").objects()
        if (words == null || rows.isEmpty()) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (counter.answer == null) ForgeShown.Loading(5) else ForgeShown.Failed { counter.answer = null; again++ })
            }
            return@ForgePlainPage
        }
        val toggle: (String) -> Unit = { id -> editing = if (editing == id) null else id }
        // The page's blocks stand in the core for both phones (`RepCounterPageBlock`): no else here, so that none is left out.
        RepCounterPageBlock.entries.forEach { block ->
            when (block) {
                RepCounterPageBlock.First -> {
                    Hero(rows.first(), words, counter, editing == rows.first().optString("id"), toggle)
                }
                RepCounterPageBlock.Undo -> {
                    // Its place stays when there is nothing to undo, so the rows below never move between two taps.
                    Box(Modifier.heightIn(min = 48.dp), contentAlignment = Alignment.CenterStart) { UndoLine(counter) }
                }
                RepCounterPageBlock.Others -> {
                    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                        Column {
                            rows.drop(1).forEachIndexed { i, row ->
                                if (i > 0) RecordHairline()
                                CounterRow(row, words, counter, editing == row.optString("id"), toggle)
                            }
                        }
                    }
                }
                RepCounterPageBlock.Note -> {
                    Text(words.optString("note"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                }
            }
        }
    }
}

private fun JSONObject.target(): Int? = if (isNull("target")) null else optInt("target")
private fun JSONArray?.ints(): List<Int> = if (this == null) emptyList() else (0 until length()).map { optInt(it) }

/** The day's count large, the last seven days, and one large button. */
@Composable
private fun Hero(row: JSONObject, words: JSONObject, counter: Counter, editing: Boolean, onEdit: (String) -> Unit) {
    val colors = Forge.colors
    val view = LocalView.current
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Row {
                Column(Modifier.weight(1f)) {
                    Text(row.optString("name"), style = Forge.type.title2, color = colors.text)
                    Row(Modifier.clearAndSetSemantics { contentDescription = row.optString("line") }, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(row.optInt("total").toString(), Modifier.alignByBaseline(), style = numberStyle(Forge.type.heroNumber, 64, FontWeight.Medium), color = colors.text, maxLines = 1)
                        row.target()?.let { Text("/ " + it, Modifier.alignByBaseline(), style = Forge.type.title2.copy(fontWeight = FontWeight.Medium), color = colors.textSecondary) }
                    }
                }
                EditButton(row, words, editing, onEdit)
            }
            if (!row.isNull("share")) StudioMeterBar(row.optDouble("share"), if (row.optBoolean("met")) forgePositive() else colors.trainingAccent)
            val notes = row.optJSONArray("notes").strings()
            if (notes.isNotEmpty()) Text(notes.joinToString(" · "), style = Forge.type.caption, color = colors.textSecondary)
            val week = row.optJSONArray("week").ints()
            // Always there: when it appeared with the first tap, the button moved away from under the thumb.
            if (week.isNotEmpty()) Week(week, row.target())
            Box(Modifier.fillMaxWidth().heightIn(min = 60.dp).clip(CircleShape).background(colors.trainingFill)
                    .clickable(role = Role.Button) { ForgeHaptic.COMMIT.play(view); counter.tap(row) }
                    .clearAndSetSemantics { contentDescription = row.optString("spoken") }, contentAlignment = Alignment.Center) {
                Text("+" + row.optInt("amount"), style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = colors.onTrainingAccent)
            }
            if (editing) Settings(row, words, counter, first = true)
        }
    }
}

/** Seven bars, today last; a line where the target is. */
@Composable
private fun Week(week: List<Int>, target: Int?) {
    val colors = Forge.colors
    val top = maxOf(week.max(), target ?: 1, 1).toFloat()
    Box(Modifier.fillMaxWidth().height(57.dp).clearAndSetSemantics {}, contentAlignment = Alignment.BottomStart) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Bottom) {
            week.forEachIndexed { i, reps ->
                Box(Modifier.weight(1f).height((56.dp * (reps / top)).coerceAtLeast(3.dp))
                        .background(colors.trainingAccent.copy(alpha = if (i == week.lastIndex) 1f else 0.45f), RoundedCornerShape(4.dp)))  // theme-ok: the rounding of a chart bar
            }
        }
        if (target != null) Box(Modifier.fillMaxWidth().padding(bottom = 56.dp * (target / top)).height(1.dp).background(colors.textSecondary.copy(alpha = 0.6f)))
    }
}

@Composable
private fun CounterRow(row: JSONObject, words: JSONObject, counter: Counter, editing: Boolean, onEdit: (String) -> Unit) {
    Column(Modifier.fillMaxWidth().padding(start = 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NameAndLine(row, (listOf(row.optString("line")) + row.optJSONArray("notes").strings()).joinToString(" · "), Modifier.weight(1f))
            EditButton(row, words, editing, onEdit)
            TapButton(row, counter)
        }
        if (editing) Settings(row, words, counter, first = false)
    }
}

@Composable
private fun NameAndLine(row: JSONObject, line: String, modifier: Modifier) {
    Column(modifier.semantics(mergeDescendants = true) {}) {
        Text(row.optString("name"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        Text(line, style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun TapButton(row: JSONObject, counter: Counter) {
    val view = LocalView.current
    Box(Modifier.heightIn(min = 48.dp).widthIn(min = 60.dp).clip(CircleShape).background(Forge.colors.inset)
            .clickable(role = Role.Button) { ForgeHaptic.COMMIT.play(view); counter.tap(row) }
            .clearAndSetSemantics { contentDescription = row.optString("spoken") }.padding(horizontal = 12.dp), contentAlignment = Alignment.Center) {
        Text("+" + row.optInt("amount"), style = Forge.type.body.copy(fontWeight = FontWeight.Bold), color = Forge.colors.text)
    }
}

@Composable
private fun EditButton(row: JSONObject, words: JSONObject, open: Boolean, onEdit: (String) -> Unit) {
    val state = StudioText.t(if (open) "Expanded" else "Collapsed")
    val label = row.optString("name") + ": " + words.optString("target")
    Box(Modifier.size(48.dp).clip(CircleShape).clickable(role = Role.Button) { onEdit(row.optString("id")) }
            .semantics { contentDescription = label; stateDescription = state }, contentAlignment = Alignment.Center) {
        Icon(Icons.Rounded.Tune, null, tint = if (open) Forge.colors.trainingAccent else Forge.colors.textSecondary, modifier = Modifier.size(22.dp))
    }
}

/** How much a tap adds, the day's target, and whether this movement stands first. */
@Composable
private fun Settings(row: JSONObject, words: JSONObject, counter: Counter, first: Boolean) {
    val none = words.optString("noTarget")
    Column {
        Choice(words.optString("perTap"), options(words.optJSONArray("amounts").ints(), row.optInt("amount")), row.optInt("amount"), { it.toString() }) { counter.set(row, amount = it) }
        Choice(words.optString("target"), options(words.optJSONArray("targets").ints(), row.target() ?: 0), row.target() ?: 0, { if (it == 0) none else it.toString() }) { counter.set(row, target = it) }
        if (!first) ForgeTextAction(words.optString("first"), Forge.colors.trainingAccent) { counter.set(row, first = true) }
    }
}

/** A value from elsewhere stays selectable. */
private fun options(all: List<Int>, now: Int): List<Int> = if (now in all) all else (all + now).sorted()

@Composable
private fun Choice(title: String, all: List<Int>, now: Int, text: (Int) -> String, onPick: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { open = true }, verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
        Box {
            Text(text(now), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            DropdownMenu(open, onDismissRequest = { open = false }) {
                all.forEach { n -> DropdownMenuItem(text = { Text(text(n)) }, onClick = { open = false; if (n != now) onPick(n) }) }
            }
        }
    }
}

@Composable
private fun UndoLine(counter: Counter) {
    val undo = counter.page?.optJSONObject("undo")
    if (counter.failed) Text(StudioText.t("Not saved. Try again."), style = Forge.type.caption, color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
    else if (undo != null) Row(Modifier.heightIn(min = 48.dp).clickable(role = Role.Button) { counter.undo(undo.optString("id")) },
                               verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(Icons.AutoMirrored.Rounded.Undo, null, tint = Forge.colors.text, modifier = Modifier.size(18.dp))
        Text(undo.str("text").orEmpty(), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = Forge.colors.text)
    }
}

/** In the plus sheet, for somebody who counts: the movements in use, each one tap, and the undo (iOS `ForgeRepCounterCard`). */
@Composable
internal fun ForgeRepCounterCard() {
    val counter = rememberCounter()
    LaunchedEffect(Unit) { counter.load() }
    ForgeCard(Modifier.fillMaxWidth().heightIn(min = 72.dp), contentPadding = 12.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            counter.page?.optJSONArray("rows").objects().filter { it.optBoolean("used") }.take(3).forEach { row ->
                Row(Modifier.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                    NameAndLine(row, row.optString("line"), Modifier.weight(1f))
                    TapButton(row, counter)
                }
            }
            UndoLine(counter)
        }
    }
}
