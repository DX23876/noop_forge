package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.LocalHospital
import androidx.compose.material.icons.rounded.Phone
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.noop.core.CoreAnswer
import com.noop.core.CoreSober
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import kotlinx.coroutines.launch
import org.json.JSONObject

/** The sheets of the sober page, as on the iPhone (`SoberSheets.swift`). [onChanged] gets what the core answered. */
@Composable
internal fun SoberSheet(ask: SoberAsk, counter: JSONObject?, choices: JSONObject?, taken: Set<String>, onAsk: (SoberAsk) -> Unit, onBreathe: () -> Unit,
                        onDismiss: () -> Unit, onChanged: (CoreAnswer) -> Unit) {
    val status = counter?.optJSONObject("status")
    val id = status?.str("id").orEmpty()
    val done: (CoreAnswer) -> String? = { answer -> if (answer.ok) onChanged(answer); answer.problem() }
    when (ask) {
        SoberAsk.Choose -> PrivateSheet(StudioText.t("Count something else"), onDismiss, act = null) { SoberKinds(choices, taken) { onAsk(SoberAsk.Start(it)) } }
        is SoberAsk.Start -> SoberStart(ask.kind, onDismiss, done)
        is SoberAsk.Urge -> SoberUrge(id, ask.entry, choices, onBreathe, onDismiss, done)
        SoberAsk.Relapse -> SoberRelapse(id, choices, onDismiss, done)
        SoberAsk.Use -> SoberUse(id, onDismiss, done)
        SoberAsk.Resume -> SoberResume(id, choices?.optJSONArray("kinds").jsonItems().firstOrNull { it.str("id") == status?.str("kind") }?.optJSONObject("notice"), onDismiss, done)
        SoberAsk.Since -> SoberSince(id, status?.jsonLong("since"), onDismiss, done)
        SoberAsk.Edit -> SoberEdit(id, counter, onDismiss, done)
    }
}

private fun now(): Long = System.currentTimeMillis() / 1000

/** The notice before a first day, word for word, with one yes. Nothing starts without it. */
@Composable
private fun SoberNoticePage(notice: JSONObject, onDismiss: () -> Unit, onYes: () -> Unit) =
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        val body = notice.getJSONArray("body").let { a -> List(a.length()) { a.getString(it) } }
        ForgeConsentPage(notice.getString("title"), body.first(), body.drop(1).zip(listOf(Icons.Rounded.LocalHospital, Icons.Rounded.Phone)) { text, icon -> ForgePoint(icon, text) },
                         noticeSources(notice).firstOrNull(), StudioText.t("I have read this"), StudioText.t("Not now"), moreSources = noticeSources(notice).drop(1), onNo = onDismiss, onYes = onYes)
    }

/** The first day: the notice where there is one, then what and since when. Money and time are asked for and never needed. */
@Composable
private fun SoberStart(kind: JSONObject, onDismiss: () -> Unit, done: (CoreAnswer) -> String?) {
    val context = LocalContext.current
    val notice = kind.optJSONObject("notice")
    var confirmed by remember { mutableStateOf(false) }
    if (notice != null && !confirmed) { SoberNoticePage(notice, onDismiss) { confirmed = true }; return }
    val own = kind.optBoolean("needsName")
    var name by remember { mutableStateOf("") }
    var less by remember { mutableStateOf(false) }
    var since by remember { mutableLongStateOf(now()) }
    val figures = remember { SoberFigures() }
    PrivateSheet(StudioText.t("Start counting"), onDismiss, StudioText.t("Start"), enabled = !own || name.isNotBlank(), onSave = {
        val entry = JSONObject().put("kind", kind.getString("id")).put("goal", if (less) "less" else "none").put("since", minOf(since, now())).put("noticeConfirmed", confirmed)
        if (own) entry.put("customName", name)
        done(CoreSober.start(context, figures.into(entry, less, clears = false)))
    }) {
        if (own) PrivatePart(StudioText.t("What do you want to leave out?")) { SoberField(name, StudioText.t("A name only you see")) { name = it } }
        else PrivateHeading(kind.getString("text"))
        if (kind.optBoolean("allowsLess")) PrivatePart(null, StudioText.t("This stays as it is for this counter. You can start another one later.")) {
            ForgeSegmented(listOf(StudioText.t("None at all"), StudioText.t("Less than now")), if (less) 1 else 0, Modifier.fillMaxWidth()) { less = it == 1 }
        }
        PrivateMoment(StudioText.t("Since"), since) { since = it }
        SoberFigureFields(figures, less)
    }
}

@Composable
private fun SoberField(value: String, hint: String, number: Boolean = false, onChange: (String) -> Unit) =
    OutlinedTextField(value, onChange, Modifier.fillMaxWidth(), singleLine = number, placeholder = { Text(hint) }, colors = forgeFieldColors(),
                      keyboardOptions = if (number) KeyboardOptions(keyboardType = KeyboardType.Decimal) else KeyboardOptions.Default)

/** What it cost before, in money and time, and the amounts of "less", as they are typed. Empty stays empty: then the page says nothing of it. */
private class SoberFigures(context: android.content.Context? = null, status: JSONObject? = null) {
    private val saved = status
    var money by mutableStateOf(text(context, saved?.jsonNumber("moneyPerWeek")))
    var hours by mutableStateOf(text(context, saved?.jsonNumber("minutesPerWeek")?.div(60)))
    var usual by mutableStateOf(text(context, saved?.jsonNumber("usualPerWeek")))
    var limit by mutableStateOf(text(context, saved?.jsonNumber("limitPerWeek")))
    val currency: String = saved?.str("currency") ?: PrivateFormat.here()

    private fun text(context: android.content.Context?, value: Double?) = if (context == null || value == null) "" else PrivateFormat.number(context, value)

    /** Into the arguments of `sober.start` and `sober.edit`; [clears]: an emptied field takes the value away. */
    fun into(args: JSONObject, less: Boolean, clears: Boolean): JSONObject = args.apply {
        fun give(key: String, value: Any?) { if (value != null) put(key, value) else if (clears) put(key, JSONObject.NULL) }
        val sum = PrivateFormat.parse(money)
        give("moneyPerWeek", sum)
        give("currency", if (sum == null) null else currency)
        give("minutesPerWeek", PrivateFormat.parse(hours)?.times(60))
        if (less) { give("usualPerWeek", PrivateFormat.parse(usual)); give("limitPerWeek", PrivateFormat.parse(limit)) }
    }
}

@Composable
private fun SoberFigureFields(figures: SoberFigures, less: Boolean) {
    val optional = StudioText.t("Optional")
    if (less) PrivatePart(StudioText.t("How much in a week")) {
        Field(StudioText.t("What was usual before"), figures.usual, optional, numeric = true) { figures.usual = it }
        Field(StudioText.t("The most you want now"), figures.limit, optional, numeric = true) { figures.limit = it }
    }
    PrivatePart(StudioText.t("What it took in a usual week"), StudioText.t("Only if you want to see what you no longer spend on it.")) {
        Field(StudioText.t("Money (%@)", figures.currency), figures.money, optional, numeric = true) { figures.money = it }
        Field(StudioText.t("Hours"), figures.hours, optional, numeric = true) { figures.hours = it }
    }
}

/** The answers the core knows, with the wearer's own word first where an entry holds one. */
private fun answers(choices: JSONObject?, key: String, own: String?): List<Pair<String, String>> {
    val known = choices?.optJSONArray(key).jsonItems().map { it.getString("id") to it.getString("text") }
    return if (own == null || known.any { it.first == own }) known else listOf(own to own) + known
}

/** An urge: how strong, what brought it on, what helped. Only the strength is needed, so it is quick in a bad moment. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun SoberUrge(id: String, entry: JSONObject?, choices: JSONObject?, onBreathe: () -> Unit, onDismiss: () -> Unit, done: (CoreAnswer) -> String?) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var strength by remember { mutableIntStateOf(entry?.optInt("strength", 3) ?: 3) }
    var trigger by remember { mutableStateOf(entry?.str("trigger")) }
    var helped by remember { mutableStateOf(entry?.str("helped")) }
    var note by remember { mutableStateOf(entry?.str("note").orEmpty()) }
    var at by remember { mutableLongStateOf(entry?.jsonLong("ts") ?: now()) }
    var asks by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    PrivateSheet(StudioText.t("An urge"), onDismiss, onSave = {
        done(CoreSober.urge(context, id, strength, entry?.str("id"), minOf(at, now()), trigger, helped, note.ifBlank { null }))
    }) {
        PrivatePart(StudioText.t("How strong is it?")) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                choices?.optJSONArray("strengths")?.let { a -> repeat(a.length()) { i -> PrivateChip(a.getString(i), strength == i + 1) { strength = i + 1 } } }
            }
        }
        PrivatePart(StudioText.t("What brought it on?")) { PrivateChips(answers(choices, "triggers", entry?.str("trigger")), trigger) { trigger = it } }
        PrivatePart(StudioText.t("What helped?"), StudioText.t("You can add this later: tap the entry in your log.")) {
            PrivateChips(answers(choices, "helped", entry?.str("helped")), helped) { helped = it }
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = androidx.compose.ui.unit.Dp(0f)) { PrivateRow(Icons.Rounded.Air, StudioText.t("Breathe slowly now"), onClick = onBreathe) }
        }
        PrivatePart(StudioText.t("Note")) { SoberField(note, StudioText.t("Optional")) { note = it } }
        PrivateMoment(StudioText.t("Time"), at) { at = it }
        problem?.let { MarkedNote(it, warning = true) }
        if (entry != null) ForgeTextAction(StudioText.t("Remove this entry"), com.noop.ui.Palette.statusCritical) { asks = true }
    }
    if (asks && entry != null) PrivateQuestion(StudioText.t("Remove this entry?"), null, StudioText.t("Remove"), destructive = true, onDismiss = { asks = false }) {
        scope.launch { problem = done(CoreSober.removeEntry(context, id, entry.getString("id"))); if (problem == null) onDismiss() }
    }
}

/** It happened: when, and what brought it on if the wearer wants to say so. The core has the words for afterwards. */
@Composable
private fun SoberRelapse(id: String, choices: JSONObject?, onDismiss: () -> Unit, done: (CoreAnswer) -> String?) {
    val context = LocalContext.current
    var at by remember { mutableLongStateOf(now()) }
    var trigger by remember { mutableStateOf<String?>(null) }
    var note by remember { mutableStateOf("") }
    PrivateSheet(StudioText.t("It happened after all"), onDismiss, onSave = { done(CoreSober.relapse(context, id, minOf(at, now()), trigger, note.ifBlank { null })) }) {
        PrivatePart(null, StudioText.t("The counter goes on from here. Your days before it stay.")) { PrivateMoment(StudioText.t("When"), at) { at = it } }
        PrivatePart(StudioText.t("What brought it on?")) { PrivateChips(answers(choices, "triggers", null), trigger) { trigger = it } }
        PrivatePart(StudioText.t("Note")) { SoberField(note, StudioText.t("Optional")) { note = it } }
    }
}

/** "Less instead of none": how much it was. */
@Composable
private fun SoberUse(id: String, onDismiss: () -> Unit, done: (CoreAnswer) -> String?) {
    val context = LocalContext.current
    var amount by remember { mutableDoubleStateOf(1.0) }
    var at by remember { mutableLongStateOf(now()) }
    var note by remember { mutableStateOf("") }
    PrivateSheet(StudioText.t("I had some"), onDismiss, onSave = { done(CoreSober.use(context, id, amount, minOf(at, now()), note.ifBlank { null })) }) {
        PrivatePart(StudioText.t("How much"), StudioText.t("Count it the way you count your week, for example in cups.")) {
            Stepper(PrivateFormat.number(context, amount), onMinus = { amount = maxOf(0.5, amount - 0.5) }, onPlus = { amount = minOf(50.0, amount + 0.5) })
        }
        PrivateMoment(StudioText.t("Time"), at) { at = it }
        PrivatePart(StudioText.t("Note")) { SoberField(note, StudioText.t("Optional")) { note = it } }
    }
}

/** Going on after a pause or an end: one question. After a "no" the notice is due again where the habit has one. */
@Composable
private fun SoberResume(id: String, notice: JSONObject?, onDismiss: () -> Unit, done: (CoreAnswer) -> String?) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var shows by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    fun go(stayed: Boolean, confirmed: Boolean) {
        scope.launch {
            problem = done(CoreSober.resume(context, id, stayed, confirmed))
            if (problem == null) onDismiss() else shows = false
        }
    }
    if (shows && notice != null) { SoberNoticePage(notice, onDismiss) { go(stayed = false, confirmed = true) }; return }
    PrivateSheet(StudioText.t("Go on counting"), onDismiss, act = null) {
        PrivateHeading(StudioText.t("Did you stay without it in the meantime?"))
        ForgeQuietText(StudioText.t("With a yes your days run on as if there had been no pause. With a no a new stretch starts now and the days before it stay."))
        problem?.let { MarkedNote(it, warning = true) }
        ForgeCardButtons(StudioText.t("Yes"), StudioText.t("No"), onSecond = { if (notice != null) shows = true else go(stayed = false, confirmed = false) }) { go(stayed = true, confirmed = false) }
    }
}

@Composable
private fun SoberSince(id: String, from: Long?, onDismiss: () -> Unit, done: (CoreAnswer) -> String?) {
    val context = LocalContext.current
    var since by remember { mutableLongStateOf(from ?: now()) }
    PrivateSheet(StudioText.t("Change the start"), onDismiss, onSave = { done(CoreSober.setSince(context, id, minOf(since, now()))) }) { PrivateMoment(StudioText.t("Since"), since) { since = it } }
}

@Composable
private fun SoberEdit(id: String, counter: JSONObject?, onDismiss: () -> Unit, done: (CoreAnswer) -> String?) {
    val context = LocalContext.current
    val status = counter?.optJSONObject("status")
    val own = status?.str("kind") == "custom"
    val less = status?.str("goal") == "less"
    var name by remember { mutableStateOf(status?.str("customName").orEmpty()) }
    val figures = remember { SoberFigures(context, counter?.optJSONObject("habit")) }
    PrivateSheet(StudioText.t("Money, time and amounts"), onDismiss, onSave = {
        val change = figures.into(JSONObject(), less, clears = true)
        if (own) change.put("customName", name)
        done(CoreSober.edit(context, id, change))
    }) {
        if (own) PrivatePart(StudioText.t("Name")) { SoberField(name, StudioText.t("A name only you see")) { name = it } }
        SoberFigureFields(figures, less)
    }
}
