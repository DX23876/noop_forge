package com.noop.ui.forge

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.Tune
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreSober
import com.noop.core.CoreStudio.int
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.Palette
import com.noop.ui.legibleText
import kotlinx.coroutines.launch
import org.json.JSONObject

/** The field of the stretch that holds its end time (a wire name, never shown). */
private const val END_TS_FIELD = "endTs"

/** What the sober page asks for on a sheet, as on the iPhone (`SoberSheet`). */
internal sealed interface SoberAsk {
    data object Choose : SoberAsk
    data class Start(val kind: JSONObject) : SoberAsk
    /** [entry] changes one that is there. */
    data class Urge(val entry: JSONObject?) : SoberAsk
    data object Relapse : SoberAsk
    data object Use : SoberAsk
    data object Resume : SoberAsk
    data object Since : SoberAsk
    data object Edit : SoberAsk
}


/**
 * The sober counter (`CoreSober`): what somebody leaves out or has less of, the days it holds, what came up on the way and what
 * followed. Opened behind its switch and its lock; the coach never gets any of it and no notification speaks of it.
 *
 * The order is the order of need: whoever opens this page in a bad moment finds "I have an urge" first. Nothing here is good or bad:
 * no red, no green, no praise. Every sentence about the counter is the core's.
 *
 * Analysis migration required: no.
 */
@OptIn(ExperimentalLayoutApi::class)
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeSoberPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var counters by remember { mutableStateOf<List<JSONObject>?>(null) }
    var choices by remember { mutableStateOf<JSONObject?>(null) }
    var detail by remember { mutableStateOf<JSONObject?>(null) }
    var failed by remember { mutableStateOf(false) }
    var turn by remember { mutableIntStateOf(0) }
    var chosen by rememberSaveable { mutableStateOf<String?>(null) }
    var ask by remember { mutableStateOf<SoberAsk?>(null) }
    var problem by remember { mutableStateOf<String?>(null) }
    var noted by remember { mutableStateOf<Pair<String, JSONObject>?>(null) }
    var question by remember { mutableStateOf<String?>(null) }
    var working by remember { mutableStateOf(false) }

    LaunchedEffect(turn) {
        if (choices == null) choices = CoreSober.choices(context).json
        val read = CoreSober.state(context)
        // What was read before stays on the page.
        failed = read.rows == null && counters == null
        read.rows?.let { counters = it.jsonItems() }
    }
    val counter = counters?.let { all -> all.firstOrNull { it.getJSONObject("status").getString("id") == chosen } ?: all.firstOrNull() }
    val status = counter?.optJSONObject("status")
    val id = status?.str("id")
    LaunchedEffect(id, turn) {
        if (detail?.optJSONObject("counter")?.optJSONObject("status")?.str("id") != id) detail = null
        if (id != null) CoreSober.detail(context, id).json?.let { detail = it }
    }
    fun run(work: suspend () -> CoreAnswer) {
        if (working) return
        working = true
        scope.launch {
            val answer = work()
            problem = answer.problem()
            working = false
            if (answer.ok) turn++
        }
    }

    ForgePlainPage(MoreDest.Sober.pageTitle(), onBack) {
        val all = counters
        when {
            failed -> SoberCard { ForgeStateLine(ForgeShown.Failed { turn++ }) }
            all == null || choices == null -> SoberCard { ForgeStateLine(ForgeShown.Loading(3)) }
            counter == null || status == null || id == null -> {
                ForgePagePhoto(com.noop.R.drawable.msg_counter_boat, height = 150.dp)
                Text(StudioText.t("Count the days without something, or have a little less of it. You choose what, and only you see it."),
                     style = Forge.type.body, color = Forge.colors.text)
                SoberKinds(choices, emptySet()) { ask = SoberAsk.Start(it) }
            }
            else -> {
                if (all.size > 1) FlowRow(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    all.forEach { c -> c.getJSONObject("status").getString("id").let { other -> PrivateChip(c.getString("title"), other == id) { chosen = other } } }
                }
                problem?.let { ForgeQuietText(it) }
                SoberHead(counter, status, working, onAsk = { ask = it })
                noted?.takeIf { it.first == id }?.let { (_, said) ->
                    SoberCard {
                        Text(said.str("text").orEmpty(), style = Forge.type.body, color = Forge.colors.text)
                        said.optJSONObject("notice")?.let { SoberNotice(it) }
                        ForgeTextAction(StudioText.t("Undo")) { run { CoreSober.undoRelapse(context, id).also { if (it.ok) noted = null } } }
                    }
                }
                SoberLookBack(detail)
                SoberHistory(detail, onOpen = { ask = SoberAsk.Urge(it) }) { entry -> run { CoreSober.removeEntry(context, id, entry) } }
                ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                    val state = status.str("state")
                    val inset = ForgeMetrics.space4 + 22.dp + ForgeMetrics.space3
                    if (state == "counting") { PrivateRow(Icons.Rounded.CalendarMonth, StudioText.t("Change the start")) { ask = SoberAsk.Since }; HubDivider(inset) }
                    PrivateRow(Icons.Rounded.Tune, StudioText.t("Money, time and amounts")) { ask = SoberAsk.Edit }
                    if (state == "counting") { HubDivider(inset); PrivateRow(Icons.Rounded.Pause, StudioText.t("Pause")) { run { CoreSober.pause(context, id) } } }
                    if (state != "ended") { HubDivider(inset); PrivateRow(Icons.Rounded.Flag, StudioText.t("End this counter")) { question = "end" } }
                    HubDivider(inset)
                    PrivateRow(Icons.Rounded.Add, StudioText.t("Count something else")) { ask = SoberAsk.Choose }
                    HubDivider(inset)
                    PrivateRow(Icons.Rounded.Delete, StudioText.t("Delete this counter"), Palette.statusCritical) { question = "delete" }
                }
            }
        }
        Text(StudioText.t("Your coach never sees this page. A backup holds it, an export only if you say so."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }

    when (question) {
        "end" -> PrivateQuestion(StudioText.t("End this counter?"), StudioText.t("Everything you logged stays here and you can go on later."), StudioText.t("End"),
                                 onDismiss = { question = null }) { id?.let { run { CoreSober.end(context, it) } } }
        "delete" -> PrivateQuestion(StudioText.t("Delete this counter?"), StudioText.t("Its days, urges and notes are gone for good. This cannot be undone."), StudioText.t("Delete"),
                                    destructive = true, onDismiss = { question = null }) {
            id?.let { run { CoreSober.delete(context, it).also { done -> if (done.ok) { chosen = null; noted = null } } } }
        }
    }
    ask?.let { open ->
        SoberSheet(open, counter, choices, taken = counters.orEmpty().map { it.getJSONObject("status") }.filter { it.str("state") != "ended" }.mapNotNull { it.str("kind") }.toSet(),
                   onAsk = { ask = it }, onBreathe = { ask = null; onOpen(MoreDest.Breathe) }, onDismiss = { ask = null }) { answer ->
            // Right after a relapse the core's sentence stands on the page, with the notice again where the habit has one.
            val told = answer.json
            told?.optJSONObject("counter")?.optJSONObject("status")?.str("id")?.let { changed ->
                chosen = changed
                if (told.str("text") != null) noted = changed to told
            }
            problem = null
            turn++
        }
    }
}

@Composable
internal fun SoberCard(content: @Composable ColumnScope.() -> Unit) = ForgeCard(Modifier.fillMaxWidth()) {
    Column(Modifier.fillMaxWidth().animateContentSize(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), content = content)
}

/** What can be counted. One that runs already is left out; an own name can be added as often as wanted. */
@Composable
internal fun SoberKinds(choices: JSONObject?, taken: Set<String>, onChoose: (JSONObject) -> Unit) = ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
    val kinds = choices?.optJSONArray("kinds").jsonItems().filter { it.getString("id") !in taken || it.optBoolean("needsName") }
    kinds.forEachIndexed { i, kind ->
        if (i > 0) HubDivider(ForgeMetrics.space4)
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { onChoose(kind) }.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
            verticalAlignment = Alignment.CenterVertically) {
            Text(if (kind.optBoolean("needsName")) StudioText.t("Something else") else kind.getString("text"), Modifier.weight(1f),
                 style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
private fun SoberHead(counter: JSONObject, status: JSONObject, working: Boolean, onAsk: (SoberAsk) -> Unit) = SoberCard {
    val context = LocalContext.current
    val state = status.str("state")
    val less = status.str("goal") == "less"
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        PrivateHeading(counter.getString("title"))
        ForgeFigureText(counter.str("weekText") ?: counter.getString("countedText"), forgeFigureStyle(38f), Forge.colors.text)
        ForgeQuietText(when (state) {
            "counting" -> counter.str("weekLeftText") ?: StudioText.t("Since %@", PrivateFormat.moment(context, status.getLong("since")))
            "paused" -> StudioText.t("Paused")
            else -> StudioText.t("Ended")
        })
    }
    if (state == "counting") SoberPath(counter.optJSONArray("path").jsonItems())
    soberAlong(context, counter, status)?.let { ForgeQuietText(it) }
    if (state == "counting") ForgeCardButtons(StudioText.t("I have an urge"), StudioText.t(if (less) "I had some" else "It happened after all"), busy = working,
                                              onSecond = { onAsk(if (less) SoberAsk.Use else SoberAsk.Relapse) }) { onAsk(SoberAsk.Urge(null)) }
    // An urge is worth a note whether or not the counter runs, but an ended one asks for nothing.
    else ForgeCardButtons(StudioText.t("Go on counting"), if (state == "paused") StudioText.t("I have an urge") else null, busy = working,
                          onSecond = { onAsk(SoberAsk.Urge(null)) }) { onAsk(SoberAsk.Resume) }
}

/** The longest stretch, all days together, and what was not spent: only what there is. */
private fun soberAlong(context: android.content.Context, counter: JSONObject, status: JSONObject): String? {
    val lines = mutableListOf<String>()
    if (status.str("goal") == "none" && (status.optInt("relapses") > 0 || status.optInt("longestDays") > status.optInt("days"))) {
        lines += if (status.optBoolean("isLongestNow")) StudioText.t("Your longest so far.") else StudioText.t("Your longest: %@", counter.str("longestText").orEmpty())
        lines += StudioText.t("All together: %@", counter.str("totalText").orEmpty())
    }
    val saved = status.optJSONObject("saved")
    saved?.jsonNumber("money")?.takeIf { it > 0 }?.let { lines += StudioText.t("About %@ not spent", PrivateFormat.money(context, it, saved.str("currency"))) }
    if ((saved?.jsonNumber("minutes") ?: 0.0) > 0) counter.str("savedTimeText")?.let { lines += StudioText.t("About %@ of time back", it) }
    return lines.takeIf { it.isNotEmpty() }?.joinToString("\n")
}

/** The way so far as stones on a line: the ones behind are filled, the next ones are outlined with their name. */
@Composable
private fun SoberPath(milestones: List<JSONObject>) {
    val behind = milestones.map { it.getJSONObject("milestone").let { m -> m.optBoolean("reached") && m.optBoolean("inThisStretch") } }
    val next = behind.indexOf(false)
    if (next < 0) return
    val spoken = StudioText.t("Next: %@", milestones[next].getString("text"))
    // Five names side by side do not fit large text; the next one is the one that matters.
    if (LocalDensity.current.fontScale > 1.4f) { Text(spoken, style = Forge.type.subhead, color = Forge.colors.text); return }
    val on = Forge.colors.accent
    val off = Forge.colors.textTertiary.copy(alpha = 0.35f)
    Row(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }) {
        milestones.forEachIndexed { i, stone ->
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Box(contentAlignment = Alignment.Center) {
                    Row(Modifier.fillMaxWidth()) {
                        Box(Modifier.weight(1f).height(2.dp).background(if (i == 0) Color.Transparent else if (behind[i]) on else off))
                        Box(Modifier.weight(1f).height(2.dp).background(if (i == milestones.lastIndex) Color.Transparent else if (i + 1 < next) on else off))
                    }
                    Box(Modifier.size(14.dp).background(if (behind[i]) on else Forge.colors.inset, CircleShape).border(1.5.dp, if (behind[i]) on else Forge.colors.textTertiary, CircleShape))
                }
                Text(stone.getString("text"), style = Forge.type.footnote, textAlign = TextAlign.Center, color = if (i == next) Forge.colors.text else Forge.colors.textSecondary)
            }
        }
    }
}

/** A notice inside a card, word for word from the core, with its source. */
@Composable
internal fun SoberNotice(notice: JSONObject) = Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
    PrivateHeading(notice.getString("title"))
    notice.getJSONArray("body").let { body -> repeat(body.length()) { Text(body.getString(it), style = Forge.type.subhead, color = Forge.colors.text) } }
    noticeSources(notice).forEach { (name, url) -> ForgeSourceLine(name, url) }
}

internal fun noticeSources(notice: JSONObject): List<Pair<String, String>> = notice.optJSONArray("sources").jsonItems().map { it.getString("name") to it.getString("url") }

/** What repeats, what followed in the nights, and what is known about it. */
@Composable
private fun ColumnScope.SoberLookBack(detail: JSONObject?) {
    val context = LocalContext.current
    LibrarySectionTitle(StudioText.t("Looking back"))
    if (detail == null) { SoberCard { ForgeStateLine(ForgeShown.Loading()) }; return }
    SoberCard {
        PrivateHeading(StudioText.t("What repeats"))
        val wire = detail.getJSONObject("patterns")
        val patterns = wire.getJSONObject("patterns")
        val missing = wire.str("missingText")
        if (missing != null) ForgeStateLine(ForgeShown.TooLittle(missing, patterns.optInt("entries"), patterns.optInt("entries") + patterns.optInt("missing"))) else {
            val triggers = wire.optJSONArray("triggers").jsonItems(); val helped = wire.optJSONArray("helped").jsonItems()
            val from = patterns.int("fromHour"); val to = patterns.int("toHour")
            if (from != null && to != null) SoberLine(StudioText.t("Often between %@ and %@", PrivateFormat.time(context, from % 24 * 60), PrivateFormat.time(context, to % 24 * 60)))
            SoberRepeats(StudioText.t("What brings it on"), triggers)
            SoberRepeats(StudioText.t("What helped"), helped)
            if (from == null && triggers.isEmpty() && helped.isEmpty()) SoberLine(StudioText.t("Nothing repeats so far."))
        }
    }
    SoberCard {
        PrivateHeading(StudioText.t("Your nights since the start"))
        val nights = detail.optJSONArray("nights").jsonItems()
        val clear = nights.filter { it.getJSONObject("comparison").str("change") != "tooFew" }
        // Too few nights is one sentence, not the same one three times.
        if (clear.isEmpty()) SoberLine(nights.firstOrNull()?.getString("text") ?: StudioText.t("Wear your strap at night, then this fills up."))
        clear.forEach { SoberLine(it.getString("text")) }
        if (clear.isNotEmpty()) Text(detail.getString("nightsNote"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
    val facts = detail.optJSONArray("facts").jsonItems()
    if (facts.isNotEmpty()) SoberCard {
        PrivateHeading(StudioText.t("Good to know"))
        facts.forEach { fact -> Column(Modifier.fillMaxWidth()) { SoberLine(fact.getString("text")); ForgeSourceLine(fact.getString("sourceName"), fact.getString("sourceUrl")) } }
    }
}

@Composable
private fun SoberLine(text: String) = Text(text, style = Forge.type.subhead, color = Forge.colors.text)

@Composable
private fun SoberRepeats(title: String, items: List<JSONObject>) {
    if (items.isEmpty()) return
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Text(title, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        items.forEach { item ->
            Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                Text(item.getString("text"), Modifier.weight(1f), style = Forge.type.subhead, color = Forge.colors.text)
                Text(StudioText.t("%lld times", item.getInt("count")), style = Forge.type.subhead, color = Forge.colors.textSecondary)
            }
        }
    }
}

/** The log, newest first, and the stretches once there is more than one. An urge opens again to add what helped; a relapse is only taken back where it was said. */
@Composable
private fun ColumnScope.SoberHistory(detail: JSONObject?, onOpen: (JSONObject) -> Unit, onRemove: (String) -> Unit) {
    val context = LocalContext.current
    var full by rememberSaveable { mutableStateOf(false) }
    var removing by remember { mutableStateOf<String?>(null) }
    val entries = detail?.optJSONArray("entries").jsonItems()
    if (entries.isNotEmpty()) {
        LibrarySectionTitle(StudioText.t("Your log"))
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            (if (full) entries else entries.take(FIRST_ENTRIES)).forEachIndexed { i, wire ->
                if (i > 0) HubDivider(ForgeMetrics.space4)
                val entry = wire.getJSONObject("entry")
                val kind = entry.str("kind")
                val title = when (kind) {
                    "urge" -> StudioText.t("Urge: %@", wire.str("strengthText").orEmpty())
                    "use" -> StudioText.t("Had some: %@", PrivateFormat.number(context, entry.jsonNumber("amount") ?: 1.0))
                    else -> StudioText.t("It happened")
                }
                val open: (() -> Unit)? = when (kind) { "urge" -> ({ onOpen(entry) }); "use" -> ({ removing = entry.getString("id") }); else -> null }
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).then(if (open == null) Modifier else Modifier.clickable(role = Role.Button, onClick = open))
                        .semantics(mergeDescendants = true) {}.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                        listOfNotNull(wire.str("triggerText"), wire.str("helpedText"), entry.str("note")).takeIf { it.isNotEmpty() }?.let {
                            Text(it.joinToString(", "), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                        }
                        Text(PrivateFormat.moment(context, entry.getLong("ts")), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    }
                    if (open != null) Icon(if (kind == "use") Icons.Rounded.Delete else Icons.Rounded.ChevronRight,
                                           contentDescription = if (kind == "use") StudioText.t("Removes the entry after a question") else null,
                                           tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
                }
            }
            if (entries.size > FIRST_ENTRIES) {
                HubDivider(ForgeMetrics.space4)
                Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) { full = !full }, contentAlignment = Alignment.Center) {
                    Text(if (full) StudioText.t("Show less") else StudioText.t("Show all"), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.accent.legibleText())
                }
            }
        }
    }
    val stretches = detail?.optJSONArray("stretches").jsonItems()
    if (stretches.size > 1) {
        LibrarySectionTitle(StudioText.t("Your stretches"))
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            stretches.forEachIndexed { i, wire ->
                if (i > 0) HubDivider(ForgeMetrics.space4)
                val stretch = wire.getJSONObject("stretch")
                val from = PrivateFormat.day(context, stretch.getLong("startTs"))
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).semantics(mergeDescendants = true) {}.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
                    horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), verticalAlignment = Alignment.CenterVertically) {
                    Text(wire.getString("text"), Modifier.weight(1f), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
                    Text(stretch.jsonLong(END_TS_FIELD)?.let { StudioText.t("%@ to %@", from, PrivateFormat.day(context, it)) } ?: StudioText.t("Since %@", from),
                         style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
            }
        }
    }
    removing?.let { entry ->
        PrivateQuestion(StudioText.t("Remove this entry?"), null, StudioText.t("Remove"), destructive = true, onDismiss = { removing = null }) { onRemove(entry) }
    }
}

private const val FIRST_ENTRIES = 5
