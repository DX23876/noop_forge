package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CorePlanPause
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.CoreTodayStatus
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.legibleText
import com.noop.ui.forge.studio.StudioReminderScheduler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * A pause of the training and the way back (iOS `PlanPauseModel`), for its page and for the last step of the status sheet. What
 * follows from it is the core's (`plan.pause.*`); this holds the form and the way back from the last change. The reason is a
 * health note: it stays on this page and never reaches a notification, a picture or the plan's file.
 *
 * Analysis migration required: no.
 */
internal class PlanPauseModel(private val context: Context, private val scope: CoroutineScope) {
    var answer by mutableStateOf<CoreAnswer?>(null)
    var preview by mutableStateOf<JSONObject?>(null)
    var refusal by mutableStateOf<String?>(null)
    var busy by mutableStateOf(false)
    var undo by mutableStateOf<(() -> Unit)?>(null)

    var reason by mutableStateOf<String?>(null)
    var parts by mutableStateOf<Set<String>>(emptySet())
    var seeDoctor by mutableStateOf(false)
    var from by mutableStateOf<LocalDate>(LocalDate.now())
    var back by mutableStateOf<LocalDate?>(null)

    val json: JSONObject? get() = answer?.json
    val state: JSONObject? get() = json?.optJSONObject("state")
    val phase: String? get() = state?.str("phase")
    private val pause: JSONObject? get() = state?.optJSONObject("pause")

    val draft: CorePlanPause.Pause?
        get() = reason?.let {
            CorePlanPause.Pause(it, from.toString(), back?.toString(), parts.sorted().takeIf { p -> reason == "injured" && p.isNotEmpty() },
                                seeDoctor.takeIf { reason == "ill" })
        }

    suspend fun load() { answer = CorePlanPause.read(context, planDemo(context, "demo_planpause")) }

    /** What the pause in the form would do; nothing is written. */
    suspend fun look() {
        val given = draft ?: run { preview = null; return }
        val out = CorePlanPause.preview(context, given)
        refusal = said(out)
        preview = out.json.takeIf { refusal == null }
    }

    fun begin(onDone: () -> Unit) {
        val given = draft ?: return
        change({ CorePlanPause.set(context, given) }) { out ->
            out.optJSONObject("state")?.optJSONObject("pause")?.str("id")?.let { id -> undo = { change({ CorePlanPause.undo(context, id) }) } }
            onDone()
        }
    }

    fun end(cleared: Boolean) {
        val p = pause ?: return
        change({ CorePlanPause.end(context, p.optString("id"), cleared = cleared) }) { undo = again(p) }
    }

    /** Takes the pause back altogether, as if it had never been set. */
    fun remove() {
        val p = pause ?: return
        change({ CorePlanPause.undo(context, p.optString("id")) }) { undo = again(p) }
    }

    /** The pause as it stood before the last change, set again. */
    private fun again(p: JSONObject): () -> Unit = {
        change({ CorePlanPause.set(context, CorePlanPause.Pause(p.optString("reason"), p.str("from"), p.str("back"), p.optJSONArray("parts").strings().ifEmpty { null },
                                                               p.optBoolean("seeDoctor")), id = p.optString("id")) })
    }

    private fun change(write: suspend () -> CoreAnswer, then: (JSONObject) -> Unit = {}) {
        if (busy) return
        scope.launch {
            busy = true
            val out = write()
            refusal = said(out)
            val json = out.json
            if (refusal == null && json != null) {
                answer = out
                preview = null
                undo = null
                then(json)
                ActivityStatusRevision.bump()
                runCatching { StudioReminderScheduler.replanIfChanged(context) }
            }
            busy = false
        }
    }

    private fun said(out: CoreAnswer): String? = when {
        out.json == null -> out.refusalText ?: StudioText.t("This could not be saved. Please try again.")
        out.json.str("refusal") != null -> out.json.str("refusalText")
        else -> null
    }

    companion object { const val DAYS_BACK = 60L }
}

@Composable
internal fun ForgePlanPausePage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val model = remember { PlanPauseModel(context, scope) }
    LaunchedEffect(Unit) { model.load() }
    ForgePlainPage(MoreDest.PlanPause.pageTitle(), onBack) {
        val json = model.json
        when {
            json == null -> ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (model.answer == null) ForgeShown.Loading(3) else ForgeShown.Failed { model.answer = null; scope.launch { model.load() } })
            }
            model.phase != null && model.phase != "over" -> PlanPauseStanding(model, json)
            else -> {
                ForgePagePhoto(com.noop.R.drawable.msg_pause_boots_waiting, height = 150.dp)
                ForgeQuietText(if (json.optBoolean("followed")) json.optString("explainText") else StudioText.t("You follow no plan. During a pause the app suggests no training."))
                PlanPauseForm(model, json)
                model.undo?.let { ForgeTextAction(StudioText.t("Undo"), Forge.colors.trainingAccent, it) }
            }
        }
    }
}

/** The pause as it stands: since when, until when, what the plan does meanwhile and the way out (iOS `PlanPauseStanding`). */
@Composable
internal fun PlanPauseStanding(model: PlanPauseModel, json: JSONObject) {
    val pause = model.state?.optJSONObject("pause") ?: return
    val doctor = pause.optBoolean("seeDoctor")
    val names = json.optJSONObject("partTexts")
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(json.str("headText").orEmpty(), Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
                json.str("reasonText")?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
                val parts = pause.optJSONArray("parts").strings()
                if (parts.isNotEmpty()) Text(parts.joinToString(", ") { names?.str(it) ?: it }, style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
            FollowLines(json)
            model.refusal?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
            if (model.phase == "paused") {
                PlanSolidButton(json.optString(if (doctor) "clearedText" else "backText"), "figure.walk", busy = model.busy) { model.end(cleared = doctor) }
            }
            val undo = model.undo
            if (undo != null) ForgeTextAction(StudioText.t("Undo"), Forge.colors.trainingAccent, undo)
            else if (model.phase != "wayBack") ForgeTextAction(json.optString("undoText"), Forge.colors.trainingAccent) { model.remove() }
        }
    }
}

@Composable
private fun FollowLines(json: JSONObject) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        json.optJSONArray("follows").strings().forEach { Text(it, style = Forge.type.body, color = Forge.colors.text) }
        json.str("unknownText")?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
        json.str("noteText")?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
    }
}

/** Why, since when, until when, and what follows from it before anything is written. The status sheet has asked for the reason and the days already ([asksAll] false). */
@Composable
internal fun PlanPauseForm(model: PlanPauseModel, json: JSONObject, asksAll: Boolean = true, onDone: () -> Unit = {}) {
    LaunchedEffect(model.draft) { model.look() }
    if (asksAll) Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        PlanHeading(StudioText.t("Why do you pause?"))
        val names = json.optJSONObject("reasonTexts")
        PlanChipGrid(json.optJSONArray("reasons").strings(), 2) { r, m -> PlanChip(names?.str(r) ?: r, model.reason == r, m) { model.reason = r } }
    }
    if (model.reason == "injured") Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        PlanHeading(json.optString("areasText"))
        val names = json.optJSONObject("partTexts")
        PlanChipGrid(json.optJSONArray("parts").strings(), 2) { p, m ->
            PlanChip(names?.str(p) ?: p, p in model.parts, m) { model.parts = if (p in model.parts) model.parts - p else model.parts + p }
        }
        ForgeQuietText(StudioText.t("Choose none if you cannot train at all."))
    }
    if (model.reason == "ill") ForgeCard(Modifier.fillMaxWidth()) { SwitchRow(json.optString("askDoctorText"), model.seeDoctor) { model.seeDoctor = it } }
    if (asksAll && model.reason != null) ForgeCard(Modifier.fillMaxWidth()) {
        val today = LocalDate.now()
        DayRow(StudioText.t("First day off"), model.from, today.minusDays(PlanPauseModel.DAYS_BACK), today.plusYears(1)) { day ->
            model.from = day
            model.back?.let { if (!it.isAfter(day)) model.back = day.plusDays(1) }
        }
        // With fever or chest complaints nobody is told a day to come back.
        if (!(model.reason == "ill" && model.seeDoctor)) {
            SwitchRow(json.optString("openEndText"), model.back == null) { open -> model.back = if (open) null else maxOf(today, model.from).plusDays(3) }
            model.back?.let { back -> DayRow(StudioText.t("First day back"), back, model.from.plusDays(1), today.plusYears(1)) { model.back = it } }
        }
    }
    val preview = model.preview
    if (preview != null) ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (preview.str("doctorText") == null) PlanHeading(StudioText.t("What follows from this"))
            FollowLines(preview)
            model.refusal?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
            PlanSolidButton(if (json.optBoolean("followed")) StudioText.t("Pause the plan") else json.optString("titleText"), "pause.fill", busy = model.busy) { model.begin(onDone) }
        }
    } else model.refusal?.let { ForgeCard(Modifier.fillMaxWidth()) { Text(it, style = Forge.type.body, color = Forge.colors.text) } }
}

@Composable
private fun SwitchRow(title: String, on: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Switch) { onChange(!on) }.semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(title, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
        Switch(checked = on, onCheckedChange = onChange)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DayRow(title: String, day: LocalDate, first: LocalDate, last: LocalDate, onPick: (LocalDate) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { open = true }.semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(title, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
        Text(day.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)), style = Forge.type.body, color = Forge.colors.trainingAccent.legibleText())
    }
    if (open) {
        fun millis(d: LocalDate) = d.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val state = rememberDatePickerState(initialSelectedDateMillis = millis(day), selectableDates = object : SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis in millis(first)..millis(last)
        })
        DatePickerDialog(onDismissRequest = { open = false }, confirmButton = {
            TextButton(onClick = {
                state.selectedDateMillis?.let { onPick(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                open = false
            }) { Text(StudioText.t("Done")) }
        }) { DatePicker(state) }
    }
}

/** Whether the status just set leaves something to ask about the plan (iOS `PlanPauseStep.asks`). */
internal suspend fun planPauseAsks(context: Context, status: String): Boolean {
    val json = CorePlanPause.peek(context).json ?: return false
    val paused = json.optJSONObject("state")?.str("phase") == "paused"
    return if (status == "active") paused else !paused && json.optBoolean("followed")
}

/** The last step of the status sheet while a plan is followed: "And your plan?" (iOS `PlanPauseStep`). */
@Composable
internal fun PlanPauseStep(status: String, onDone: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val model = remember { PlanPauseModel(context, scope) }
    LaunchedEffect(Unit) {
        if (status != "active") {
            model.reason = when (status) { "sick" -> "ill"; "injured" -> "injured"; else -> "travelling" }
            withContext(Dispatchers.IO) { CoreTodayStatus.activity() }?.validUntil?.let { model.back = Instant.ofEpochSecond(it).atZone(ZoneId.systemDefault()).toLocalDate() }
        }
        model.answer = CorePlanPause.peek(context)
    }
    Text(StudioText.t("And your plan?"), Modifier.semantics { heading() }, style = Forge.type.title2, color = Forge.colors.text)
    val json = model.json ?: run {
        ForgeStateLine(if (model.answer == null) ForgeShown.Loading(3) else ForgeShown.Failed { scope.launch { model.answer = CorePlanPause.peek(context) } })
        return
    }
    if (status == "active") {
        if (model.phase != null) PlanPauseStanding(model, json)
        // A pause that stays keeps its status: the core sets it again when the pause is read.
        ForgeTextAction(StudioText.t(if (model.phase == "paused") "Keep the pause" else "Done"), Forge.colors.trainingAccent) {
            scope.launch { CorePlanPause.read(context); ActivityStatusRevision.bump(); onDone() }
        }
    } else {
        ForgeQuietText(json.optString("explainText"))
        PlanPauseForm(model, json, asksAll = false, onDone = onDone)
        ForgeTextAction(StudioText.t("Leave the plan as it is"), Forge.colors.trainingAccent, onDone)
    }
}
