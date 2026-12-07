package com.noop.ui

import android.content.Context
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.material.icons.rounded.Autorenew
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Cake
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.CheckCircleOutline
import androidx.compose.material.icons.rounded.CleanHands
import androidx.compose.material.icons.rounded.Coffee
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.DirectionsCar
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.Eco
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.EditNote
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Fastfood
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.FormatListBulleted
import androidx.compose.material.icons.rounded.FormatListNumbered
import androidx.compose.material.icons.rounded.Grain
import androidx.compose.material.icons.rounded.Healing
import androidx.compose.material.icons.rounded.Hearing
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.Hotel
import androidx.compose.material.icons.rounded.Landscape
import androidx.compose.material.icons.rounded.Layers
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.LocalHospital
import androidx.compose.material.icons.rounded.Medication
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.Park
import androidx.compose.material.icons.rounded.People
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PhoneIphone
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.RadioButtonChecked
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.SelfImprovement
import androidx.compose.material.icons.rounded.SentimentSatisfied
import androidx.compose.material.icons.rounded.ShoppingBag
import androidx.compose.material.icons.rounded.Spa
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Thermostat
import androidx.compose.material.icons.rounded.TrendingUp
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Verified
import androidx.compose.material.icons.rounded.VolumeUp
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material.icons.rounded.WbTwilight
import androidx.compose.material.icons.rounded.WineBar
import androidx.compose.material.icons.rounded.AccessibilityNew
import androidx.compose.material.icons.rounded.Bathtub
import androidx.compose.material.icons.rounded.Battery2Bar
import androidx.compose.material.icons.rounded.Checklist
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.EventAvailable
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.Flight
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.Laptop
import androidx.compose.material.icons.rounded.Luggage
import androidx.compose.material.icons.rounded.Masks
import androidx.compose.material.icons.rounded.NightsStay
import androidx.compose.material.icons.rounded.PanTool
import androidx.compose.material.icons.rounded.PersonalInjury
import androidx.compose.material.icons.rounded.Pets
import androidx.compose.material.icons.rounded.SetMeal
import androidx.compose.material.icons.rounded.SmokingRooms
import androidx.compose.material.icons.rounded.Vaccines
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material.icons.rounded.WbIncandescent
import androidx.compose.material.icons.rounded.Work
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.foundation.BorderStroke
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import com.noop.analytics.ClockFormat
import com.noop.core.CoreJournal
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// The journal on Android (journal plan 2026-12-07): the day page, what it went with, and the morning sheet, as the
// iPhone's JournalDayCard, JournalEffectsSection and JournalMorningSheet. Every rule is the core's (`CoreJournal`);
// this holds what the screen shows and runs the writes. Analysis migration required: no.

/** Native answers from before the journal plan were written under this source id; the strip still reads them. */
const val JOURNAL_DEVICE_ID = "noop-journal"

/** The journal day [daysBack] days before today's journal day (after midnight before sleep is still the evening). */
internal fun journalDayKey(daysBack: Long = 0L): String =
    LocalDate.parse(journalToday()).minusDays(daysBack).toString()

/** The journal page's state: the page, its sets and hints, and the stored comparisons. */
@Stable
class JournalBookState(private val context: Context, private val scope: CoroutineScope) {
    var page by mutableStateOf<CoreJournal.Page?>(null); private set
    var stacks by mutableStateOf<List<CoreJournal.Stack>>(emptyList()); private set
    var hints by mutableStateOf<List<CoreJournal.Hint>>(emptyList()); private set
    var progress by mutableStateOf<List<CoreJournal.Progress>>(emptyList()); private set
    var unsorted by mutableStateOf<List<CoreJournal.Unsorted>>(emptyList()); private set
    /** The stored effects: the last 90 days, or all days when those hold nothing to show. */
    var effects by mutableStateOf<List<CoreJournal.Effect>>(emptyList()); private set
    var bodyCards by mutableStateOf<CoreJournal.Cards?>(null); private set
    var feelingCards by mutableStateOf<CoreJournal.Cards?>(null); private set
    var week by mutableStateOf<CoreJournal.Week?>(null); private set
    var busy by mutableStateOf(false); private set
    /** Counts the writes, so a screen that derives something from the journal knows when to catch up. */
    var revision by mutableIntStateOf(0); private set
    var day by mutableStateOf(""); private set

    val entries: Map<String, CoreJournal.Entry> get() = page?.byId ?: emptyMap()

    private class Loaded(
        val page: CoreJournal.Page?, val stacks: List<CoreJournal.Stack>, val hints: List<CoreJournal.Hint>,
        val progress: List<CoreJournal.Progress>, val unsorted: List<CoreJournal.Unsorted>,
        val effects: List<CoreJournal.Effect>, val body: CoreJournal.Cards?, val feelings: CoreJournal.Cards?,
        val week: CoreJournal.Week?,
    )

    suspend fun load(day: String) {
        this.day = day
        val c = context
        val loaded = withContext(Dispatchers.IO) {
            val effects = CoreJournal.effects(c)
            val window = if (effects.any { it.shown }) "90" else "all"
            Loaded(CoreJournal.page(c, day), CoreJournal.stacks(c), CoreJournal.hints(c, day), CoreJournal.progress(c),
                CoreJournal.unsorted(c), effects, CoreJournal.cards(c, false, window), CoreJournal.cards(c, true, window),
                CoreJournal.week(c))
        }
        if (this.day != day) return
        page = loaded.page; stacks = loaded.stacks; hints = loaded.hints; progress = loaded.progress
        unsorted = loaded.unsorted; effects = loaded.effects; bodyCards = loaded.body; feelingCards = loaded.feelings
        week = loaded.week
    }

    /** Runs one write against the store, then re-reads the page. */
    fun write(after: () -> Unit = {}, body: (Context) -> Unit) {
        scope.launch {
            busy = true
            val d = day
            withContext(Dispatchers.IO) { runCatching { body(context) } }
            com.noop.notif.JournalReminder.noteLogged(context, d)
            revision++
            load(d)
            busy = false
            after()
        }
    }

    fun answer(id: String, yes: Boolean, amount: Double? = null, unit: String? = null, minute: Int? = null,
               duration: Double? = null, scale: Int? = null, origin: String = "new") {
        val d = day
        write { CoreJournal.answer(it, d, id, yes, amount, unit, minute, duration, scale, origin) }
    }

    fun addIntake(id: String, amount: Double?, unit: String?, minute: Int?) {
        val d = day
        write { CoreJournal.addIntake(it, d, id, amount, unit, minute) }
    }

    fun clear(id: String) { val d = day; write { CoreJournal.clear(it, d, id) } }
    fun confirmAll() { val d = day; write { CoreJournal.confirmAll(it, d) } }
    fun restNo() { val d = day; write { CoreJournal.restNo(it, d) } }

    fun apply(stack: CoreJournal.Stack) {
        val d = day
        val minute = if (d == journalToday()) minuteNow() else null
        write { CoreJournal.applyStack(it, stack.id, d, minute) }
    }

    fun save(stack: CoreJournal.Stack) = write { CoreJournal.saveStack(it, stack) }
    fun deleteStack(id: String) = write { CoreJournal.deleteStack(it, id) }
    fun setActive(id: String, on: Boolean) = write { CoreJournal.setting(it, id) { put("active", on) } }
    fun setSection(id: String, mostlySame: Boolean) =
        write { CoreJournal.setting(it, id) { put("section", if (mostlySame) "mostlySame" else "daily") } }
    fun setCoachPrivate(id: String, on: Boolean) = write { CoreJournal.setting(it, id) { put("coachPrivate", on) } }
    fun setAutoMissingIsNo(id: String, on: Boolean) = write { CoreJournal.setting(it, id) { put("autoMissingIsNo", on) } }

    fun create(own: CoreJournal.OwnEntry, onCreated: (String) -> Unit = {}) {
        var id: String? = null
        write(after = { id?.let(onCreated) }) { id = CoreJournal.create(it, own) }
    }

    fun decide(wording: String, behaviourId: String?, qualifier: String? = null) =
        write { CoreJournal.decide(it, wording, behaviourId, qualifier) }

    fun apply(suggestions: List<CoreJournal.Suggestion>) = write { CoreJournal.cleanupApply(it, suggestions) }

    suspend fun history(id: String): List<CoreJournal.Day> = withContext(Dispatchers.IO) { CoreJournal.history(context, id) }

    companion object {
        /** How many days back the page can be filled in (the core's `canEdit` says the same for each page). */
        const val DAYS_BACK = 3

        fun day(offset: Int): String = journalDayKey(offset.toLong())

        fun minuteNow(time: LocalTime = LocalTime.now()): Int = time.hour * 60 + time.minute
    }
}

@Composable
fun rememberJournalBookState(): JournalBookState {
    val context = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    return remember { JournalBookState(context, scope) }
}

// MARK: - Day page

/**
 * The journal for one day: the day check first, then the entries by category with exactly the control each needs,
 * "Mostly the same" at the bottom, and the two taps a normal day needs.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun JournalDayCard(
    state: JournalBookState,
    dayOffset: Int,
    onDayOffset: (Int) -> Unit,
    fixedDay: Boolean = false,
    /** Changes when the host's "today" moves, so a page left open over midnight re-reads. */
    dayAnchor: String = journalToday(),
) {
    var editing by remember { mutableStateOf<CoreJournal.Row?>(null) }
    var showCatalog by remember { mutableStateOf(false) }
    var showTidyUp by remember { mutableStateOf(false) }
    var editingStack by remember { mutableStateOf<CoreJournal.Stack?>(null) }
    var showMostlySame by remember { mutableStateOf(false) }

    LaunchedEffect(dayOffset, dayAnchor) { state.load(JournalBookState.day(dayOffset)) }

    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        if (!fixedDay) DayPills(dayOffset, onDayOffset)
        val page = state.page
        if (page == null) {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = Palette.accent, modifier = Modifier.size(24.dp))
            }
        } else {
            HintLines(state)
            DayCheck(state, page)
            StackRow(state, onEdit = { editingStack = it })
            page.groups.forEach { group ->
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Overline(group.name)
                    RowsCard(state, group.rows, page) { editing = it }
                }
            }
            if (page.mostlySame.isNotEmpty()) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(Modifier.fillMaxWidth().clickable { showMostlySame = !showMostlySame }.padding(vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Overline(stringResource(R.string.jb_mostly_same), modifier = Modifier.weight(1f))
                        Text(page.mostlySame.size.toString(), style = NoopType.footnote, color = Palette.textTertiary)
                        Icon(if (showMostlySame) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, contentDescription = null,
                            tint = Palette.textTertiary, modifier = Modifier.size(18.dp))
                    }
                    if (showMostlySame) RowsCard(state, page.mostlySame, page) { editing = it }
                }
            }
            Actions(state, page)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                JournalOutlinedButton(stringResource(R.string.jb_what_to_ask), Icons.Rounded.FormatListBulleted) { showCatalog = true }
                if (state.unsorted.isNotEmpty()) {
                    JournalOutlinedButton(stringResource(R.string.jb_tidy_up_count, state.unsorted.size), Icons.Rounded.AutoFixHigh) {
                        showTidyUp = true
                    }
                }
            }
        }
    }

    editing?.let { row -> JournalEntryEditor(state, row) { editing = null } }
    if (showCatalog) JournalCatalogSheet(state) { showCatalog = false }
    if (showTidyUp) JournalTidyUpSheet(state) { showTidyUp = false }
    editingStack?.let { stack -> JournalStackEditor(state, stack) { editingStack = null } }
}

/** "Today", "Yesterday", then the short weekday. */
@Composable
internal fun journalDayLabel(offset: Int): String = when (offset) {
    0 -> stringResource(R.string.jb_today)
    1 -> stringResource(R.string.jb_yesterday)
    else -> LocalDate.parse(JournalBookState.day(offset)).dayOfWeek.getDisplayName(TextStyle.SHORT, Locale.getDefault())
}

@Composable
private fun DayPills(selected: Int, onSelect: (Int) -> Unit) {
    val label = stringResource(R.string.jb_journal_day)
    Row(Modifier.fillMaxWidth().semantics { contentDescription = label }, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        (0..JournalBookState.DAYS_BACK).forEach { offset ->
            val on = offset == selected
            val shape = RoundedCornerShape(50)
            Box(Modifier.weight(1f).clip(shape).background(if (on) Palette.accent else Palette.surfaceInset)
                    .clickable { onSelect(offset) }.padding(vertical = 9.dp).semantics { this.selected = on },
                contentAlignment = Alignment.Center) {
                Text(journalDayLabel(offset), style = NoopType.caption,
                    color = if (on) Palette.surfaceBase else Palette.textSecondary, maxLines = 1)
            }
        }
    }
}

@Composable
private fun HintLines(state: JournalBookState) {
    val context = LocalContext.current
    val lines = state.hints.mapNotNull { hint ->
        val name = hint.behaviourId?.let { state.entries[it]?.name ?: it } ?: ""
        when (hint.kind) {
            "welcomeBack" -> context.getString(R.string.jb_hint_welcome_back)
            "manyQuestions" -> context.getString(R.string.jb_hint_many_questions, hint.count ?: 0)
            "weekdayPattern" -> context.getString(R.string.jb_hint_weekday, name)
            "mostlyCarried" -> context.getString(R.string.jb_hint_carried, name)
            "unchanged" -> context.getString(R.string.jb_hint_unchanged, name)
            else -> null
        }
    }
    if (lines.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        lines.forEach { line ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
                Icon(Icons.Rounded.Lightbulb, contentDescription = null, tint = Palette.textSecondary, modifier = Modifier.size(16.dp))
                Text(line, style = NoopType.footnote, color = Palette.textSecondary)
            }
        }
    }
}

@Composable
private fun DayCheck(state: JournalBookState, page: CoreJournal.Page) {
    NoopCard(padding = 16.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Text(stringResource(R.string.jb_how_was_your_day), style = NoopType.headline, color = Palette.textPrimary)
            page.dayCheck.forEach { row -> ScaleRow(state, row, page.canEdit) }
        }
    }
}

@Composable
private fun ScaleRow(state: JournalBookState, row: CoreJournal.Row, canEdit: Boolean) {
    val entry = state.entries[row.id]
    val steps = entry?.steps ?: emptyList()
    val chosen = steps.firstOrNull { it.value == row.scale }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(entry?.name ?: row.id, style = NoopType.subhead, fontWeight = FontWeight.SemiBold,
                color = Palette.textPrimary, modifier = Modifier.weight(1f))
            if (chosen != null) Text(chosen.word, style = NoopType.footnote, color = Palette.textSecondary)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            steps.forEach { step ->
                val on = row.scale == step.value
                val label = "${entry?.name ?: row.id}: ${step.word}"
                Box(Modifier.weight(1f).heightIn(min = 44.dp).clip(RoundedCornerShape(12.dp))
                        .background(if (on) Palette.accent.copy(alpha = 0.18f) else Palette.surfaceInset)
                        .clickable(enabled = canEdit) {
                            if (on) state.clear(row.id) else state.answer(row.id, yes = true, scale = step.value)
                        }
                        .alpha(if (row.scale == null || on) 1f else 0.45f)
                        .semantics { contentDescription = label; selected = on },
                    contentAlignment = Alignment.Center) {
                    Text(step.emoji, fontSize = 26.sp)
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun StackRow(state: JournalBookState, onEdit: (CoreJournal.Stack) -> Unit) {
    val logsHint = stringResource(R.string.jb_set_logs_all)
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        state.stacks.forEach { stack ->
            var menu by remember { mutableStateOf(false) }
            Box {
                Row(Modifier.clip(RoundedCornerShape(50)).background(Palette.accent.copy(alpha = 0.14f))
                        .combinedClickable(onClickLabel = logsHint, onLongClick = { menu = true }) { state.apply(stack) }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Layers, contentDescription = null, tint = Palette.accent, modifier = Modifier.size(16.dp))
                    Text(stack.name, style = NoopType.subhead, fontWeight = FontWeight.Medium, color = Palette.accent)
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.jb_edit)) }, onClick = { menu = false; onEdit(stack) })
                    DropdownMenuItem(text = { Text(stringResource(R.string.jb_delete), color = Palette.statusCritical) },
                        onClick = { menu = false; state.deleteStack(stack.id) })
                }
            }
        }
        Row(Modifier.clip(RoundedCornerShape(50)).background(Palette.surfaceInset)
                .clickable {
                    onEdit(CoreJournal.Stack(java.util.UUID.randomUUID().toString(), "", emptyList(), state.stacks.size,
                        System.currentTimeMillis() / 1000))
                }
                .padding(horizontal = 12.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Add, contentDescription = null, tint = Palette.textSecondary, modifier = Modifier.size(16.dp))
            Text(stringResource(R.string.jb_new_set), style = NoopType.subhead, color = Palette.textSecondary)
        }
    }
}

@Composable
private fun RowsCard(state: JournalBookState, rows: List<CoreJournal.Row>, page: CoreJournal.Page,
                     open: (CoreJournal.Row) -> Unit) {
    NoopCard(padding = 12.dp) {
        Column {
            rows.forEachIndexed { index, row ->
                if (index > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(Palette.hairline))
                JournalRowView(row, state.entries[row.id], page.canEdit,
                    answer = { yes ->
                        state.answer(row.id, yes, amount = if (yes) row.amount else null, unit = if (yes) row.unit else null,
                            minute = if (yes) row.minuteOfDay else null, duration = if (yes) row.durationMinutes else null,
                            origin = if (row.state == "suggested") "edited" else "new")
                    },
                    confirm = {
                        state.answer(row.id, row.answer ?: true, row.amount, row.unit, row.minuteOfDay, row.durationMinutes,
                            origin = if (row.basis == "yesterday") "yesterday" else "data")
                    },
                    clear = { state.clear(row.id) },
                    open = { open(row) })
            }
        }
    }
}

/** One entry on the day page: its name, how a prefill was made, and the control it needs. */
@Composable
private fun JournalRowView(row: CoreJournal.Row, entry: CoreJournal.Entry?, canEdit: Boolean, answer: (Boolean) -> Unit,
                           confirm: () -> Unit, clear: () -> Unit, open: () -> Unit) {
    val detail = journalRowDetail(row, entry)
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp).alpha(if (row.state == "suggested") 0.75f else 1f),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.weight(1f).clickable(onClick = open), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(28.dp).clip(CircleShape).background(Palette.accent.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
                Icon(journalSymbol(entry?.symbol), contentDescription = null, tint = Palette.accent, modifier = Modifier.size(16.dp))
            }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(entry?.name ?: row.id, style = NoopType.subhead, fontWeight = FontWeight.Medium, color = Palette.textPrimary)
                if (detail != null) Text(detail, style = NoopType.footnote, color = Palette.textSecondary)
                if (row.askStillTrue) {
                    Text(stringResource(R.string.jb_still_true), style = NoopType.footnote, fontWeight = FontWeight.SemiBold,
                        color = Palette.accent)
                }
            }
        }
        if (row.state == "suggested" && canEdit) {
            val label = stringResource(R.string.jb_confirm)
            Icon(Icons.Rounded.CheckCircleOutline, contentDescription = label, tint = Palette.accent,
                modifier = Modifier.size(26.dp).clip(CircleShape).clickable(onClick = confirm))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            val yesOn = row.state == "answered" && row.answer == true
            val noOn = row.state == "answered" && row.answer == false
            JournalChip(stringResource(R.string.jb_yes), yesOn, canEdit) { if (yesOn) clear() else answer(true) }
            JournalChip(stringResource(R.string.jb_no), noOn, canEdit) { if (noOn) clear() else answer(false) }
        }
    }
}

/** Amount, time and where a prefill came from, in one short line. */
@Composable
private fun journalRowDetail(row: CoreJournal.Row, entry: CoreJournal.Entry?): String? {
    val context = LocalContext.current
    val parts = mutableListOf<String>()
    if (row.amount != null && row.answer != false) parts += JournalFormat.amount(row.amount, entry?.unitName ?: row.unit)
    if (row.count > 1) parts += context.resources.getQuantityString(R.plurals.jb_times, row.count, row.count)
    if (row.minuteOfDay != null && row.answer != false) parts += JournalFormat.time(context, row.minuteOfDay)
    if (row.durationMinutes != null && row.answer != false) parts += JournalFormat.minutes(context, row.durationMinutes)
    if (row.state == "suggested") {
        when (row.basis) {
            "yesterday" -> parts += context.getString(R.string.jb_like_yesterday)
            "measured" -> parts += context.getString(R.string.jb_from_your_data)
            "derived" -> parts += context.getString(R.string.jb_from_the_times)
        }
    }
    return parts.takeIf { it.isNotEmpty() }?.joinToString(" · ")
}

@Composable
private fun Actions(state: JournalBookState, page: CoreJournal.Page) {
    val rows = page.groups.flatMap { it.rows } + page.mostlySame
    val suggested = rows.any { it.state == "suggested" }
    val open = rows.any { it.state == "open" }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (page.canEdit && (suggested || open)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (suggested) {
                    Button(onClick = { state.confirmAll() }, enabled = !state.busy, modifier = Modifier.weight(1f).heightIn(min = 48.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = Palette.accent, contentColor = Palette.surfaceBase)) {
                        Icon(Icons.Rounded.CheckCircle, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text(stringResource(R.string.jb_confirm_all))
                    }
                }
                if (open) {
                    OutlinedButton(onClick = { state.restNo() }, enabled = !state.busy, modifier = Modifier.weight(1f).heightIn(min = 48.dp),
                        border = BorderStroke(1.dp, Palette.hairlineStrong)) {
                        Text(stringResource(R.string.jb_rest_no), color = Palette.accent)
                    }
                }
            }
        }
        if (!page.canEdit) {
            Text(stringResource(R.string.jb_days_further_back), style = NoopType.footnote, color = Palette.textTertiary)
        }
        Text(stringResource(R.string.jb_answered_of, page.answered, page.asked), style = NoopType.footnote, color = Palette.textTertiary)
    }
}

// MARK: - Shared pieces

/** A pill chip, filled with the accent when selected. */
@Composable
internal fun JournalChip(label: String, selected: Boolean, enabled: Boolean = true, onClick: () -> Unit) {
    Text(label, style = NoopType.footnote, fontWeight = FontWeight.SemiBold,
        color = if (selected) Palette.surfaceBase else Palette.textSecondary,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(if (selected) Palette.accent else Palette.surfaceInset)
            .clickable(enabled = enabled, onClick = onClick).padding(horizontal = 12.dp, vertical = 7.dp)
            .semantics { this.selected = selected })
}

@Composable
internal fun JournalOutlinedButton(label: String, icon: ImageVector?, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, border = BorderStroke(1.dp, Palette.hairlineStrong)) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = Palette.accent, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(label, style = NoopType.subhead, color = Palette.accent)
    }
}

/** The catalogue's symbol names (SF Symbols on Apple) as the closest Material icon. */
internal fun journalSymbol(symbol: String?): ImageVector = when (symbol) {
    "cup.and.saucer.fill" -> Icons.Rounded.Coffee
    "wineglass.fill" -> Icons.Rounded.WineBar
    "drop.fill", "drop.triangle.fill" -> Icons.Rounded.WaterDrop
    "fork.knife" -> Icons.Rounded.Restaurant
    "takeoutbag.and.cup.and.straw.fill" -> Icons.Rounded.Fastfood
    "carrot.fill", "leaf.arrow.triangle.circlepath" -> Icons.Rounded.Eco
    "birthday.cake.fill" -> Icons.Rounded.Cake
    "flame.fill" -> Icons.Rounded.LocalFireDepartment
    "pills.fill" -> Icons.Rounded.Medication
    "cross.case.fill" -> Icons.Rounded.LocalHospital
    "circle.hexagongrid.fill" -> Icons.Rounded.Grain
    "circle.circle.fill", "circle.dotted" -> Icons.Rounded.RadioButtonChecked
    "bolt.fill" -> Icons.Rounded.Bolt
    "bolt.heart.fill", "waveform.path.ecg" -> Icons.Rounded.MonitorHeart
    "heart.fill" -> Icons.Rounded.Favorite
    "moon.fill" -> Icons.Rounded.DarkMode
    "moon.zzz.fill" -> Icons.Rounded.Bedtime
    "bed.double.fill" -> Icons.Rounded.Hotel
    "iphone" -> Icons.Rounded.PhoneIphone
    "book.fill" -> Icons.Rounded.MenuBook
    "speaker.wave.2.fill" -> Icons.Rounded.VolumeUp
    "ear.fill" -> Icons.Rounded.Hearing
    "figure.run" -> Icons.Rounded.DirectionsRun
    "figure.flexibility", "figure.mind.and.body" -> Icons.Rounded.SelfImprovement
    "thermometer.medium" -> Icons.Rounded.Thermostat
    "mountain.2.fill" -> Icons.Rounded.Landscape
    "tree.fill" -> Icons.Rounded.Park
    "sun.max", "sun.max.fill" -> Icons.Rounded.WbSunny
    "sunrise.fill", "sunset.fill", "sun.horizon.fill" -> Icons.Rounded.WbTwilight
    "brain.head.profile" -> Icons.Rounded.Psychology
    "face.smiling" -> Icons.Rounded.SentimentSatisfied
    "chart.line.uptrend.xyaxis" -> Icons.Rounded.TrendingUp
    "checkmark.seal.fill" -> Icons.Rounded.Verified
    "flag.fill" -> Icons.Rounded.Flag
    "lightbulb.fill" -> Icons.Rounded.Lightbulb
    "list.number" -> Icons.Rounded.FormatListNumbered
    "pencil.and.scribble", "square.and.pencil" -> Icons.Rounded.EditNote
    "hands.sparkles.fill" -> Icons.Rounded.CleanHands
    "person.fill" -> Icons.Rounded.Person
    "person.2.fill", "person.3.fill", "person.2.wave.2.fill" -> Icons.Rounded.People
    "house.fill" -> Icons.Rounded.Home
    "car.fill" -> Icons.Rounded.DirectionsCar
    "bag.fill" -> Icons.Rounded.ShoppingBag
    "wind" -> Icons.Rounded.Air
    "bandage.fill" -> Icons.Rounded.Healing
    "exclamationmark.triangle.fill" -> Icons.Rounded.Warning
    "square.stack.3d.up.fill", "square.stack.fill" -> Icons.Rounded.Layers
    "clock.fill" -> Icons.Rounded.Schedule
    "leaf.fill" -> Icons.Rounded.Spa
    "figure.stand" -> Icons.Rounded.Accessibility
    "pencil" -> Icons.Rounded.Edit
    "arrow.triangle.2.circlepath" -> Icons.Rounded.Autorenew
    "moon.stars.fill" -> Icons.Rounded.NightsStay
    "fish.fill" -> Icons.Rounded.SetMeal
    "bed.double.circle.fill" -> Icons.Rounded.Hotel
    "laptopcomputer" -> Icons.Rounded.Laptop
    "checklist" -> Icons.Rounded.Checklist
    "bathtub.fill" -> Icons.Rounded.Bathtub
    "lightbulb.max.fill", "lamp.desk.fill" -> Icons.Rounded.WbIncandescent
    "thermometer.sun.fill", "thermometer.high" -> Icons.Rounded.Thermostat
    "speaker.wave.3.fill" -> Icons.Rounded.VolumeUp
    "eye.slash.fill" -> Icons.Rounded.VisibilityOff
    "pawprint.fill" -> Icons.Rounded.Pets
    "suitcase.fill" -> Icons.Rounded.Luggage
    "zzz" -> Icons.Rounded.Bedtime
    "dumbbell.fill" -> Icons.Rounded.FitnessCenter
    "figure.run.circle.fill" -> Icons.Rounded.DirectionsRun
    "hand.raised.fill" -> Icons.Rounded.PanTool
    "figure.cooldown" -> Icons.Rounded.AccessibilityNew
    "syringe.fill" -> Icons.Rounded.Vaccines
    "bolt.trianglebadge.exclamationmark.fill" -> Icons.Rounded.PersonalInjury
    "allergens.fill" -> Icons.Rounded.Masks
    "battery.25percent" -> Icons.Rounded.Battery2Bar
    "cloud.rain.fill", "cloud.fill" -> Icons.Rounded.Cloud
    "bubble.left.and.exclamationmark.bubble.right.fill" -> Icons.Rounded.Forum
    "briefcase.fill" -> Icons.Rounded.Work
    "airplane" -> Icons.Rounded.Flight
    "calendar.badge.checkmark" -> Icons.Rounded.EventAvailable
    "moon.circle.fill" -> Icons.Rounded.DarkMode
    "drop.circle.fill" -> Icons.Rounded.WaterDrop
    "waveform.path" -> Icons.Rounded.GraphicEq
    "pills.circle.fill" -> Icons.Rounded.Medication
    "smoke.fill" -> Icons.Rounded.SmokingRooms
    "leaf.circle.fill" -> Icons.Rounded.Spa
    else -> Icons.Rounded.Star
}

/** The journal's figures in the reader's words. */
internal object JournalFormat {
    fun number(value: Double): String =
        if (value == Math.rint(value)) value.toLong().toString()
        else String.format(Locale.getDefault(), "%.1f", value)

    fun amount(value: Double, unit: String?): String =
        if (unit.isNullOrEmpty()) number(value) else "${number(value)} $unit"

    fun time(context: Context, minuteOfDay: Int): String {
        val m = ((minuteOfDay % 1440) + 1440) % 1440
        return LocalTime.of(m / 60, m % 60)
            .format(DateTimeFormatter.ofPattern(ClockFormat.hourMinutePattern(ClockPrefs.uses24Hour(context))))
    }

    fun minutes(context: Context, value: Double): String = context.getString(R.string.jb_minutes_short, Math.round(value).toInt())
}

// MARK: - Effect wording

/** What a stored comparison says, in plain words: never a cause, only what went together. */
internal object JournalEffectText {
    fun outcome(context: Context, key: String, name: (String) -> String): String = when (key) {
        "recovery" -> context.getString(R.string.jb_outcome_charge)
        "hrv" -> "HRV"
        "rhr" -> context.getString(R.string.jb_outcome_resting_hr)
        "sleep_performance" -> context.getString(R.string.jb_outcome_rest)
        "deep_share" -> context.getString(R.string.jb_outcome_deep_sleep)
        else -> name(key)
    }

    fun amount(effect: CoreJournal.Effect): String {
        val delta = Math.abs(effect.shownDelta ?: 0.0)
        val number = if (delta == Math.rint(delta)) delta.toLong().toString() else String.format(Locale.getDefault(), "%.1f", delta)
        return when (effect.outcome) {
            "hrv" -> "$number ms"
            "rhr" -> "$number bpm"
            "deep_share" -> "$number %"
            else -> number
        }
    }

    fun lag(context: Context, days: Int): String = when (days) {
        0 -> context.getString(R.string.jb_lag_same_day)
        1 -> context.getString(R.string.jb_lag_next_morning)
        else -> context.resources.getQuantityString(R.plurals.jb_lag_days_later, days, days)
    }

    /** One sentence for one row, for example "Charge 8 lower the next morning on days with it". */
    fun line(context: Context, effect: CoreJournal.Effect, name: (String) -> String): String {
        val higher = (effect.shownDelta ?: 0.0) > 0
        val what = outcome(context, effect.outcome, name)
        val size = amount(effect)
        val whenText = lag(context, effect.lag)
        return when (effect.kind) {
            "amount" -> {
                val step = context.getString(if (effect.behaviourId == "caffeine") R.string.jb_step_100mg else R.string.jb_step_unit)
                context.getString(if (higher) R.string.jb_line_amount_higher else R.string.jb_line_amount_lower, what, size, whenText, step)
            }
            "timing" -> context.getString(if (higher) R.string.jb_line_late_higher else R.string.jb_line_late_lower, what, size, whenText)
            else -> context.getString(if (higher) R.string.jb_line_with_higher else R.string.jb_line_with_lower, what, size, whenText)
        }
    }

    fun stage(context: Context, effect: CoreJournal.Effect): String = when (effect.stage) {
        "clear" -> context.getString(R.string.jb_stage_clear)
        "tendency" -> context.getString(R.string.jb_stage_tendency)
        else -> context.getString(R.string.jb_stage_collecting)
    }

    /** How far an entry is from its first insight, without streaks or points. */
    fun progress(context: Context, p: CoreJournal.Progress, name: String): String {
        val withIt = p.side == "with"
        val res = if (p.nextStage == "clear") {
            if (withIt) R.string.jb_progress_clear_with else R.string.jb_progress_clear_without
        } else {
            if (withIt) R.string.jb_progress_tendency_with else R.string.jb_progress_tendency_without
        }
        return context.getString(res, name, p.daysNeeded)
    }
}

/** An entry's name, or a stored key's (a feeling with its end, `mood.low`), as the page names it. */
internal fun journalName(state: JournalBookState, key: String): String {
    state.entries[key]?.let { return it.name }
    val id = key.substringBefore('.')
    val entry = state.entries[id] ?: return CoreJournal.names[key] ?: CoreJournal.names[id] ?: key
    val qualifier = key.substringAfter('.', "")
    return when (qualifier) {
        "low" -> "${entry.name}: ${entry.steps.firstOrNull()?.word ?: qualifier}"
        "high" -> "${entry.name}: ${entry.steps.lastOrNull()?.word ?: qualifier}"
        else -> entry.name
    }
}

// MARK: - What it went with

/** The stored comparisons of the daily analysis pass: what helps and what holds back, for the body and the feelings. */
@Composable
fun JournalEffectsSection(state: JournalBookState) {
    val context = LocalContext.current
    var feelings by remember { mutableStateOf(false) }
    val name: (String) -> String = { journalName(state, it) }
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        val week = state.week
        if (LocalDate.now().dayOfWeek == java.time.DayOfWeek.SUNDAY && week != null && week.daysAnswered > 0) WeekCard(state, week)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf(false to R.string.jb_side_body, true to R.string.jb_side_feelings).forEach { (side, res) ->
                val on = feelings == side
                Box(Modifier.weight(1f).clip(RoundedCornerShape(50)).background(if (on) Palette.accent else Palette.surfaceInset)
                        .clickable { feelings = side }.padding(vertical = 9.dp).semantics { selected = on },
                    contentAlignment = Alignment.Center) {
                    Text(stringResource(res), style = NoopType.caption, color = if (on) Palette.surfaceBase else Palette.textSecondary)
                }
            }
        }
        val cards = (if (feelings) state.feelingCards else state.bodyCards) ?: CoreJournal.Cards(emptyList(), emptyList())
        if (cards.helps.isEmpty() && cards.holdsBack.isEmpty()) {
            NoopCard(padding = 16.dp) {
                Text(stringResource(if (feelings) R.string.jb_nothing_clear_feelings else R.string.jb_nothing_clear_body),
                    style = NoopType.subhead, color = Palette.textSecondary)
            }
        }
        if (cards.helps.isNotEmpty()) {
            EffectList(stringResource(if (feelings) R.string.jb_what_lifts_you else R.string.jb_what_helps_you), cards.helps,
                Palette.chargeColor, name)
        }
        if (cards.holdsBack.isNotEmpty()) {
            EffectList(stringResource(if (feelings) R.string.jb_what_weighs_on_you else R.string.jb_what_holds_you_back),
                cards.holdsBack, Palette.effortColor, name)
        }
        val lines = state.progress.take(4)
        if (lines.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Overline(stringResource(R.string.jb_on_the_way))
                NoopCard(padding = 16.dp) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        lines.forEach { p ->
                            Text(JournalEffectText.progress(context, p, name(p.behaviourId)), style = NoopType.subhead,
                                color = Palette.textSecondary)
                        }
                    }
                }
            }
        }
        Text(stringResource(R.string.jb_effects_footnote), style = NoopType.footnote, color = Palette.textTertiary)
    }
}

@Composable
private fun EffectList(title: String, rows: List<CoreJournal.Effect>, color: Color, name: (String) -> String) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Overline(title)
        NoopCard(padding = 16.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                rows.take(6).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                        Box(Modifier.padding(top = 6.dp).size(8.dp).clip(CircleShape).background(color))
                        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(name(row.behaviourId), style = NoopType.subhead, fontWeight = FontWeight.SemiBold,
                                color = Palette.textPrimary)
                            Text(JournalEffectText.line(context, row, name), style = NoopType.subhead, color = Palette.textSecondary)
                            Text(listOf(JournalEffectText.stage(context, row),
                                        context.getString(R.string.jb_days_with_without, row.nWith, row.nWithout)).joinToString(" · "),
                                style = NoopType.footnote, color = Palette.textTertiary)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WeekCard(state: JournalBookState, week: CoreJournal.Week) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Overline(stringResource(R.string.jb_your_week))
        NoopCard(padding = 16.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(stringResource(R.string.jb_week_filled, week.daysAnswered), style = NoopType.subhead, color = Palette.textPrimary)
                val top = week.totals.take(3).map { t ->
                    val amount = t.amount?.let { " (" + JournalFormat.amount(it, state.entries[t.behaviourId]?.unitName) + ")" } ?: ""
                    "${journalName(state, t.behaviourId)} ${t.days}×$amount"
                }
                if (top.isNotEmpty()) Text(top.joinToString(" · "), style = NoopType.subhead, color = Palette.textSecondary)
                week.highlight?.let { h ->
                    Text(listOf(journalName(state, h.behaviourId), JournalEffectText.line(context, h) { journalName(state, it) })
                            .joinToString(": "),
                        style = NoopType.subhead, color = Palette.textSecondary)
                }
            }
        }
    }
}

// MARK: - Morning sheet

/** When yesterday's page opens over Today: the rule is the core's (`journal.morningDue`); this keeps the switch and
 *  the day it last opened. */
object JournalMorning {
    const val ENABLED_KEY = "journal.morning.enabled"
    private const val SHOWN_ON_KEY = "journal.morning.shownOn"

    /** On unless the wearer turned it off. */
    fun isEnabled(context: Context): Boolean = NoopPrefs.of(context).getBoolean(ENABLED_KEY, true)
    fun setEnabled(context: Context, on: Boolean) = NoopPrefs.of(context).edit().putBoolean(ENABLED_KEY, on).apply()

    /** Whether to open the sheet now. Marks the day as shown when it says yes, so it opens once a morning. Blocking. */
    fun due(context: Context): Boolean {
        if (!isEnabled(context)) return false
        val prefs = NoopPrefs.of(context)
        val today = journalToday()
        val shownOn = prefs.getString(SHOWN_ON_KEY, null)
        val hour = LocalTime.now().hour
        if (shownOn == today || hour !in 4 until 12) return false
        val due = CoreJournal.morningDue(context, shownOn, hour)
        if (due) prefs.edit().putString(SHOWN_ON_KEY, today).apply()
        return due
    }
}

/** Yesterday's page alone, with a title that says which day it is. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun JournalMorningSheet(onDismiss: () -> Unit) {
    val state = rememberJournalBookState()
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = Palette.surfaceBase) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp).padding(bottom = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Spacer(Modifier.weight(1f))
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.jb_done), color = Palette.accent) }
            }
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(stringResource(R.string.jb_how_was_yesterday), style = NoopType.title2, color = Palette.textPrimary)
                Text(stringResource(R.string.jb_morning_lead), style = NoopType.subhead, color = Palette.textSecondary)
                JournalDayCard(state, dayOffset = 1, onDayOffset = {}, fixedDay = true)
            }
        }
    }
}
