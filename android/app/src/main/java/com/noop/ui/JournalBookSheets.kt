package com.noop.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.RemoveCircleOutline
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreJournal
import com.noop.ui.forge.TimeChip
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// The journal's sheets on Android (journal plan 2026-12-07): one entry in detail, the catalogue, an own entry, the
// tidy-up of imported wordings and the one-tap sets, as the iPhone's JournalSheets. Analysis migration required: no.

/** A sheet's frame: a title, Done, and the content scrolling under it. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun JournalSheetFrame(title: String, onDismiss: () -> Unit, content: @Composable () -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Palette.surfaceBase) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp).padding(bottom = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = NoopType.headline, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.jb_done), color = Palette.accent) }
            }
            Column(Modifier.verticalScroll(rememberScrollState()).padding(top = 8.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)) { content() }
        }
    }
}

@Composable
private fun journalFieldColors() = OutlinedTextFieldDefaults.colors(
    focusedTextColor = Palette.textPrimary, unfocusedTextColor = Palette.textPrimary,
    cursorColor = Palette.accent, focusedBorderColor = Palette.accent, unfocusedBorderColor = Color.Transparent,
    focusedContainerColor = Palette.surfaceInset, unfocusedContainerColor = Palette.surfaceInset,
    focusedLabelColor = Palette.accent, unfocusedLabelColor = Palette.textTertiary,
)

@Composable
private fun JournalField(value: String, onValue: (String) -> Unit, label: String, modifier: Modifier = Modifier,
                         number: Boolean = false, singleLine: Boolean = true) {
    OutlinedTextField(value = value, onValueChange = onValue, label = { Text(label) }, singleLine = singleLine,
        keyboardOptions = if (number) KeyboardOptions(keyboardType = KeyboardType.Decimal) else KeyboardOptions.Default,
        colors = journalFieldColors(), shape = RoundedCornerShape(12.dp), modifier = modifier.fillMaxWidth())
}

@Composable
private fun JournalSwitchRow(title: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clickable { onChange(!checked) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange,
            colors = SwitchDefaults.colors(checkedTrackColor = Palette.accent, checkedThumbColor = Palette.surfaceBase))
    }
}

@Composable
private fun JournalPrimaryButton(label: String, enabled: Boolean = true, onClick: () -> Unit) {
    Button(onClick = onClick, enabled = enabled, modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp),
        colors = ButtonDefaults.buttonColors(containerColor = Palette.accent, contentColor = Palette.surfaceBase)) { Text(label) }
}

private fun amountText(value: Double?): String = value?.let(JournalFormat::number) ?: ""
private fun parseAmount(text: String): Double? = text.replace(',', '.').trim().toDoubleOrNull()

// MARK: - Entry editor

/** One entry for the shown day: yes or no, amount, time and minutes, more intakes, and below it the entry's last eight
 *  weeks and what it went with. */
@Composable
internal fun JournalEntryEditor(state: JournalBookState, row: CoreJournal.Row, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val entry = state.entries[row.id]
    val captures = entry?.captures ?: emptyList()
    var yes by remember { mutableStateOf(row.answer ?: true) }
    var amount by remember { mutableStateOf(amountText(row.amount)) }
    var hasTime by remember { mutableStateOf(row.minuteOfDay != null) }
    var minute by remember { mutableStateOf(row.minuteOfDay ?: JournalBookState.minuteNow()) }
    var minutes by remember { mutableStateOf(row.durationMinutes ?: 0.0) }
    var history by remember { mutableStateOf<List<CoreJournal.Day>>(emptyList()) }
    LaunchedEffect(row.id) { history = state.history(row.id) }

    JournalSheetFrame(entry?.name ?: row.id, onDismiss) {
        if (state.page?.canEdit == true && entry?.isFeeling != true) {
            NoopCard(padding = 16.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        JournalChip(stringResource(R.string.jb_yes), yes) { yes = true }
                        JournalChip(stringResource(R.string.jb_no), !yes) { yes = false }
                    }
                    if (yes) {
                        if ("amount" in captures) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                JournalField(amount, { amount = it }, stringResource(R.string.jb_amount), Modifier.weight(1f), number = true)
                                entry?.unitName?.let { Text(it, style = NoopType.subhead, color = Palette.textSecondary) }
                            }
                            if (entry?.presets?.isNotEmpty() == true) {
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    entry.presets.forEach { preset ->
                                        Text(listOf(preset.name, JournalFormat.amount(preset.amount, entry.unitName)).filter { it.isNotBlank() }.joinToString(" · "),
                                            style = NoopType.footnote, color = Palette.textPrimary,
                                            modifier = Modifier.clip(RoundedCornerShape(50)).background(Palette.surfaceInset)
                                                .clickable { amount = amountText(preset.amount) }
                                                .padding(horizontal = 10.dp, vertical = 6.dp))
                                    }
                                }
                            }
                        }
                        if ("time" in captures || "amount" in captures) {
                            JournalSwitchRow(stringResource(R.string.jb_with_time), hasTime) { hasTime = it }
                            if (hasTime) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(stringResource(R.string.jb_time), style = NoopType.subhead, color = Palette.textPrimary,
                                        modifier = Modifier.weight(1f))
                                    TimeChip(minute, stringResource(R.string.jb_time)) { minute = it }
                                }
                            }
                        }
                        if ("duration" in captures) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(androidx.compose.ui.res.pluralStringResource(R.plurals.jb_minutes_long, minutes.toInt(), minutes.toInt()), style = NoopType.subhead,
                                    color = Palette.textPrimary, modifier = Modifier.weight(1f))
                                JournalChip("−", false) { minutes = (minutes - 5).coerceAtLeast(0.0) }
                                JournalChip("+", false) { minutes = (minutes + 5).coerceAtMost(600.0) }
                            }
                        }
                    }
                    val minuteOfDay = if (hasTime) minute else null
                    JournalPrimaryButton(stringResource(R.string.jb_save)) {
                        state.answer(row.id, yes, amount = if (yes) parseAmount(amount) else null, unit = entry?.unit,
                            minute = if (yes) minuteOfDay else null, duration = if (yes && minutes > 0) minutes else null,
                            origin = if (row.state == "suggested") "edited" else "new")
                        onDismiss()
                    }
                    if (yes && "amount" in captures && row.state == "answered") {
                        JournalOutlinedButton(stringResource(R.string.jb_add_another), null) {
                            state.addIntake(row.id, parseAmount(amount), entry?.unit,
                                minuteOfDay ?: if (state.day == journalToday()) JournalBookState.minuteNow() else null)
                            onDismiss()
                        }
                    }
                }
            }
        }

        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Overline(stringResource(R.string.jb_last_eight_weeks))
            NoopCard(padding = 16.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    val byDay = history.associateBy { it.day }
                    val days = (55 downTo 0).map { JournalBookState.day(it) }
                    days.chunked(7).forEach { week ->
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            week.forEach { day ->
                                val o = byDay[day]
                                val label = listOf(day, when (o?.answer) {
                                    true -> context.getString(R.string.jb_yes); false -> context.getString(R.string.jb_no); null -> "-"
                                }).joinToString(": ")
                                Box(Modifier.weight(1f).height(18.dp).clip(RoundedCornerShape(4.dp)).background(historyColor(o))
                                    .semantics { contentDescription = label })
                            }
                        }
                    }
                    val amounts = history.mapNotNull { it.amount }
                    if (amounts.isNotEmpty()) {
                        Text(stringResource(R.string.jb_average_with, JournalFormat.amount(amounts.average(), entry?.unitName)),
                            style = NoopType.footnote, color = Palette.textSecondary, modifier = Modifier.padding(top = 8.dp))
                    }
                }
            }
        }

        val rows = state.effects.filter { (it.behaviourId == row.id || it.behaviourId.startsWith(row.id + ".")) && it.shown }
        val progress = state.progress.firstOrNull { it.behaviourId == row.id }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Overline(stringResource(R.string.jb_what_it_went_with))
            NoopCard(padding = 16.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (rows.isEmpty()) {
                        Text(progress?.let { JournalEffectText.progress(context, it, entry?.name ?: row.id) }
                            ?: stringResource(R.string.jb_nothing_yet), style = NoopType.subhead, color = Palette.textSecondary)
                    }
                    rows.forEach { r ->
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(JournalEffectText.line(context, r) { journalName(state, it) }, style = NoopType.subhead,
                                color = Palette.textPrimary)
                            Text(listOf(JournalEffectText.stage(context, r), context.resources.getQuantityString(R.plurals.jb_days_count, r.nWith + r.nWithout, r.nWith + r.nWithout))
                                    .joinToString(" · "),
                                style = NoopType.footnote, color = Palette.textTertiary)
                        }
                    }
                    Text(stringResource(R.string.jb_together_not_caused), style = NoopType.footnote, color = Palette.textTertiary)
                }
            }
        }
    }
}

private fun historyColor(o: CoreJournal.Day?): Color {
    o?.scale?.let { return Palette.accent.copy(alpha = (0.2f + it * 0.15f).coerceAtMost(1f)) }
    return when (o?.answer) {
        true -> Palette.accent
        false -> Palette.accent.copy(alpha = 0.18f)
        null -> Palette.surfaceInset
    }
}

// MARK: - Catalogue

/** "What should I ask?": every entry by category, searchable, each with its switch and its options. */
@Composable
internal fun JournalCatalogSheet(state: JournalBookState, onDismiss: () -> Unit) {
    var search by remember { mutableStateOf("") }
    var showOwn by remember { mutableStateOf(false) }
    val context = LocalContext.current
    var categories by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    LaunchedEffect(Unit) { categories = withContext(Dispatchers.IO) { CoreJournal.categories(context) } }

    JournalSheetFrame(stringResource(R.string.jb_what_to_ask), onDismiss) {
        JournalField(search, { search = it }, stringResource(R.string.jb_search))
        Button(onClick = { showOwn = true },
            colors = ButtonDefaults.buttonColors(containerColor = Palette.accent, contentColor = Palette.surfaceBase)) {
            Icon(Icons.Rounded.AddCircle, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
            Text(stringResource(R.string.jb_own_entry))
        }
        val entries = (state.page?.entries ?: emptyList()).filter { !it.archived && !it.derived }
            .filter { search.isBlank() || it.name.contains(search.trim(), ignoreCase = true) }
        val order = categories.map { it.first }.ifEmpty { entries.map { it.category }.distinct() }
        order.forEach { category ->
            val rows = entries.filter { it.category == category }.sortedBy { it.sortIndex }
            if (rows.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Overline(rows[0].categoryName)
                    NoopCard(padding = 12.dp) {
                        Column {
                            rows.forEachIndexed { index, entry ->
                                if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(Palette.hairline))
                                CatalogRow(state, entry)
                            }
                        }
                    }
                }
            }
        }
    }
    if (showOwn) JournalOwnEntrySheet(state, onDismiss = { showOwn = false })
}

@Composable
private fun CatalogRow(state: JournalBookState, entry: CoreJournal.Entry) {
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(journalSymbol(entry.symbol), contentDescription = null, tint = Palette.accent, modifier = Modifier.size(20.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(entry.name, style = NoopType.subhead, color = Palette.textPrimary)
            if (entry.mostlySame) Text(stringResource(R.string.jb_mostly_same), style = NoopType.footnote, color = Palette.textTertiary)
        }
        if (!entry.isFeeling) {
            Box {
                Icon(Icons.Rounded.MoreVert, contentDescription = stringResource(R.string.jb_options), tint = Palette.textSecondary,
                    modifier = Modifier.size(24.dp).clip(RoundedCornerShape(50)).clickable { menu = true })
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(if (entry.mostlySame) R.string.jb_ask_daily else R.string.jb_move_mostly_same)) },
                        onClick = { menu = false; state.setSection(entry.id, !entry.mostlySame) })
                    DropdownMenuItem(text = { Text(stringResource(if (entry.coachPrivate) R.string.jb_share_with_coach else R.string.jb_keep_from_coach)) },
                        onClick = { menu = false; state.setCoachPrivate(entry.id, !entry.coachPrivate) })
                    if (entry.autoSources.isNotEmpty()) {
                        DropdownMenuItem(text = { Text(stringResource(if (entry.autoMissingIsNo) R.string.jb_ask_when_no_data else R.string.jb_always_recorded)) },
                            onClick = { menu = false; state.setAutoMissingIsNo(entry.id, !entry.autoMissingIsNo) })
                    }
                }
            }
            Switch(checked = entry.active, onCheckedChange = { state.setActive(entry.id, it) },
                colors = SwitchDefaults.colors(checkedTrackColor = Palette.accent, checkedThumbColor = Palette.surfaceBase))
        }
    }
}

// MARK: - Own entry

private val JOURNAL_UNITS = listOf("mg", "g", "ug", "iu", "ml", "drinks", "minutes")

/** The assistant for an own entry: name, category, what to record, when to ask. With the coach on, one sentence fills
 *  the fields. */
@Composable
internal fun JournalOwnEntrySheet(state: JournalBookState, startName: String = "", onCreated: (String) -> Unit = {},
                                  onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var coachReady by remember { mutableStateOf(false) }
    var categories by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    LaunchedEffect(Unit) {
        coachReady = withContext(Dispatchers.IO) { CoreJournal.coachReady(context) }
        categories = withContext(Dispatchers.IO) { CoreJournal.categories(context) }
    }
    var sentence by remember { mutableStateOf("") }
    var asking by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf<String?>(null) }
    var name by remember { mutableStateOf(startName) }
    var category by remember { mutableStateOf("other") }
    var amount by remember { mutableStateOf(false) }
    var time by remember { mutableStateOf(false) }
    var duration by remember { mutableStateOf(false) }
    var unit by remember { mutableStateOf("mg") }
    var evening by remember { mutableStateOf(false) }
    var mostlySame by remember { mutableStateOf(false) }

    fun suggest() {
        asking = true
        scope.launch {
            val result = withContext(Dispatchers.IO) { CoreJournal.coachAssistant(context, sentence.trim()) }
            val own = result?.first
            val catalogue = result?.second
            when {
                own != null -> {
                    name = own.name; category = own.category
                    amount = "amount" in own.captures; time = "time" in own.captures; duration = "duration" in own.captures
                    unit = own.unit ?: unit; evening = own.askWhen == "evening"; mostlySame = own.section == "mostlySame"
                    note = context.getString(R.string.jb_check_then_add)
                }
                catalogue != null -> {
                    state.setActive(catalogue, true)
                    note = context.getString(R.string.jb_already_has, journalName(state, catalogue))
                }
                else -> note = context.getString(R.string.jb_coach_could_not_fill)
            }
            asking = false
        }
    }

    JournalSheetFrame(stringResource(R.string.jb_own_entry), onDismiss) {
        if (coachReady) {
            NoopCard(padding = 16.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(stringResource(R.string.jb_describe_one_sentence), style = NoopType.subhead, fontWeight = FontWeight.SemiBold,
                        color = Palette.textPrimary)
                    JournalField(sentence, { sentence = it }, stringResource(R.string.jb_sentence_example), singleLine = false)
                    if (asking) {
                        CircularProgressIndicator(color = Palette.accent, modifier = Modifier.size(22.dp))
                    } else if (sentence.isNotBlank()) {
                        JournalOutlinedButton(stringResource(R.string.jb_fill_in), Icons.Rounded.AutoAwesome) { suggest() }
                    }
                    note?.let { Text(it, style = NoopType.footnote, color = Palette.textSecondary) }
                }
            }
        }
        NoopCard(padding = 16.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                JournalField(name, { name = it }, stringResource(R.string.jb_name))
                Text(stringResource(R.string.jb_category), style = NoopType.footnote, color = Palette.textTertiary)
                ChoiceRow(categories, category) { category = it }
                Overline(stringResource(R.string.jb_what_to_record))
                JournalSwitchRow(stringResource(R.string.jb_how_much), amount) { amount = it }
                if (amount) ChoiceRow(JOURNAL_UNITS.map { it to it }, unit) { unit = it }
                JournalSwitchRow(stringResource(R.string.jb_when), time) { time = it }
                JournalSwitchRow(stringResource(R.string.jb_how_long), duration) { duration = it }
                JournalSwitchRow(stringResource(R.string.jb_ask_evening), evening) { evening = it }
                JournalSwitchRow(stringResource(R.string.jb_rarely_changes), mostlySame) { mostlySame = it }
            }
        }
        JournalPrimaryButton(stringResource(R.string.jb_add), enabled = name.isNotBlank()) {
            val own = CoreJournal.OwnEntry(name.trim(), category,
                listOfNotNull("amount".takeIf { amount }, "time".takeIf { time }, "duration".takeIf { duration }),
                if (amount) unit else null, if (mostlySame) "mostlySame" else "daily", if (evening) "evening" else "morning")
            state.create(own, onCreated)
            onDismiss()
        }
    }
}

/** A wrapping row of choices, one selected. */
@Composable
private fun ChoiceRow(choices: List<Pair<String, String>>, selected: String, onSelect: (String) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        choices.forEach { (id, label) -> JournalChip(label, id == selected) { onSelect(id) } }
    }
}

// MARK: - Tidy-up

/** Imported wordings the journal does not know yet: sort each once, to an entry, as a new one, or leave it out. With
 *  the coach on it proposes all of them at once; nothing changes before the wearer confirms. */
@Composable
internal fun JournalTidyUpSheet(state: JournalBookState, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var coachReady by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { coachReady = withContext(Dispatchers.IO) { CoreJournal.coachReady(context) } }
    var suggestions by remember { mutableStateOf<List<CoreJournal.Suggestion>>(emptyList()) }
    val accepted = remember { mutableStateListOf<String>() }
    var asking by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var picking by remember { mutableStateOf<CoreJournal.Unsorted?>(null) }
    var creating by remember { mutableStateOf<CoreJournal.Unsorted?>(null) }

    fun ask() {
        asking = true; failed = false
        scope.launch {
            val result = withContext(Dispatchers.IO) { CoreJournal.coachCleanup(context, state.unsorted.map { it.wording }) }
            if (result == null) failed = true else {
                suggestions = result
                accepted.clear(); accepted.addAll(result.map { it.wording })
            }
            asking = false
        }
    }

    JournalSheetFrame(stringResource(R.string.jb_tidy_up), onDismiss) {
        Text(stringResource(R.string.jb_tidy_up_lead), style = NoopType.footnote, color = Palette.textSecondary)
        if (coachReady && suggestions.isEmpty() && state.unsorted.isNotEmpty()) {
            if (asking) CircularProgressIndicator(color = Palette.accent, modifier = Modifier.size(22.dp))
            else JournalOutlinedButton(stringResource(R.string.jb_let_coach_propose), Icons.Rounded.AutoAwesome) { ask() }
            Text(stringResource(R.string.jb_only_texts_sent), style = NoopType.footnote, color = Palette.textTertiary)
            if (failed) Text(stringResource(R.string.jb_coach_failed), style = NoopType.footnote, color = Palette.textSecondary)
        }
        if (suggestions.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Overline(stringResource(R.string.jb_coach_proposes))
                NoopCard(padding = 12.dp) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        suggestions.forEach { s ->
                            val on = s.wording in accepted
                            Row(Modifier.fillMaxWidth().clickable { if (on) accepted.remove(s.wording) else accepted.add(s.wording) },
                                verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(s.wording, style = NoopType.subhead, color = Palette.textPrimary)
                                    Text(proposalText(state, s), style = NoopType.footnote, color = Palette.textSecondary)
                                }
                                Checkbox(checked = on, onCheckedChange = { if (it) accepted.add(s.wording) else accepted.remove(s.wording) },
                                    colors = CheckboxDefaults.colors(checkedColor = Palette.accent))
                            }
                        }
                        JournalPrimaryButton(stringResource(R.string.jb_apply_count, accepted.size), enabled = accepted.isNotEmpty()) {
                            state.apply(suggestions.filter { it.wording in accepted })
                            suggestions = emptyList()
                        }
                    }
                }
            }
        }
        state.unsorted.forEach { item ->
            var menu by remember(item.wording) { mutableStateOf(false) }
            NoopCard(padding = 12.dp) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(item.wording, style = NoopType.subhead, color = Palette.textPrimary)
                        Text(context.resources.getQuantityString(R.plurals.jb_answers_count, item.answers, item.answers), style = NoopType.footnote, color = Palette.textTertiary)
                    }
                    Box {
                        Icon(Icons.Rounded.MoreVert, contentDescription = stringResource(R.string.jb_options), tint = Palette.accent,
                            modifier = Modifier.size(24.dp).clip(RoundedCornerShape(50)).clickable { menu = true })
                        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            DropdownMenuItem(text = { Text(stringResource(R.string.jb_assign_to_entry)) }, onClick = { menu = false; picking = item })
                            DropdownMenuItem(text = { Text(stringResource(R.string.jb_new_entry)) }, onClick = { menu = false; creating = item })
                            DropdownMenuItem(text = { Text(stringResource(R.string.jb_leave_out), color = Palette.statusCritical) },
                                onClick = { menu = false; state.decide(item.wording, null) })
                        }
                    }
                }
            }
        }
        if (state.unsorted.isEmpty()) {
            Text(stringResource(R.string.jb_nothing_left), style = NoopType.subhead, color = Palette.textSecondary)
        }
    }
    picking?.let { item ->
        JournalEntryPicker(state.page?.entries ?: emptyList(), onPick = { id, qualifier -> state.decide(item.wording, id, qualifier) },
            onDismiss = { picking = null })
    }
    creating?.let { item ->
        JournalOwnEntrySheet(state, startName = item.wording.trim('?', ' '), onCreated = { id -> state.decide(item.wording, id) },
            onDismiss = { creating = null })
    }
}

@Composable
private fun proposalText(state: JournalBookState, s: CoreJournal.Suggestion): String {
    val context = LocalContext.current
    return when (s.action) {
        "map" -> {
            val key = s.qualifier?.let { "${s.behaviourId ?: ""}.$it" } ?: (s.behaviourId ?: "")
            "→ " + journalName(state, key)
        }
        "new" -> context.getString(R.string.jb_new_entry_named, s.own?.name ?: s.wording)
        else -> context.getString(R.string.jb_leave_out)
    }
}

/** Picks the entry a wording means; a feeling asks for its end. */
@Composable
internal fun JournalEntryPicker(entries: List<CoreJournal.Entry>, onPick: (String, String?) -> Unit, onDismiss: () -> Unit) {
    var search by remember { mutableStateOf("") }
    JournalSheetFrame(stringResource(R.string.jb_assign_to_entry), onDismiss) {
        JournalField(search, { search = it }, stringResource(R.string.jb_search))
        entries.filter { !it.archived && (search.isBlank() || it.name.contains(search.trim(), ignoreCase = true)) }.forEach { entry ->
            if (entry.isFeeling) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(entry.name, style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                    JournalChip(entry.steps.firstOrNull()?.word ?: "low", false) { onPick(entry.id, "low"); onDismiss() }
                    JournalChip(entry.steps.lastOrNull()?.word ?: "high", false) { onPick(entry.id, "high"); onDismiss() }
                }
            } else {
                Row(Modifier.fillMaxWidth().clickable { onPick(entry.id, null); onDismiss() }.padding(vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(journalSymbol(entry.symbol), contentDescription = null, tint = Palette.accent, modifier = Modifier.size(20.dp))
                    Text(entry.name, style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                    Text(entry.categoryName, style = NoopType.footnote, color = Palette.textTertiary)
                }
            }
        }
    }
}

// MARK: - Sets

/** A one-tap set ("Morning": creatine 5 g, magnesium 300 mg): its name and its entries with amounts. */
@Composable
internal fun JournalStackEditor(state: JournalBookState, start: CoreJournal.Stack, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf(start.name) }
    val items = remember { mutableStateListOf<CoreJournal.StackItem>().apply { addAll(start.items) } }
    val amounts = remember { mutableStateListOf<String>().apply { addAll(start.items.map { amountText(it.amount) }) } }
    var picking by remember { mutableStateOf(false) }

    JournalSheetFrame(stringResource(R.string.jb_set), onDismiss) {
        JournalField(name, { name = it }, stringResource(R.string.jb_set_name_hint))
        items.forEachIndexed { i, item ->
            val entry = state.entries[item.behaviourId]
            NoopCard(padding = 12.dp) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(entry?.name ?: item.behaviourId, style = NoopType.subhead, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                    if (entry?.captures?.contains("amount") == true) {
                        JournalField(amounts[i], { amounts[i] = it }, stringResource(R.string.jb_amount), Modifier.width(110.dp), number = true)
                        Text(entry.unitName ?: "", style = NoopType.subhead, color = Palette.textSecondary)
                    }
                    Icon(Icons.Rounded.RemoveCircleOutline, contentDescription = stringResource(R.string.jb_delete), tint = Palette.statusCritical,
                        modifier = Modifier.size(24.dp).clip(RoundedCornerShape(50)).clickable { items.removeAt(i); amounts.removeAt(i) })
                }
            }
        }
        JournalOutlinedButton(stringResource(R.string.jb_add_entry), Icons.Rounded.Add) { picking = true }
        JournalPrimaryButton(stringResource(R.string.jb_save), enabled = name.isNotBlank() && items.isNotEmpty()) {
            val saved = items.mapIndexed { i, item -> item.copy(amount = parseAmount(amounts[i])) }
            state.save(start.copy(name = name.trim(), items = saved, updatedTs = System.currentTimeMillis() / 1000))
            onDismiss()
        }
    }
    if (picking) {
        JournalEntryPicker((state.page?.entries ?: emptyList()).filter { !it.isFeeling && !it.derived },
            onPick = { id, _ ->
                val entry = state.entries[id]
                val amount = entry?.presets?.firstOrNull()?.amount
                items.add(CoreJournal.StackItem(id, amount, entry?.unit))
                amounts.add(amountText(amount))
            },
            onDismiss = { picking = false })
    }
}
