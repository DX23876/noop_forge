package com.noop.ui.forge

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
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import com.noop.ui.Dumbbell
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreShadow
import com.noop.core.CoreStrengthTest
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.launch
import org.json.JSONObject

/*
 * The test week that finds the weights (iOS `StrengthTestWeekPage`): what it is and which days, then one set after another with one
 * question, and at the end a list of weights to look through and take over. What happens and every sentence come from the core
 * (`StrengthTestPage.swift`).
 *
 * Analysis migration required: no.
 */

/** The running week, or without one the offer, as [CoreStrengthTest] answers. Null when neither could be read. */
private suspend fun readStrengthTest(context: android.content.Context): JSONObject? {
    if (!CoreStrengthTest.load(context)) return null
    val state = CoreStrengthTest.state(context).json ?: return null
    return if (state.optString("standing") == "none") CoreStrengthTest.offer(context).json else state
}

private val JSONObject.isWeek: Boolean get() = has("standing")

@Composable
internal fun ForgeStrengthTestPage(@Suppress("UNUSED_PARAMETER") viewModel: AppViewModel, onBack: () -> Unit, @Suppress("UNUSED_PARAMETER") onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    var shown by remember { mutableStateOf<JSONObject?>(null) }
    var failed by remember { mutableStateOf(false) }
    var refusal by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var round by remember { mutableIntStateOf(0) }
    LaunchedEffect(round) {
        val next = readStrengthTest(context)
        failed = next == null
        if (next != null) shown = next
    }
    val notSaved = StudioText.t("This could not be saved. Try again.")
    fun act(run: suspend () -> CoreAnswer) {
        if (busy) return
        busy = true; refusal = null
        scope.launch {
            val answer = run()
            val next = answer.json
            if (next == null) refusal = answer.refusalText ?: notSaved
            else {
                shown = if (next.optString("standing") == "none") CoreStrengthTest.offer(context).json ?: shown else next
                // The Training tab and the plan read the sets and the weights again.
                CoreShadow.noteDataChanged()
            }
            busy = false
        }
    }
    ForgePlainPage(MoreDest.StrengthTest.pageTitle(), onBack) {
        shown?.let { page ->
            if (page.isWeek) TestWeek(page, busy, refusal,
                onSet = { id, kg, reps, left -> ForgeHaptic.COMMIT.play(view); act { CoreStrengthTest.set(context, id, kg, reps, left) } },
                onHurts = { id -> act { CoreStrengthTest.hurts(context, id) } }, onUndo = { id -> act { CoreStrengthTest.undo(context, id) } },
                onConfirm = { weights -> act { CoreStrengthTest.confirm(context, weights) } }, onEnd = { act { CoreStrengthTest.end(context) } })
            else TestStart(page, busy, refusal) { days, place -> act { CoreStrengthTest.start(context, days, place) } }
        }
        if (failed) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { round++ }) }
        else if (shown == null) ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(5)) }
    }
}

@Composable
private fun TestCard(content: @Composable ColumnScope.() -> Unit) = ForgeCard(Modifier.fillMaxWidth()) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), content = content)
}

@Composable
private fun TestHeading(text: String) = Text(text, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)

@Composable
private fun TestLine(text: String) = Text(text, style = Forge.type.body, color = Forge.colors.text)

// MARK: Before the start

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TestStart(offer: JSONObject, busy: Boolean, refusal: String?, onStart: (List<Int>, String?) -> Unit) {
    val days = offer.optJSONArray("days").objects()
    val places = offer.optJSONArray("places").objects()
    var chosen by remember { mutableStateOf(days.filter { it.optBoolean("suggested") }.map { it.optInt("weekday") }.toSet()) }
    var place by remember { mutableStateOf("gym") }
    ForgePagePhoto(com.noop.R.drawable.msg_testweek_chalk, height = 150.dp)
    TestCard {
        TestLine(offer.optString("pitch"))
        ForgeQuietText(offer.optString("safety"))
        offer.str("beginner")?.let { ForgeQuietText(it) }
    }
    val blocked = offer.str("blockedText")
    if (blocked != null) { TestCard { MarkedNote(blocked, warning = true) }; return }
    TestCard {
        TestHeading(StudioText.t("On which days?"))
        ForgeQuietText(offer.optString("daysText"))
        FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            days.forEach { day ->
                val id = day.optInt("weekday")
                val on = id in chosen
                Box(Modifier.heightIn(min = 48.dp).semantics(mergeDescendants = true) { selected = on }, contentAlignment = Alignment.Center) {
                    ForgeCapsuleChip(day.optString("title"), chosen = on) { chosen = if (on) chosen - id else chosen + id }
                }
            }
        }
        if (places.isNotEmpty()) {
            val ask = StudioText.t("Where do you train?")
            TestHeading(ask)
            WaysChips(ask, places.map { it.optString("id") to it.optString("title") }, place) { place = it }
        }
        refusal?.let { MarkedNote(it, warning = true) }
        val missing = when {
            chosen.size < offer.optInt("minDays", 2) -> offer.str("tooFewText")
            chosen.size > offer.optInt("maxDays", 4) -> offer.str("tooManyText")
            else -> null
        }
        GuidedButton(offer.optString("begin"), enabled = !busy && missing == null) { onStart(chosen.sorted(), place.takeIf { places.isNotEmpty() }) }
        missing?.let { ForgeQuietText(it) }
    }
}

// MARK: The week

@Composable
private fun TestWeek(state: JSONObject, busy: Boolean, refusal: String?, onSet: (String, Double, Int, String) -> Unit, onHurts: (String) -> Unit, onUndo: (String) -> Unit,
                     onConfirm: (Map<String, Double>) -> Unit, onEnd: () -> Unit) {
    var picked by remember { mutableStateOf<String?>(null) }
    var asksEnd by remember { mutableStateOf(false) }
    val standing = state.optString("standing")
    val days = state.optJSONArray("days").objects()
    val undo = { id: String -> picked = id; onUndo(id) }
    TestCard {
        if (standing == "waits") MarkedNote(state.optString("text"), warning = true) else TestLine(state.optString("text"))
        if (standing == "today") ForgeQuietText(state.optString("breathe"))
    }
    val today = days.firstOrNull { it.optString("day") == state.str("day") }.takeIf { standing == "today" }
    if (today != null) {
        val lifts = today.optJSONArray("lifts").objects()
        val free = lifts.filter { it.optString("step") == "set" }.map { it.optString("exerciseId") }
        val open = picked?.takeIf { it in free } ?: free.firstOrNull()
        lifts.forEach { lift ->
            val id = lift.optString("exerciseId")
            when {
                id == open -> TestSet(lift, state, busy, onSet = { kg, reps, left -> picked = id; onSet(id, kg, reps, left) }, onHurts = { onHurts(id) }, onUndo = { undo(id) })
                lift.optString("step") == "set" -> ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                    HubRow(Icons.Rounded.Dumbbell, Forge.colors.trainingAccent, lift.optString("name"), lift.optString("text")) { picked = id }
                }
                else -> TestCard {
                    TestHeading(lift.optString("name"))
                    ForgeQuietText(lift.optJSONObject("suggestion")?.str("text") ?: lift.optString("text"))
                    if (lift.optJSONArray("sets").objects().isNotEmpty()) ForgeTextAction(StudioText.t("Undo"), Forge.colors.trainingAccent) { if (!busy) undo(id) }
                }
            }
        }
    } else {
        val found = days.flatMap { it.optJSONArray("lifts").objects() }.filter { it.optJSONObject("suggestion")?.optBoolean("tooHeavy") == false }
        if (found.isNotEmpty()) TestWeights(state, found, busy, onConfirm)
        days.forEach { day ->
            TestCard {
                TestHeading(day.optString("title"))
                day.optJSONArray("lifts").objects().forEach { lift ->
                    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
                        Text(lift.optString("name"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                        (lift.optJSONObject("suggestion")?.str("text") ?: lift.str("text").takeIf { lift.optString("step") == "pain" })?.let { ForgeQuietText(it) }
                    }
                }
            }
        }
    }
    refusal?.let { TestCard { MarkedNote(it, warning = true) } }
    val end = state.optString("end")
    Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(enabled = !busy, role = Role.Button) { asksEnd = true }, contentAlignment = Alignment.Center) {
        Text(end, style = Forge.type.body, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
    }
    if (asksEnd) AlertDialog(onDismissRequest = { asksEnd = false }, title = { Text(end) }, text = { Text(state.optString("endAsk")) },
        confirmButton = { TextButton(onClick = { asksEnd = false; onEnd() }) { Text(StudioText.t("End"), color = ForgeTokens.Color.systemRed.resolve()) } },
        dismissButton = { TextButton(onClick = { asksEnd = false }) { Text(StudioText.t("Cancel")) } })
}

/** One set: how heavy, how often, and how many more would have gone. The answer logs it. */
@Composable
private fun TestSet(lift: JSONObject, state: JSONObject, busy: Boolean, onSet: (Double, Int, String) -> Unit, onHurts: () -> Unit, onUndo: () -> Unit) {
    val key = lift.optString("exerciseId") + "|" + lift.optJSONArray("sets").objects().size
    val weights = lift.optJSONArray("weights").objects()
    var at by remember(key) { mutableIntStateOf(weights.indexOfFirst { it.optDouble("kg") == lift.optDouble("weightKg") }.coerceAtLeast(0)) }
    var reps by remember(key) { mutableIntStateOf(lift.optInt("reps", 1)) }
    TestCard {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
            TestHeading(lift.optString("name"))
            lift.str("text")?.let { TestLine(it) }
            lift.str("hint")?.let { ForgeQuietText(it) }
        }
        weights.getOrNull(at)?.let { w ->
            GuidedChoice(StudioText.t("Weight"), w.optString("text"), w.str("plates"), !busy) { up -> at = (if (up) at + 1 else at - 1).coerceIn(weights.indices) }
        }
        GuidedChoice(StudioText.t("Repetitions"), reps.toString(), enabled = !busy) { up -> reps = (if (up) reps + 1 else reps - 1).coerceIn(1, 30) }
        Text(state.optString("question"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            state.optJSONArray("answers").objects().forEach { answer ->
                StrengthButton(answer.optString("text"), Modifier.fillMaxWidth(), enabled = !busy) {
                    weights.getOrNull(at)?.let { onSet(it.optDouble("kg"), reps, answer.optString("key")) }
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            ForgeTextAction(state.optString("hurts"), ForgeTokens.Color.systemRed.resolve()) { if (!busy) onHurts() }
            if (lift.optJSONArray("sets").objects().isNotEmpty()) ForgeTextAction(StudioText.t("Undo"), Forge.colors.trainingAccent) { if (!busy) onUndo() }
        }
    }
}

/** The weights that were found, each to be changed, and the one tap that takes them over. */
@Composable
private fun TestWeights(state: JSONObject, found: List<JSONObject>, busy: Boolean, onConfirm: (Map<String, Double>) -> Unit) {
    var changed by remember(state) { mutableStateOf<Map<String, Double>>(emptyMap()) }
    fun kg(lift: JSONObject): Double = changed[lift.optString("exerciseId")] ?: if (lift.has("confirmedKg")) lift.optDouble("confirmedKg") else lift.getJSONObject("suggestion").optDouble("weightKg")
    TestCard {
        TestHeading(state.optString("weightsTitle"))
        ForgeQuietText(state.optString("estimate"))
        found.forEach { lift ->
            val weights = lift.optJSONObject("suggestion")?.optJSONArray("weights").objects()
            val at = weights.indexOfFirst { it.optDouble("kg") == kg(lift) }.coerceAtLeast(0)
            weights.getOrNull(at)?.let { w ->
                GuidedChoice(lift.optString("name"), w.optString("text"), enabled = !busy) { up ->
                    val next = weights[(if (up) at + 1 else at - 1).coerceIn(weights.indices)]
                    changed = changed + (lift.optString("exerciseId") to next.optDouble("kg"))
                }
            }
        }
        val taken = state.str("taken")
        if (taken != null && changed.isEmpty()) Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2),
                                                    verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Check, contentDescription = null, tint = Forge.colors.text, modifier = Modifier.size(18.dp))
            TestLine(taken)
        } else GuidedButton(state.optString("confirm"), enabled = !busy) { onConfirm(found.associate { it.optString("exerciseId") to kg(it) }) }
    }
}

// MARK: On the Training tab and the Strength page

/**
 * The offer, once, when the followed plan has exercises without a weight; and while a test week runs, where it stands and the way in
 * (iOS `StrengthTestWeekCard`). Draws nothing otherwise.
 */
@Composable
internal fun StrengthTestWeekCard() {
    if (!pageReady("strengthTest")) return
    val open = LocalForgeOpenDest.current ?: return
    val context = LocalContext.current
    val key = rememberDataKey("strength", "workouts")
    var shown by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(key) {
        ForgeOffers.read(context, listOf(OFFER))
        shown = readStrengthTest(context)
    }
    val page = shown ?: return
    if (page.isWeek) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        HubRow(Icons.Rounded.MonitorWeight, Forge.colors.trainingAccent, page.optString("title"), page.optString("text")) { open(MoreDest.StrengthTest) }
    } else if (page.optBoolean("asks") && !page.optBoolean("blocked"))
        ForgeOfferCard(OFFER, page.optString("title"), page.optString("pitch"), StudioText.t("Show me"), tint = Forge.colors.trainingAccent) { open(MoreDest.StrengthTest) }
}

private const val OFFER = "strengthTest"
