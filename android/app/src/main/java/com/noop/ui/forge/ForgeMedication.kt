package com.noop.ui.forge

import android.Manifest
import android.content.Context
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.NotificationsOff
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.RemoveCircleOutline
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.noop.core.CoreAnswer
import com.noop.core.CoreMedications
import com.noop.core.CoreShadow
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.notif.MedicationReminder
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.TextStyle
import kotlinx.coroutines.launch
import org.json.JSONObject

/** The plus sign before a count of further doses (a sign, not a text). */
private const val MORE_SIGN = "+"

/** "Hide names in the plus", the iPhone's key (`MedicationFormat.hideNamesKey`). */
internal object MedicationPrefs {
    private const val HIDE = "medication.hideNames"
    fun hidesNames(context: Context): Boolean = NoopPrefs.of(context).getBoolean(HIDE, false)
    fun setHidesNames(context: Context, on: Boolean) = NoopPrefs.of(context).edit().putBoolean(HIDE, on).apply()
}

private sealed interface MedicationAsk {
    data class Edit(val medication: JSONObject?) : MedicationAsk
    data object TakeOver : MedicationAsk
}

/**
 * The medication plan (`CoreMedications`): what is to be taken today, the week behind it, and the list itself. A reminder and a tick
 * list, no advice: what it is and is not stands on the page in the core's words. Opened behind its switch and its lock; the coach never
 * gets any of it and the reminder never says a name.
 *
 * Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeMedicationPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var state by remember { mutableStateOf<JSONObject?>(null) }
    // Newest first, as the core gives them.
    var days by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var journal by remember { mutableStateOf<JSONObject?>(null) }
    var failed by remember { mutableStateOf(false) }
    var turn by remember { mutableIntStateOf(0) }
    var chosen by rememberSaveable { mutableStateOf<String?>(null) }
    var ask by remember { mutableStateOf<MedicationAsk?>(null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var hides by remember { mutableStateOf(MedicationPrefs.hidesNames(context)) }
    var allowed by remember { mutableStateOf(true) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed = notificationsOn(context) }

    ReadsOffers("medication.journal")
    // Back from the phone's settings, or on a new day: read again.
    LifecycleResumeEffect(Unit) {
        allowed = notificationsOn(context)
        turn++
        onPauseOrDispose { }
    }
    LaunchedEffect(turn) {
        if (turn == 0) return@LaunchedEffect
        val now = CoreMedications.state(context).json
        val week = now?.let { CoreMedications.days(context, it.getString("today"), 7).rows }
        // What was read before stays on the page.
        failed = week == null && state == null
        if (now != null && week != null) { days = week.jsonItems(); state = now }
        CoreMedications.journal(context, CoreShadow.languageTag(context)).json?.let { journal = it }
    }
    /** After anything was written: the reminders follow, the page reads again and the system's question comes once. */
    val written: (CoreAnswer, Boolean) -> String? = { said, reminds ->
        if (said.ok) {
            MedicationReminder.refreshSoon(context)
            turn++
            if (reminds && needsNotificationPermission(context)) permission.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
        said.problem()
    }

    ForgePlainPage(MoreDest.Medication.pageTitle(), onBack) {
        val now = state
        val list = now?.optJSONArray("medications").jsonItems()
        val found = journal?.optJSONArray("items").jsonItems()

        // The journal's medicines, offered by itself once; after that the line keeps the way open.
        @Composable
        fun Offer() {
            val words = journal ?: return
            if (found.isNotEmpty()) ForgeOfferCard("medication.journal", words.getString("title"), found.joinToString(", ") { foundName(it) } + "\n" + words.getString("text"),
                                                   words.getString("takeText"), words.getString("noText")) { ask = MedicationAsk.TakeOver }
        }
        @Composable
        fun JournalLine() {
            if (found.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                HubRow(Icons.AutoMirrored.Rounded.MenuBook, Forge.colors.textSecondary, StudioText.t("Medicines from your journal"), found.joinToString(", ") { foundName(it) }) {
                    ask = MedicationAsk.TakeOver
                }
            }
        }

        when {
            failed -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { turn++ }) }
            now == null -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(3)) }
            list.isEmpty() -> {
                ForgePagePhoto(com.noop.R.drawable.msg_medication_glass, height = 150.dp)
                Text(StudioText.t("Your medicines with their times. Forge reminds you and you tick what you took."), style = Forge.type.body, color = Forge.colors.text)
                ForgeCardButtons(StudioText.t("Add a medicine")) { ask = MedicationAsk.Edit(null) }
                Offer()
                JournalLine()
                MedicationScope(now)
            }
            else -> {
                val today = now.getString("today")
                if (!allowed && list.any { it.optBoolean("remind") }) ForgeCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                        Text(StudioText.t("Forge cannot remind you while notifications are off. Ticking works all the same."), style = Forge.type.body, color = Forge.colors.text)
                        ForgeCardButtons(StudioText.t("Open settings")) { openNotificationSettings(context) }
                    }
                }
                Offer()
                val shown = days.firstOrNull { it.getString("day") == chosen } ?: days.firstOrNull()
                MedicationWeek(days.reversed(), shown?.getString("day"), today) { chosen = it }
                if (shown != null) MedicationDay(shown, today, now.optJSONObject("next"), busy) { dose, word ->
                    busy = true
                    scope.launch {
                        problem = written(CoreMedications.answer(context, listOf(doseOf(dose)), word), false)
                        busy = false
                    }
                }
                problem?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.text) }
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { LibrarySectionTitle(StudioText.t("Your list")) }
                    ForgeTextAction(StudioText.t("Add")) { ask = MedicationAsk.Edit(null) }
                }
                ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                    Column { list.forEachIndexed { i, m -> if (i > 0) HubDivider(ForgeMetrics.space4); MedicationRow(m) { ask = MedicationAsk.Edit(m) } } }
                }
                JournalLine()
                ForgeCard(Modifier.fillMaxWidth()) {
                    ForgeToggleRow(StudioText.t("Hide names in the plus"),
                                   StudioText.t("What is due stands there without its name. While this page is locked it does not stand there at all."), hides) {
                        hides = it
                        MedicationPrefs.setHidesNames(context, it)
                    }
                }
                MedicationScope(now)
            }
        }
    }

    when (val open = ask) {
        is MedicationAsk.Edit -> MedicationEditor(open.medication, { ask = null }, { id -> written(CoreMedications.delete(context, id), false) }) { entry ->
            written(CoreMedications.save(context, entry), entry.optBoolean("remind"))
        }
        MedicationAsk.TakeOver -> journal?.let { words ->
            MedicationTakeOver(words, { ask = null }) { found, entry -> written(CoreMedications.takeOver(context, found, entry), true) }
        }
        null -> Unit
    }
}

@Composable
private fun MedicationScope(state: JSONObject) = Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
    listOf(state.getString("scopeText"), StudioText.t("Your coach never sees this page. A backup holds it, an export only if you say so."))
        .forEach { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
}

/** The last seven days, each with its doses as marks. A tap opens the day, so a tick can be made up for. */
@Composable
private fun MedicationWeek(days: List<JSONObject>, shown: String?, today: String, onChoose: (String) -> Unit) = ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space2) {
    val context = LocalContext.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        days.forEach { d ->
            val day = d.getString("day")
            val doses = d.optJSONArray("doses").jsonItems()
            val says = dayTitle(context, day, today) + ", " + if (doses.isEmpty()) StudioText.t("Nothing planned")
                else StudioText.t("%lld of %lld taken", doses.count { it.getString("state") == "taken" }, doses.size)
            Column(Modifier.weight(1f).heightIn(min = 48.dp).clip(RoundedCornerShape(ForgeMetrics.controlRadius)).background(if (day == shown) Forge.colors.inset else androidx.compose.ui.graphics.Color.Transparent)
                       .selectable(day == shown, role = Role.Button) { onChoose(day) }.clearAndSetSemantics { contentDescription = says }.padding(vertical = ForgeMetrics.space2),
                   horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Text(weekdayName(context, weekdayOf(day), TextStyle.SHORT_STANDALONE), style = Forge.type.footnote, maxLines = 1,
                     color = if (day == shown) Forge.colors.text else Forge.colors.textSecondary)
                doses.take(4).forEach { MedicationMark(it.getString("state"), 16.dp) }
                if (doses.size > 4) Text(MORE_SIGN + (doses.size - 4), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
        }
    }
}

@Composable
private fun MedicationDay(day: JSONObject, today: String, next: JSONObject?, busy: Boolean, onAnswer: (JSONObject, CoreMedications.Answer) -> Unit) {
    val context = LocalContext.current
    val doses = day.optJSONArray("doses").jsonItems()
    PrivateHeading(dayTitle(context, day.getString("day"), today))
    if (doses.isEmpty()) {
        // For today also when the next one is, if one is planned in the next two weeks.
        ForgeQuietText(if (day.getString("day") != today || next == null) StudioText.t("Nothing planned")
                       else StudioText.t("Nothing planned today. Next on %@, %@.", weekdayName(context, weekdayOf(next.getString("day")), TextStyle.FULL_STANDALONE),
                                         PrivateFormat.time(context, next.getInt("minute"))))
    } else ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        Column {
            doses.forEachIndexed { i, dose ->
                if (i > 0) HubDivider(54.dp)
                MedicationDoseRow(dose.getString("name"), doseLine(context, dose), dose.getString("state"), busy) { onAnswer(dose, it) }
            }
        }
    }
    MedicationLateLine(day.str("lateText"))
}

/** Under doses of which one is late: who knows what to do then, in the core's words. */
@Composable
internal fun MedicationLateLine(words: String?) {
    words?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
}

/**
 * One dose: the circle ticks it, the word beside it skips it or takes the answer back. An open one of the past looks open, not wrong:
 * nothing here is red.
 */
@Composable
internal fun MedicationDoseRow(title: String, line: String, state: String, busy: Boolean, onAnswer: (CoreMedications.Answer) -> Unit) {
    val open = state == "open"
    Row(Modifier.fillMaxWidth().padding(end = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).heightIn(min = 48.dp)
                .clickable(enabled = !busy, role = Role.Button, onClickLabel = StudioText.t(if (open) "Marks it as taken" else "Takes the answer back")) {
                    onAnswer(if (open) CoreMedications.Answer.taken else CoreMedications.Answer.open)
                }.padding(start = ForgeMetrics.space4, top = 10.dp, bottom = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
            MedicationMark(state, 26.dp)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                Text(line, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
        Box(Modifier.widthIn(min = 48.dp).heightIn(min = 48.dp)
                .clickable(enabled = !busy, role = Role.Button) { onAnswer(if (open) CoreMedications.Answer.skipped else CoreMedications.Answer.open) }
                .padding(horizontal = ForgeMetrics.space2), contentAlignment = Alignment.Center) {
            Text(if (open) StudioText.t("Skip") else StudioText.t("Undo"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary)
        }
    }
}

/** Taken, skipped or open, told apart by its shape as well as its colour. */
@Composable
private fun MedicationMark(state: String, size: Dp) = when (state) {
    "taken" -> Icon(Icons.Rounded.CheckCircle, null, Modifier.size(size), tint = Forge.colors.accent)
    "skipped" -> Icon(Icons.Rounded.RemoveCircleOutline, null, Modifier.size(size), tint = Forge.colors.textTertiary)
    else -> Icon(Icons.Rounded.RadioButtonUnchecked, null, Modifier.size(size), tint = Forge.colors.textTertiary)
}

@Composable
private fun MedicationRow(m: JSONObject, onClick: () -> Unit) {
    val context = LocalContext.current
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onClick).padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(m.getString("name"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(planLine(context, m), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            m.str("note")?.let { Text(it, style = Forge.type.footnote, color = Forge.colors.textSecondary) }
        }
        if (!m.optBoolean("remind")) Icon(Icons.Rounded.NotificationsOff, StudioText.t("No reminder"), Modifier.size(18.dp), tint = Forge.colors.textTertiary)
        Icon(Icons.Rounded.ChevronRight, null, Modifier.size(20.dp), tint = Forge.colors.textTertiary)
    }
}

// How this phone writes the list's days and times; what is planned, due or answered is the core's.

internal fun doseId(dose: JSONObject): String = "${dose.getString("medicationId")}|${dose.getString("day")}|${dose.getInt("minute")}"
internal fun doseOf(dose: JSONObject) = CoreMedications.Dose(dose.getString("medicationId"), dose.getString("day"), dose.getInt("minute"))
private fun foundName(item: JSONObject): String = item.getJSONObject("found").getString("name")
internal fun notificationsOn(context: Context): Boolean = NotificationManagerCompat.from(context).areNotificationsEnabled()

/** "20:00, taken at 20:05": a late answer given on another day only says that it was. */
internal fun doseLine(context: Context, dose: JSONObject): String {
    val at = PrivateFormat.time(context, dose.getInt("minute"))
    return when (dose.getString("state")) {
        "skipped" -> StudioText.t("%@, skipped", at)
        "taken" -> {
            val given = dose.jsonLong("answeredTs")?.let { Instant.ofEpochSecond(it).atZone(ZoneId.systemDefault()) }
            if (given == null || given.toLocalDate().toString() != dose.getString("day")) StudioText.t("%@, taken", at)
            else StudioText.t("%@, taken at %@", at, PrivateFormat.time(context, given.hour * 60 + given.minute))
        }
        else -> if (dose.optBoolean("isDue")) StudioText.t("%@, open", at) else at
    }
}

/** 1 Sunday to 7 Saturday, as the core counts them. */
private fun weekdayOf(day: String): Int = LocalDate.parse(day).dayOfWeek.value % 7 + 1
internal fun weekdayName(context: Context, weekday: Int, style: TextStyle): String =
    DayOfWeek.of(if (weekday == 1) 7 else weekday - 1).getDisplayName(style, context.resources.configuration.locales[0])
/** In the order of the wearer's week. */
internal fun weekOrder(context: Context): List<Int> = if (WeekStartPrefs.sundayFirst(context)) (1..7).toList() else (2..7) + 1
private fun dayTitle(context: Context, day: String, today: String): String =
    if (day == today) StudioText.t("Today") else weekdayName(context, weekdayOf(day), TextStyle.FULL_STANDALONE)

/** "Every day, 08:00, 20:00" or "Mon, Thu, 08:00". */
private fun planLine(context: Context, m: JSONObject): String {
    val on = m.getJSONArray("weekdays").let { a -> List(a.length()) { a.getInt(it) } }
    val times = m.getJSONArray("times").let { a -> List(a.length()) { PrivateFormat.time(context, a.getInt(it)) } }
    val days = if (on.size == 7) listOf(StudioText.t("Every day")) else weekOrder(context).filter { it in on }.map { weekdayName(context, it, TextStyle.SHORT_STANDALONE) }
    return (days + times).joinToString(", ")
}
