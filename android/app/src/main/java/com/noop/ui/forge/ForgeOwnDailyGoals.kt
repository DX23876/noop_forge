package com.noop.ui.forge

import android.app.DatePickerDialog
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreGoalActions
import com.noop.core.StudioText
import com.noop.ui.legibleText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale

// The own daily goals of the goals page (iOS `GoalsOverviewView.dailyList`, `GoalActionEditorView`, `DailyGoalStarter`,
// `GoalWorkoutAttributionSheet`). What a goal measures, how it is worded and stored is the core's (`CoreGoalBoard`).

/** A daily goal as the list shows it: symbol, name with where it stands today, its target. */
@Composable
internal fun DailyGoalLine(goal: CoreGoalActions.Daily, onTick: (() -> Unit)? = null, onOpen: (() -> Unit)?) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget)
            .then(if (onOpen != null) Modifier.clickable(role = Role.Button, onClick = onOpen) else Modifier)
            .padding(vertical = ForgeMetrics.space2),
        verticalAlignment = Alignment.CenterVertically) {
        val metric = goalKindMetric(goal.kind)
        Icon(goalMetricIcon(metric), contentDescription = null, tint = goalMetricColor(metric), modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(ForgeMetrics.space3))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            Text(goal.title, style = Forge.type.body, color = colors.text)
            Text(goal.subtitle, style = Forge.type.caption, color = colors.textSecondary)
            goal.note?.let {
                Text(it, style = Forge.type.caption, color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
            }
        }
        if (goal.value.isNotEmpty()) {
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(goal.value, style = Forge.type.footnote, color = colors.textSecondary)
        }
        if (onTick != null) {
            IconButton(onClick = onTick) {
                Icon(if (goal.isDone) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked,
                     if (goal.isDone) StudioText.t("Marks it not done") else StudioText.t("Marks it done"),
                     tint = if (goal.isDone) forgePositive() else colors.textTertiary)
            }
        }
        if (onOpen != null) {
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}

/** The metric whose symbol and colour stand for a daily goal of this kind. */
private fun goalKindMetric(kind: String): String = when (kind) {
    "steps" -> "stepDays"
    "sleep" -> "sleepNights"
    "activeCalories" -> "activeEnergy"
    "workout" -> "workouts"
    "water" -> "hydrationDays"
    else -> "habitDays"
}

/** The first daily goals, proposed from the wearer's last four weeks; or the way to a step goal once that was answered. */
@Composable
internal fun DailyGoalStartCard(board: CoreGoalActions.Board, onSteps: () -> Unit, onChanged: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val colors = Forge.colors
    if (board.start.isEmpty()) {
        if (!board.offersSteps) return
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(StudioText.t("Start with a daily goal"), style = Forge.type.headline, color = colors.text)
                Text(StudioText.t("Steps, sleep or active calories: your day's progress shows up here."),
                     style = Forge.type.footnote, color = colors.textSecondary)
                ForgeCardButtons(StudioText.t("Set a step goal"), onFirst = onSteps)
            }
        }
        return
    }
    var off by remember { mutableStateOf(emptySet<String>()) }
    var busy by remember { mutableStateOf(false) }
    fun answer(slots: List<String>) {
        busy = true
        scope.launch {
            withContext(Dispatchers.IO) { CoreGoalActions.start(context, dismissedTrainingWorkouts(context), slots) }
            busy = false
            onChanged()
        }
    }
    ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            Text(StudioText.t("Your daily goals"), style = Forge.type.headline, color = colors.text)
            Text(StudioText.t("Suggested from your last four weeks, a little above your usual. Untick what you don't want."),
                 style = Forge.type.footnote, color = colors.textSecondary)
            board.start.forEach { item ->
                val on = item.slot !in off
                CheckLine(item.text, item.usual, on) { off = if (on) off + item.slot else off - item.slot }
            }
            val kept = board.start.map { it.slot }.filter { it !in off }
            ForgeCardButtons(StudioText.t("Set these goals"), StudioText.t("Later"), busy = busy,
                             onSecond = { answer(emptyList()) }) { if (kept.isNotEmpty()) answer(kept) }
        }
    }
}

/** One choice with a round check, its whole row the target. */
@Composable
private fun CheckLine(title: String, detail: String?, on: Boolean, onToggle: () -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).semantics { selected = on }
            .clickable(role = Role.Checkbox, onClick = onToggle),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(if (on) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, contentDescription = null,
             tint = if (on) colors.accent else colors.textTertiary, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(ForgeMetrics.space3))
        Column(Modifier.weight(1f)) {
            Text(title, style = Forge.type.body, color = colors.text)
            detail?.let { Text(it, style = Forge.type.caption, color = colors.textSecondary) }
        }
    }
}

private val GoalFormSaver = Saver<CoreGoalActions.Form?, String>(
    save = { it?.json() }, restore = { CoreGoalActions.form(org.json.JSONObject(it)) })

/**
 * The editor of an own daily goal (iOS `GoalActionEditorView`): what it asks for, how long and on which days, whether it
 * is a ring and which long-term goals it serves. [id] null sets a new one.
 */
@Composable
internal fun OwnDailyGoalPage(id: String?, onBack: () -> Unit, onSaved: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var editor by remember { mutableStateOf<CoreGoalActions.Editor?>(null) }
    // What was entered outlives the app being put away by the system.
    var form by rememberSaveable(stateSaver = GoalFormSaver) { mutableStateOf<CoreGoalActions.Form?>(null) }
    var read by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var choosingSport by remember { mutableStateOf(false) }
    LaunchedEffect(id) {
        editor = withContext(Dispatchers.IO) { CoreGoalActions.editor(context, dismissedTrainingWorkouts(context), id) }
        if (form == null) form = editor?.form
        read = true
    }
    BackHandler(onBack = onBack)
    val colors = Forge.colors
    val habits = journalHabits()
    SettingsColumn {
        PageTitle(if (id == null) StudioText.t("New daily goal") else StudioText.t("Edit daily goal"), onBack)
        val loaded = editor
        val f = form
        if (loaded == null || f == null) {
            if (!read) ForgePageLoading()
            else Text(stringResource(R.string.forge_goals_unavailable), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
            return@SettingsColumn
        }
        ForgeTitledCard(title = null, blurb = null) {
            OutlinedTextField(f.title, { form = f.copy(title = it) }, Modifier.fillMaxWidth(), singleLine = true,
                              label = { Text(StudioText.t("Name")) }, colors = forgeFieldColors())
            Spacer(Modifier.height(ForgeMetrics.space3))
            listOf("steps" to "Steps", "workout" to "Workout", "sleep" to "Sleep", "calories" to "Calories", "manual" to "Manual")
                .forEach { (kind, name) ->
                    ChoiceLine(StudioText.t(name), f.kind == kind) { form = f.copy(kind = kind) }
                }
        }
        ForgeTitledCard(title = null, blurb = null) {
            when (f.kind) {
                "steps" -> {
                    SettingRow(stringResource(R.string.forge_goals_steps_value, NumberFormat.getIntegerInstance().format(f.steps))) {
                        Stepper("", onMinus = { form = f.copy(steps = (f.steps - 500).coerceAtLeast(1_000)) },
                                onPlus = { form = f.copy(steps = (f.steps + 500).coerceAtMost(50_000)) })
                    }
                    GoalNote("Read from your daily step total — strap or Health, whichever your source preference resolves to. An estimate, not an exact count.")
                }
                "sleep" -> SettingRow(stringResource(R.string.forge_goals_hours_value,
                                                     NumberFormat.getNumberInstance().apply { minimumFractionDigits = 1; maximumFractionDigits = 1 }
                                                         .format(f.sleepHours))) {
                    Stepper("", onMinus = { form = f.copy(sleepHours = (f.sleepHours - 0.5).coerceAtLeast(4.0)) },
                            onPlus = { form = f.copy(sleepHours = (f.sleepHours + 0.5).coerceAtMost(12.0)) })
                }
                "calories" -> {
                    SettingRow(stringResource(R.string.forge_goals_kcal_value, NumberFormat.getIntegerInstance().format(f.activeKcal))) {
                        Stepper("", onMinus = { form = f.copy(activeKcal = (f.activeKcal - 50).coerceAtLeast(100)) },
                                onPlus = { form = f.copy(activeKcal = (f.activeKcal + 50).coerceAtMost(2_000)) })
                    }
                    GoalNote("Checked against Forge's own active-energy estimate, not a measured figure.")
                }
                "workout" -> {
                    ForgeLinkRow(StudioText.t("Activity"),
                                 if (f.workout.isEmpty()) StudioText.t("Any workout")
                                 else loaded.sports.firstOrNull { it.id == f.workout }?.name ?: f.workout) { choosingSport = true }
                    RowDivider()
                    ForgeToggleRow(StudioText.t("Minimum duration"), detail = null, checked = f.hasMinimum) { form = f.copy(hasMinimum = it) }
                    if (f.hasMinimum) SettingRow(StudioText.t("%lld minutes", f.minimumMinutes)) {
                        Stepper("", onMinus = { form = f.copy(minimumMinutes = (f.minimumMinutes - 5).coerceAtLeast(5)) },
                                onPlus = { form = f.copy(minimumMinutes = (f.minimumMinutes + 5).coerceAtMost(240)) })
                    }
                }
                else -> {
                    ForgeToggleRow(StudioText.t("Tick off from the journal"), detail = null, checked = f.fromJournal) {
                        form = f.copy(fromJournal = it)
                    }
                    if (f.fromJournal) {
                        Text(StudioText.t("Journal entry"), style = Forge.type.footnote, color = colors.textSecondary)
                        HabitPicker(habits, f.journalQuestion.ifEmpty { null }, f.journalWantsYes,
                                    onKey = { form = f.copy(journalQuestion = it) },
                                    onWantsYes = { form = f.copy(journalWantsYes = it) })
                        GoalNote(if (f.journalWantsYes) "Done the day you log it with yes." else "Done the day you log it with no.")
                    } else {
                        GoalNote("If it is still open the next day, Forge asks whether you did it.")
                    }
                }
            }
        }
        if (f.kind != "manual" && (f.kind != "workout" || f.hasMinimum)) {
            ForgeTitledCard(title = null, blurb = null) {
                ForgeToggleRow(StudioText.t("Show as a ring"),
                               StudioText.t("Up to three daily goals are rings; the others are counted below them."),
                               f.showsAsRing) { form = f.copy(showsAsRing = it) }
            }
        }
        ForgeTitledCard(title = stringResource(R.string.forge_goals_how_long), blurb = null) {
            Segmented(listOf("ongoing", "untilDate", "todayOnly"), f.runs,
                      label = {
                          stringResource(when (it) {
                              "untilDate" -> R.string.forge_goals_until_date
                              "todayOnly" -> R.string.forge_goals_today_only
                              else -> R.string.forge_goals_ongoing
                          })
                      },
                      onSelect = {
                          form = f.copy(runs = it, endsOn = f.endsOn?.takeIf { day -> day > LocalDate.now().toString() }
                              ?: LocalDate.now().plusMonths(1).toString())
                      })
            if (f.runs == "untilDate") {
                RowDivider()
                val day = f.endsOn ?: LocalDate.now().plusMonths(1).toString()
                ForgeLinkRow(stringResource(R.string.forge_goals_last_day), shownDay(day)) {
                    pickDay(context, day, fromToday = true) { form = f.copy(endsOn = it) }
                }
            }
        }
        ForgeTitledCard(title = StudioText.t("Schedule"), blurb = null) {
            ForgeToggleRow(StudioText.t("Every day"), detail = null, checked = f.daily) { form = f.copy(daily = it) }
            if (!f.daily) WeekdayRow(f.weekdays) { form = f.copy(weekdays = it) }
        }
        if (loaded.goals.isNotEmpty()) {
            ForgeTitledCard(title = StudioText.t("Supports goals"), blurb = null) {
                loaded.goals.forEach { goal ->
                    val on = goal.id in f.goalIds
                    CheckLine(goal.title, null, on) { form = f.copy(goalIds = if (on) f.goalIds - goal.id else f.goalIds + goal.id) }
                }
                GoalAction(StudioText.t("Use local suggestions"), colors.accent) {
                    scope.launch {
                        val found = withContext(Dispatchers.IO) { CoreGoalActions.suggestedGoals(f) }
                        form = form?.let { it.copy(goalIds = (it.goalIds + found).distinct()) }
                    }
                }
            }
        }
        if (failed) Text(stringResource(R.string.forge_goals_unavailable), style = Forge.type.footnote,
                         color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
        val canSave = f.canSave
        Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.innerRadius))
                .background(if (canSave) colors.accentFill else colors.inset)
                .clickable(enabled = canSave && !busy, role = Role.Button) {
                    // A second tap while it is written would store a second goal.
                    busy = true
                    failed = false
                    scope.launch {
                        val ok = withContext(Dispatchers.IO) { CoreGoalActions.save(id, f).ok }
                        busy = false
                        if (ok) onSaved() else failed = true
                    }
                }.padding(vertical = 14.dp), contentAlignment = Alignment.Center) {
            Text(stringResource(R.string.forge_goals_save), style = Forge.type.headline,
                 color = if (canSave) colors.onAccentFixed else colors.textTertiary)
        }
        if (id != null) {
            ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
                GoalAction(StudioText.t("Delete daily goal"), ForgeTokens.Color.systemRed.resolve()) {
                    scope.launch {
                        val ok = withContext(Dispatchers.IO) { CoreGoalActions.delete(id).ok }
                        if (ok) onSaved() else failed = true
                    }
                }
            }
        }
        if (choosingSport) AlertDialog(
            onDismissRequest = { choosingSport = false },
            title = { Text(StudioText.t("Activity")) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    ChoiceLine(StudioText.t("Any workout"), f.workout.isEmpty()) { choosingSport = false; form = f.copy(workout = "") }
                    loaded.sports.forEach { sport ->
                        ChoiceLine(sport.name, sport.id == f.workout) { choosingSport = false; form = f.copy(workout = sport.id) }
                    }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { choosingSport = false }) { Text(stringResource(R.string.forge_cancel)) } },
        )
    }
}

/** A line of small print under a control. */
@Composable
private fun GoalNote(key: String) {
    Text(StudioText.t(key), style = Forge.type.caption, color = Forge.colors.textTertiary,
         modifier = Modifier.padding(top = ForgeMetrics.space1))
}

@Composable
private fun ChoiceLine(name: String, on: Boolean, onPick: () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = ForgeMetrics.minHitTarget).semantics { selected = on }
            .clickable(role = Role.RadioButton, onClick = onPick),
        verticalAlignment = Alignment.CenterVertically) {
        Text(name, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
        if (on) Icon(Icons.Rounded.CheckCircle, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(20.dp))
    }
}

/** Calendar weekdays as iOS stores them (1 Sunday to 7 Saturday), shown from Monday. */
@Composable
private fun WeekdayRow(chosen: List<Int>, onChange: (List<Int>) -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        listOf(2, 3, 4, 5, 6, 7, 1).forEach { weekday ->
            val on = weekday in chosen
            val day = DayOfWeek.of(if (weekday == 1) 7 else weekday - 1)
            val full = day.getDisplayName(TextStyle.FULL, Locale.getDefault())
            // The whole seventh of the row takes the tap, not only the circle.
            Box(Modifier.weight(1f).heightIn(min = 48.dp)
                    .clickable(role = Role.Checkbox) { onChange(if (on) chosen - weekday else chosen + weekday) }
                    .semantics { contentDescription = full; selected = on },
                contentAlignment = Alignment.Center) {
                Box(Modifier.size(40.dp).clip(CircleShape).background(if (on) colors.accentFill else colors.inset), contentAlignment = Alignment.Center) {
                    Text(day.getDisplayName(TextStyle.NARROW, Locale.getDefault()), style = Forge.type.subhead,
                         color = if (on) colors.onAccentFixed else colors.textSecondary, modifier = Modifier.clearAndSetSemantics { })
                }
            }
        }
    }
}

internal fun shownDay(day: String): String = runCatching {
    LocalDate.parse(day).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.getDefault()))
}.getOrDefault(day)

internal fun pickDay(context: android.content.Context, day: String, fromToday: Boolean, onPick: (String) -> Unit) {
    val d = runCatching { LocalDate.parse(day) }.getOrDefault(LocalDate.now())
    DatePickerDialog(context, { _, y, m, dayOfMonth -> onPick(LocalDate.of(y, m + 1, dayOfMonth).toString()) },
                     d.year, d.monthValue - 1, d.dayOfMonth)
        .apply { if (fromToday) datePicker.minDate = System.currentTimeMillis() }.show()
}

/**
 * Which goals a workout served (iOS `GoalWorkoutAttributionSheet`): asked for the newest workout that fits a goal, and
 * from a goal's journey to change an earlier answer.
 */
@Composable
internal fun WorkoutPlacementDialog(key: String, onDismiss: () -> Unit, onChanged: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val colors = Forge.colors
    var placement by remember { mutableStateOf<CoreGoalActions.Placement?>(null) }
    var chosen by remember { mutableStateOf(emptySet<String>()) }
    LaunchedEffect(key) {
        val found = withContext(Dispatchers.IO) { CoreGoalActions.placement(context, dismissedTrainingWorkouts(context), key) }
        if (found == null) { onDismiss(); return@LaunchedEffect }
        chosen = found.goals.filter { it.selected }.map { it.id }.toSet()
        placement = found
    }
    val p = placement ?: return
    fun place(goals: List<String>) {
        scope.launch {
            withContext(Dispatchers.IO) { CoreGoalActions.place(context, dismissedTrainingWorkouts(context), key, goals) }
            onDismiss()
            onChanged()
        }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(StudioText.t("Link activity")) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Text(p.sport, style = Forge.type.headline, color = colors.text)
                Text(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT).withLocale(Locale.getDefault())
                         .format(Instant.ofEpochSecond(p.startTs).atZone(ZoneId.systemDefault())),
                     style = Forge.type.footnote, color = colors.textTertiary)
                Spacer(Modifier.height(ForgeMetrics.space3))
                Text(StudioText.t("Supports goals"), style = Forge.type.footnote, color = colors.textSecondary)
                p.goals.forEach { goal ->
                    val on = goal.id in chosen
                    CheckLine(goal.title, null, on) { chosen = if (on) chosen - goal.id else chosen + goal.id }
                }
                TextButton(onClick = { place(emptyList()) }) {
                    Text(StudioText.t("This activity supports none of these"), color = ForgeTokens.Color.systemRed.resolve().legibleText())
                }
            }
        },
        confirmButton = {
            TextButton(enabled = chosen.isNotEmpty(), onClick = { place(p.goals.map { it.id }.filter { it in chosen }) }) {
                Text(stringResource(R.string.forge_goals_save))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_cancel)) } },
    )
}
