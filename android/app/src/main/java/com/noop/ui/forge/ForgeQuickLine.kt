package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.EditNote
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.BuildConfig
import com.noop.NoopApplication
import com.noop.analytics.HydrationStore
import com.noop.core.CoreFasting
import com.noop.core.CoreFood
import com.noop.core.CoreInput
import com.noop.core.CoreShadow
import com.noop.core.CoreStudio.str
import com.noop.core.CoreWeight
import com.noop.data.WorkoutRow
import com.noop.ingest.FoodHealthConnect
import com.noop.notif.BodyMeasurementReminder
import com.noop.ui.AppViewModel
import com.noop.ui.CoachHandoff
import com.noop.ui.WorkoutEditing
import com.noop.widget.QuickLogWidgets
import java.time.Instant
import java.util.UUID
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** One thing read from the line: the core's [item], given back as it came, and the [card] it draws. [id] is also the token of its save. */
private data class QuickLineEntry(val item: JSONObject, val card: JSONObject, val id: String = UUID.randomUUID().toString(), val busy: Boolean = false,
                                  val failed: Boolean = false, val stored: Boolean = false, val undo: QuickLineUndo? = null,
                                  val refusal: String? = null, val swapped: Boolean = false) {
    val question: JSONObject? get() = card.optJSONObject("question")
    val ready: Boolean get() = card.str("route") != null && question == null && card.str("refusal") == null
    val at: Long? get() = if (card.isNull("at") || !card.has("at")) null else card.optLong("at")
}

/** One tap for a common thing: what the chip says and the [line] it logs, in the reader's English. */
internal data class QuickLineShortcut(val title: String, val line: String)

/** How one stored card is taken back. */
private sealed interface QuickLineUndo {
    data class Core(val receipt: JSONObject) : QuickLineUndo
    data class Caffeine(val id: String) : QuickLineUndo
    data class Water(val id: String, val day: String) : QuickLineUndo
    data class Weight(val id: String) : QuickLineUndo
    data class Food(val ids: List<String>) : QuickLineUndo
    data class Workout(val row: WorkoutRow) : QuickLineUndo
}

private sealed interface QuickLineOutcome {
    data class Stored(val undo: QuickLineUndo?) : QuickLineOutcome
    data class Refused(val why: String) : QuickLineOutcome
    data object Failed : QuickLineOutcome
}

/**
 * "Type anything" on top of the plus (round B), as on the iPhone (`ForgeQuickLineField`): one line, one card for each thing read from
 * it, each with its own yes. Nothing is stored by typing. The reading, the questions and every word are the core's
 * (`QuickLineSheet`); this hands each kind to the function that stores it on this phone.
 *
 * Analysis migration required: no. Presentation only.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ForgeQuickLineField(viewModel: AppViewModel, coachOn: Boolean, at: Long? = null, shortcuts: List<QuickLineShortcut> = emptyList(),
                                 onPick: (ForgeLogChoice) -> Unit) {
    val context = LocalContext.current
    val app = context.applicationContext
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    var words by remember { mutableStateOf(JSONObject()) }
    var text by remember { mutableStateOf("") }
    var reading by remember { mutableStateOf(false) }
    var nothing by remember { mutableStateOf(false) }
    var leftover by remember { mutableStateOf(emptyList<String>()) }
    val entries = remember { mutableStateListOf<QuickLineEntry>() }
    fun change(id: String, to: (QuickLineEntry) -> QuickLineEntry) { val i = entries.indexOfFirst { it.id == id }; if (i >= 0) entries[i] = to(entries[i]) }
    // What was logged keeps its line, so its undo does not go with the next thing that is typed.
    fun clear() { entries.removeAll { !it.stored }; leftover = emptyList(); nothing = false }
    suspend fun read(line: String, language: String? = null) {
        clear()
        if (line.isBlank()) return
        reading = true
        val json = CoreInput.cards(app, line, at, language).json
        reading = false
        if (json == null) return
        val cards = json.optJSONArray("cards").jsonItems()
        json.optJSONArray("items").jsonItems().forEachIndexed { i, item -> cards.getOrNull(i)?.let { entries.add(QuickLineEntry(item, it)) } }
        leftover = json.optJSONArray("leftover")?.let { a -> List(a.length()) { a.optString(it) } }.orEmpty()
        nothing = cards.isEmpty() && leftover.isEmpty()
    }
    fun save(id: String) {
        val entry = entries.firstOrNull { it.id == id } ?: return
        if (entry.busy || !entry.ready) return
        change(id) { it.copy(busy = true, failed = false, refusal = null) }
        scope.launch {
            val outcome = withContext(Dispatchers.IO) { store(app, viewModel, entry, words.optString("endsLater")) }
            change(id) {
                when (outcome) {
                    is QuickLineOutcome.Stored -> it.copy(busy = false, stored = true, undo = outcome.undo)
                    is QuickLineOutcome.Refused -> it.copy(busy = false, refusal = outcome.why)
                    QuickLineOutcome.Failed -> it.copy(busy = false, failed = true)
                }
            }
            QuickLogWidgets.refreshSoon(app)
        }
    }
    fun fill(id: String, field: String, value: String, then: () -> Unit = {}) {
        val entry = entries.firstOrNull { it.id == id } ?: return
        scope.launch {
            val json = CoreInput.fill(app, entry.item, field, value).json ?: return@launch
            val item = json.optJSONObject("item")
            val card = json.optJSONObject("card")
            if (item == null || card == null) { change(id) { it.copy(refusal = json.str("refusal")) }; return@launch }
            // What only the store knew still stands.
            if (card.str("refusal") == null) entry.card.str("refusal")?.let { card.put("refusal", it) }
            change(id) { it.copy(item = item, card = card, refusal = null, failed = false, swapped = it.swapped || field == "other" || field == "food") }
            then()
        }
    }
    fun undo(entry: QuickLineEntry) {
        val undo = entry.undo ?: return
        scope.launch {
            val done = withContext(Dispatchers.IO) { takeBack(app, viewModel, undo) }
            // Open again as it was before the yes, with a token of its own: the old one has been used.
            change(entry.id) { if (done) QuickLineEntry(it.item, it.card) else it.copy(refusal = words.optString("changed")) }
            QuickLogWidgets.refreshSoon(app)
        }
    }
    fun open(page: String?) {
        when (page) {
            "medication" -> onPick(ForgeLogChoice.Medication)
            "sleep" -> onPick(ForgeLogChoice.Sleep)
            "food" -> onPick(ForgeLogChoice.Food)
        }
    }
    LaunchedEffect(Unit) {
        // The words come with every answer; an empty line brings them alone.
        CoreInput.cards(app, "").json?.optJSONObject("words")?.let { words = it }
        if (BuildConfig.ENABLE_DEMO) demoLine(context)?.let { text = it; read(it) }
    }

    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        Row(Modifier.fillMaxWidth().background(forgeCardSurface(), RoundedCornerShape(ForgeMetrics.groupedRadius)).heightIn(min = 52.dp)
                .padding(start = ForgeMetrics.space3),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Icon(Icons.Rounded.EditNote, contentDescription = null, tint = Forge.colors.textSecondary, modifier = Modifier.size(22.dp))
            val go = { focus.clearFocus(); val line = text; scope.launch { read(line) }; Unit }
            BasicTextField(text, { text = it }, Modifier.weight(1f).semantics { contentDescription = words.optString("ask") }, singleLine = true,
                textStyle = Forge.type.body.copy(color = Forge.colors.text), cursorBrush = SolidColor(Forge.colors.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done), keyboardActions = KeyboardActions(onDone = { go() }),
                decorationBox = { field ->
                    Box(contentAlignment = Alignment.CenterStart) {
                        if (text.isEmpty()) Text(words.optString("ask"), style = Forge.type.body, color = Forge.colors.textSecondary, maxLines = 1)
                        field()
                    }
                })
            if (text.isNotEmpty()) {
                Box(Modifier.size(48.dp).clickable(role = Role.Button) { text = ""; clear() }, contentAlignment = Alignment.Center) {
                    Icon(Icons.Rounded.Cancel, contentDescription = words.optString("clear"), tint = Forge.colors.textSecondary, modifier = Modifier.size(20.dp))
                }
                ForgeTextAction(words.optString("read"), onClick = go)
                Box(Modifier.size(ForgeMetrics.space2))
            }
        }
        if (shortcuts.isNotEmpty()) FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            shortcuts.forEach { shortcut ->
                PrivateChip(shortcut.title, false) {
                    // Read like typed words, with the yes said for the wearer; its undo stands under it.
                    if (!reading) scope.launch { read(shortcut.line, "en"); entries.toList().filter { it.ready && !it.stored }.forEach { save(it.id) } }
                }
            }
        }
        if (reading) ForgeStateLine(ForgeShown.Loading(2))
        entries.toList().forEach { entry ->
            androidx.compose.runtime.key(entry.id) {
                if (entry.stored) StoredLine(entry, words) { undo(entry) }
                else QuickLineCard(entry, words, onFill = { field, value, then -> fill(entry.id, field, value, then) }, onLog = { save(entry.id) },
                                   onLeaveOut = { entries.removeAll { it.id == entry.id } }, onOpen = { open(entry.card.str("opens")) })
            }
        }
        if (leftover.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(words.optString("notUnderstood"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                Text(leftover.joinToString(", "), style = Forge.type.body, color = Forge.colors.text)
                if (coachOn) ForgeTextAction(words.optString("askCoach")) {
                    // Only these words, and only on this tap.
                    CoachHandoff.pendingPrompt = leftover.joinToString(", ")
                    onPick(ForgeLogChoice.CoachWrite)
                }
            }
        }
        if (nothing) ForgeQuietText(words.optString("nothing"))
    }
}

/** What stands under a card once it is logged: what it was, and the way back. */
@Composable
private fun StoredLine(entry: QuickLineEntry, words: JSONObject, onUndo: () -> Unit) {
    Column {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = ForgeTokens.StrandPalette.statusPositive.resolve(), modifier = Modifier.size(18.dp))
            val what = listOf(words.optString("logged"), entry.card.optString("title"), entry.card.optString("value")).filter { it.isNotEmpty() }.joinToString(" · ")
            Text(if (entry.undo == null) words.optString("already") else what,
                 Modifier.weight(1f), style = Forge.type.footnote, color = Forge.colors.text)
            if (entry.undo != null) ForgeTextAction(words.optString("undo"), onClick = onUndo)
        }
        entry.refusal?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
    }
}

@Composable
private fun QuickLineCard(entry: QuickLineEntry, words: JSONObject, onFill: (String, String, () -> Unit) -> Unit, onLog: () -> Unit, onLeaveOut: () -> Unit,
                          onOpen: () -> Unit) {
    val context = LocalContext.current
    val card = entry.card
    val leave = words.optString("leaveOut")
    val area = PrivateArea.entries.firstOrNull { it.name == card.str("area") }
    val check = rememberPhoneCheck { if (it && area != null) PrivateLock.open(area) }
    if (area != null && !PrivateLock.isOpen(context, area)) {
        ForgeReadCard(words.optString("privateEntry"), "•••", yes = words.optString("openPrivate"), no = leave,
                      onYes = { if (!check() && !PrivateLock.hasCode(context)) PrivateLock.open(area) }, onNo = onLeaveOut)
        return
    }
    val page = card.str("opens")?.let { words.optJSONObject("pages")?.str(it) }
    val from = card.str("from")?.ifEmpty { null }
    card.str("refusal")?.let { why ->
        ForgeReadCard(card.optString("title"), card.optString("value"), from, refusal = why, yes = page ?: leave, no = leave.takeIf { page != null },
                      onYes = { if (page == null) onLeaveOut() else onOpen() }, onNo = onLeaveOut)
        return
    }
    var typed by remember { mutableStateOf("") }
    val question = entry.question
    ForgeReadCard(card.optString("title"), card.optString("value"), from, doubt = card.str("doubt"),
                  refusal = if (entry.failed) words.optString("failed") else entry.refusal, yes = words.optString("log"), no = leave,
                  enabled = !entry.busy && (question == null || question.optBoolean("number")),
                  // With an open question the yes takes what was typed first, so it stays one tap.
                  onYes = { if (question == null) onLog() else onFill(question.optString("field"), typed) { typed = ""; onLog() } }, onNo = onLeaveOut) {
        question?.let { Asked(it, typed, { typed = it }, page, onOpen) { value -> onFill(question.optString("field"), value) {} } }
        val others = card.optJSONArray("others").jsonItems()
        if (others.isNotEmpty()) Box {
            var open by remember { mutableStateOf(false) }
            ForgeTextAction(words.optString("other")) { open = true }
            DropdownMenu(open, onDismissRequest = { open = false }) {
                others.forEach { food -> DropdownMenuItem(text = { Text(food.optString("title")) }, onClick = { open = false; onFill("other", food.optString("id")) {} }) }
            }
        }
        val at = entry.at
        if (at != null) PrivateMoment(words.optString("when"), at) { onFill("time", it.toString()) {} }
        else if (card.optString("day") != com.noop.ui.journalToday()) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(words.optString("when"), style = Forge.type.subhead, color = Forge.colors.textSecondary)
            Text(PrivateFormat.day(context, java.time.LocalDate.parse(card.optString("day")).atTime(12, 0).atZone(java.time.ZoneId.systemDefault()).toEpochSecond()),
                 style = Forge.type.subhead, color = Forge.colors.text)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ColumnScope.Asked(question: JSONObject, typed: String, onType: (String) -> Unit, page: String?, onOpen: () -> Unit, onChoose: (String) -> Unit) {
    val asked = question.optString("text")
    Text(asked, style = Forge.type.body, color = Forge.colors.text)
    val options = question.optJSONArray("options").jsonItems()
    if (options.isNotEmpty()) FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        options.forEach { option -> PrivateChip(option.optString("title"), false) { onChoose(option.optString("id")) } }
    }
    if (question.optBoolean("number")) Row(
        Modifier.fillMaxWidth().background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.tileRadius)).heightIn(min = 48.dp).padding(horizontal = ForgeMetrics.space3),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        BasicTextField(typed, { value -> if (value.length <= 7 && value.all { it.isDigit() || it == '.' || it == ',' }) onType(value) },
            Modifier.weight(1f).semantics { contentDescription = asked }, singleLine = true, textStyle = Forge.type.bodyNumber.copy(color = Forge.colors.text),
            cursorBrush = SolidColor(Forge.colors.accent), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done))
        question.str("unit")?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
    }
    if (page != null) ForgeTextAction(page, onClick = onOpen)
}

/** One yes, handed to what stores that kind here. Off the main thread. */
private suspend fun store(app: Context, viewModel: AppViewModel, entry: QuickLineEntry, endsLater: String): QuickLineOutcome {
    val said = entry.item.optJSONObject("entry") ?: return QuickLineOutcome.Failed
    val at = entry.at ?: (System.currentTimeMillis() / 1000)
    when (entry.card.str("route")) {
        "water" -> {
            // The day's list of single drinks is the app's (iOS `Repository.storeHydration`); the day page and the water page read it.
            val ml = said.number("amount")?.roundToInt() ?: return QuickLineOutcome.Failed
            return try {
                HydrationStore.log(app, viewModel.repo, ml, at, entry.id)
                CoreShadow.noteDataChanged()
                QuickLineOutcome.Stored(QuickLineUndo.Water(entry.id, HydrationStore.dayKey(at)))
            } catch (_: java.io.IOException) { QuickLineOutcome.Failed }
        }
        "weight" -> {
            val kg = said.number("amount") ?: return QuickLineOutcome.Failed
            val id = CoreWeight.logWeighIn(app, kg, Instant.ofEpochSecond(at), null) ?: return QuickLineOutcome.Failed
            BodyMeasurementReminder.refresh(app)
            return QuickLineOutcome.Stored(QuickLineUndo.Weight(id))
        }
        "food" -> {
            val line = entry.item.optJSONObject("line") ?: return QuickLineOutcome.Failed
            val food = line.optJSONObject("item")?.let(CoreFood::item) ?: return QuickLineOutcome.Failed
            val logged = CoreFood.logCart(listOf(CoreFood.CartLine(food, line.optDouble("grams"), line.str("portionLabel"))), at, null).entries
            if (logged.isEmpty()) return QuickLineOutcome.Failed
            if (entry.swapped) CoreFood.choose(line.optString("word"), food.id, "meal")
            FoodHealthConnect.wrote(app, logged)
            CoreShadow.noteDataChanged()
            return QuickLineOutcome.Stored(QuickLineUndo.Food(logged.map { it.id }))
        }
        "quickFood" -> {
            val kcal = said.number("kcal") ?: return QuickLineOutcome.Failed
            val logged = CoreFood.quick(said.str("name") ?: said.optString("text"), kcal, null, null, null, at, null)
            if (logged.isEmpty()) return QuickLineOutcome.Failed
            FoodHealthConnect.wrote(app, logged)
            CoreShadow.noteDataChanged()
            return QuickLineOutcome.Stored(QuickLineUndo.Food(logged.map { it.id }))
        }
        "workout" -> {
            val minutes = said.number("minutes") ?: return QuickLineOutcome.Failed
            val sport = said.str("id") ?: said.str("name") ?: return QuickLineOutcome.Failed
            val row = WorkoutEditing.buildManualRow("my-whoop", at, minutes.roundToInt(), sport, null, null, distanceM = said.number("km")?.times(1_000))
                ?: return QuickLineOutcome.Refused(endsLater)
            viewModel.saveManualWorkout(row)
            return QuickLineOutcome.Stored(QuickLineUndo.Workout(row))
        }
    }
    // Blood pressure and pulse belong to the health records, which are kept under one id here; body measures follow the strap in use.
    val deviceId = if (said.str("kind") == "bodyMeasure") (app as NoopApplication).activeDeviceId else com.noop.ui.LAB_STRAP_DEVICE_ID
    val answer = CoreInput.save(app, entry.item, entry.id, deviceId).json ?: return QuickLineOutcome.Failed
    answer.str("refusal")?.let { return QuickLineOutcome.Refused(it) }
    val receipt = answer.optJSONObject("receipt") ?: return QuickLineOutcome.Failed
    if (receipt.optBoolean("already")) return QuickLineOutcome.Stored(null)
    changed(app, receipt)
    if (entry.card.str("route") == "caffeine") {
        // The caffeine curve keeps its own list, under the same id the journal has.
        val mg = receipt.optJSONObject("change")?.optJSONArray("addedEvents")?.optJSONObject(0)?.number("amount")
        com.noop.ui.addCaffeineIntake(app, at, mg?.toString(), id = entry.id)
        return QuickLineOutcome.Stored(QuickLineUndo.Caffeine(entry.id))
    }
    return QuickLineOutcome.Stored(QuickLineUndo.Core(receipt))
}

private suspend fun takeBack(app: Context, viewModel: AppViewModel, undo: QuickLineUndo): Boolean = when (undo) {
    is QuickLineUndo.Water -> try {
        HydrationStore.delete(app, viewModel.repo, undo.id, undo.day)
        CoreShadow.noteDataChanged()
        true
    } catch (_: java.io.IOException) { false }
    is QuickLineUndo.Caffeine -> { com.noop.ui.removeCaffeineIntake(app, undo.id); true }
    is QuickLineUndo.Weight -> CoreWeight.deleteWeight(app, undo.id).also { if (it) BodyMeasurementReminder.refresh(app) }
    is QuickLineUndo.Food -> CoreFood.delete(undo.ids).let { gone -> FoodHealthConnect.removed(app, gone); CoreShadow.noteDataChanged(); gone.isNotEmpty() }
    is QuickLineUndo.Workout -> viewModel.deleteWorkoutsNow(listOf(undo.row))
    is QuickLineUndo.Core -> CoreInput.undo(app, undo.receipt).also { if (it) changed(app, undo.receipt) }
}

/** What follows a change of the core's store here: the water ring, the running fast's notification, the pages. */
private fun changed(app: Context, receipt: JSONObject) {
    if (!receipt.isNull("water") && receipt.has("water")) HydrationStore.mutationSeq.value += 1
    if (receipt.str("started") != null || receipt.optJSONObject("stopped") != null) FastingNotification.follow(app, CoreFasting.state(app)?.running)
    CoreShadow.noteDataChanged()
}

/** The intent extra `demo_line` types a line for the photo tools (iOS `--demo-line`). */
private fun demoLine(context: Context): String? {
    var c: Context = context
    while (c is android.content.ContextWrapper && c !is android.app.Activity) c = c.baseContext
    return (c as? android.app.Activity)?.intent?.getStringExtra("demo_line")
}
