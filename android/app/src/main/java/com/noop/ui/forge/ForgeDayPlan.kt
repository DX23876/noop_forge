package com.noop.ui.forge

import android.Manifest
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.noop.core.CoreDayPlan
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.notif.DayPlanReminder
import com.noop.ui.Palette
import com.noop.ui.TimeChip
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.TextStyle
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/*
 * What the wearer plans for a day themselves (iOS `ForgeDayPlanSheet`). Which days a plan falls on, what a change from a day on
 * means and when it reminds is the core's (`DayPlan`).
 *
 * Analysis migration required: no.
 */

/** What the sheet opens with: a time for a new plan, or a plan on one of its days. */
internal sealed interface DayPlanTarget {
    data class New(val at: Long) : DayPlanTarget
    data class Plan(val planId: String, val day: String, val repeats: Boolean) : DayPlanTarget
}

private fun reminderText(minutes: Int): String = when (minutes) {
    0 -> StudioText.t("At the time")
    1_440 -> StudioText.t("The day before")
    else -> StudioText.t("%@ before", durationWords(minutes.toDouble()))
}

/** Something to plan for later today or another day: what, when, how often and whether to be reminded. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ForgeDayPlanSheet(target: DayPlanTarget, onChanged: () -> Unit, onTraining: () -> Unit, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val zone = ZoneId.systemDefault()
    val plan = target as? DayPlanTarget.Plan
    var stored by remember(target) { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(target) {
        plan?.let {
            stored = CoreDayPlan.get(context, it.planId)
            if (stored == null) {
                android.widget.Toast.makeText(context, StudioText.t("This could not be read."), android.widget.Toast.LENGTH_LONG).show()
                onDismiss()
            }
        }
    }
    // The fields open with what is stored, never with an empty plan that would then be saved over it.
    val row = stored
    if (plan != null && row == null) return

    val start = (target as? DayPlanTarget.New)?.let { Instant.ofEpochSecond(it.at).atZone(zone) }
    var title by remember(target) { mutableStateOf(row?.str("title").orEmpty()) }
    var day by remember(target) { mutableStateOf(plan?.let { LocalDate.parse(it.day) } ?: start!!.toLocalDate()) }
    var minute by remember(target) { mutableIntStateOf(row?.getInt("minute") ?: start!!.let { it.hour * 60 + it.minute }) }
    var duration by remember(target) { mutableStateOf(row?.jsonLong("durationMin")?.toInt()) }
    val storedDays = row?.optJSONArray("weekdays")?.let { a -> List(a.length()) { a.getInt(it) } }.orEmpty().toSet()
    var weekdays by remember(target) { mutableStateOf(storedDays) }
    var repeats by remember(target) { mutableStateOf(if (storedDays.isEmpty()) "once" else if (storedDays.size == 7) "daily" else "days") }
    var end by remember(target) { mutableStateOf(row?.str("endDay")?.let(LocalDate::parse)) }
    var remind by remember(target) { mutableStateOf(if (row == null) 0 else row.jsonLong("remindBefore")?.toInt()) }
    var asksRemove by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    // Read again after a visit to the settings.
    var seen by remember { mutableIntStateOf(0) }
    LifecycleResumeEffect(Unit) { seen += 1; onPauseOrDispose { } }
    val isSilent = remember(seen) { !notificationsOn(context) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { onDismiss() }

    fun remove(onlyThisDay: Boolean) {
        val p = plan ?: return
        scope.launch {
            if (!CoreDayPlan.remove(context, p.planId, p.day, onlyThisDay).ok) { problem = StudioText.t("Not deleted. Your entry is still there."); return@launch }
            DayPlanReminder.refreshSoon(context, changed = true)
            onChanged()
            onDismiss()
        }
    }

    PrivateSheet(StudioText.t(if (plan == null) "Plan something" else "Edit"), onDismiss, enabled = title.isNotBlank() && (repeats != "days" || weekdays.isNotEmpty()), onSave = {
        val chosen = when (repeats) { "daily" -> (1..7).toList(); "days" -> weekdays.sorted(); else -> emptyList() }
        val entry = JSONObject().put("title", title).put("day", day.toString()).put("minute", minute).put("weekdays", JSONArray(chosen))
            .putOpt("durationMin", duration).putOpt("remindBefore", remind).putOpt("endDay", end?.takeIf { repeats != "once" }?.toString())
            .putOpt("id", plan?.planId).putOpt("from", plan?.day)
        if (!CoreDayPlan.save(context, entry).ok) StudioText.t("Not saved. Try again.")
        else {
            DayPlanReminder.refreshSoon(context, changed = true)
            onChanged()
            if (remind != null && needsNotificationPermission(context)) permission.launch(Manifest.permission.POST_NOTIFICATIONS)
            null
        }
    }) {
        problem?.let { MarkedNote(it, warning = true) }
        Field(StudioText.t("What do you plan?"), title, "") { title = it }
        PrivatePart(null) {
            PrivateDay(StudioText.t("Day"), day) { day = it; end = end?.let { last -> maxOf(last, it) } }
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("Time"), Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                TimeChip(minute, StudioText.t("Time")) { minute = it }
            }
        }
        // A length or a lead another phone wrote stays among the choices.
        PrivatePart(StudioText.t("Duration")) {
            PrivateChips(listOf("none" to StudioText.t("Open-ended")) + (listOf(15, 30, 45, 60, 90, 120, 180) + listOfNotNull(duration)).distinct().sorted().map { "$it" to durationWords(it.toDouble()) },
                         duration?.toString() ?: "none") { duration = it?.toIntOrNull() }
        }
        PrivatePart(StudioText.t("Repeat")) {
            PrivateChips(listOf("once" to StudioText.t("Once"), "daily" to StudioText.t("Every day"), "days" to StudioText.t("On these days")), repeats) { repeats = it ?: "once" }
            if (repeats == "days") FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                weekOrder(context).forEach { d ->
                    val full = weekdayName(context, d, TextStyle.FULL_STANDALONE)
                    Row(Modifier.semantics { contentDescription = full }) {
                        PrivateChip(weekdayName(context, d, TextStyle.SHORT_STANDALONE), d in weekdays) { weekdays = if (d in weekdays) weekdays - d else weekdays + d }
                    }
                }
            }
            if (repeats != "once") {
                ForgeToggleRow(StudioText.t("It ends on a day"), null, end != null) { on -> end = if (on) day else null }
                end?.let { last -> PrivateDay(StudioText.t("Last day"), last) { end = maxOf(it, day) } }
            }
        }
        PrivatePart(StudioText.t("Reminder")) {
            PrivateChips(listOf("none" to StudioText.t("No reminder")) + (listOf(0, 10, 30, 60, 1_440) + listOfNotNull(remind)).distinct().sorted().map { "$it" to reminderText(it) },
                         remind?.toString() ?: "none") { remind = it?.toIntOrNull() }
            if (remind != null && isSilent) {
                Text(StudioText.t("Notifications are off"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                ForgeTextAction(StudioText.t("Open Settings")) { openNotificationSettings(context) }
            }
        }
        if (plan == null) ForgeTextAction(StudioText.t("Plan training")) { onDismiss(); onTraining() }
        else if (!asksRemove) ForgeTextAction(StudioText.t("Delete"), tint = Palette.statusCritical) { if (plan.repeats) asksRemove = true else remove(false) }
        else {
            ForgeTextAction(StudioText.t("Only this day"), tint = Palette.statusCritical) { remove(true) }
            ForgeTextAction(StudioText.t("This and all following days"), tint = Palette.statusCritical) { remove(false) }
        }
    }
}

/** What is planned for the days to come, under today's line. A plan that repeats stands here once, with its next day. */
@Composable
internal fun ForgeDayComingUp(plans: List<CoreDayPlan.Occurrence>, onOpen: (CoreDayPlan.Occurrence) -> Unit) {
    val context = LocalContext.current
    ForgeCard(Modifier.fillMaxWidth()) {
        PrivateHeading(StudioText.t("Coming up"))
        plans.forEach { plan ->
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { onOpen(plan) }.heightIn(min = 48.dp),
                horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                Text(plan.title, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.text)
                Text(listOf(PrivateFormat.day(context, plan.at), PrivateFormat.time(context, plan.minute)).joinToString(", "), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
    }
}
