package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreAgeLess
import com.noop.core.CoreAgeSliders
import com.noop.core.CoreAnswer
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * iOS's `ForgeAgeSlidersPage`: the measures of the AgeLess page as sliders with the age that would follow, and the way of small steps
 * to an age the wearer picks. Every number, stop and sentence comes from the core (`CoreAgeSliders`), priced on the AgeLess page's own
 * newest week. It plays through and stores nothing. Analysis migration required: no.
 */
@Suppress("UNUSED_PARAMETER")
@Composable
internal fun ForgeAgeSlidersPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    var changed by remember { mutableIntStateOf(0) }
    val revision = rememberDataKey("series", "daily", "body", "profile")
    var read by remember { mutableStateOf<CoreAnswer?>(null) }
    var building by remember { mutableStateOf<CoreAgeLess.Building?>(null) }
    // The moved sliders only: the stop each stands at, by measure.
    var moved by remember { mutableStateOf(emptyMap<String, Int>()) }
    var outcome by remember { mutableStateOf<JSONObject?>(null) }
    var goal by remember { mutableStateOf<CoreAgeLess.Lever?>(null) }
    LaunchedEffect(revision, changed) {
        val said = CoreAgeSliders.read(context)
        if (said.refusal == "noAge") building = withContext(Dispatchers.IO) { CoreAgeLess.latest(context) }?.building
        read = said
    }
    val sliders = remember(read) { read?.json?.optJSONArray("sliders").jsonItems() }
    LaunchedEffect(read, moved) {
        if (sliders.isEmpty()) return@LaunchedEffect
        // A drag asks for the stop it rests on, not for every one it passes.
        if (outcome != null) delay(40)
        val values = sliders.mapNotNull { s -> moved[s.getString("component")]?.let { s.getString("component") to s.ageStop(it).getDouble("value") } }.toMap()
        CoreAgeSliders.outcome(context, values).json?.let { outcome = it }
    }
    val lever = goal
    if (lever != null) {
        val close = { goal = null }
        BackHandler { close() }
        val target = lever.goal
        when {
            lever.goalId != null -> { ForgeGoalsPage(onBack = { changed++; close() }, initialPage = "lt:" + lever.goalId); return }
            target != null -> { LongTermSetupPage(onBack = close, onCreated = { changed++; close() }, prefill = target); return }
        }
    }
    ForgePlainPage(MoreDest.AgeSliders.pageTitle(), onBack) {
        val said = read
        val facts = said?.json
        val now = outcome
        when {
            said == null || (facts != null && now == null) -> AgelessCard { ForgeStateLine(ForgeShown.Loading(4)) }
            facts != null && now != null -> {
                AgeOutcomeCard(now, facts.optString("shownLaterText"), isMoved = moved.isNotEmpty()) { moved = emptyMap() }
                LibrarySectionTitle(StudioText.t("Your measures"))
                val changes = now.optJSONArray("changes").jsonItems().associateBy { it.getString("component") }
                ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
                    Column {
                        sliders.forEachIndexed { i, s ->
                            val component = s.getString("component")
                            if (i > 0) HubDivider(0.dp)
                            AgeSliderRow(s, moved[component], changes[component], onGoal = { goal = it }) { stop ->
                                moved = if (stop == s.optInt("now")) moved - component else moved + (component to stop)
                            }
                        }
                    }
                }
                LibrarySectionTitle(StudioText.t("An age you wish for"))
                AgeWishCard(facts, onGoal = { goal = it })
                Text(facts.optString("modelText"), style = Forge.type.caption, color = Forge.sceneInk.secondary)
            }
            said.refusal == "noAge" -> {
                Text(said.refusalText.orEmpty(), style = Forge.type.body, color = Forge.sceneInk.text)
                AgelessCard { AgeLessBuilding(building) }
            }
            else -> AgelessCard { ForgeStateLine(ForgeShown.Failed { changed++ }) }
        }
    }
}

private fun JSONObject.ageStop(at: Int): JSONObject = getJSONArray("stops").let { it.getJSONObject(at.coerceIn(0, it.length() - 1)) }

@Composable
private fun AgeOutcomeCard(outcome: JSONObject, shownLater: String, isMoved: Boolean, onReset: () -> Unit) {
    AgelessCard {
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(ageLessYears(outcome.getDouble("age")), style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.largeTitle, fontWeight = FontWeight.Bold),
                 color = Forge.colors.text)
            if (isMoved) Text(signedYears(outcome.getDouble("change")), Modifier.padding(bottom = 4.dp), style = Forge.type.headline, color = Forge.colors.chargeInk)
        }
        Text(outcome.optString("text"), style = Forge.type.body, color = Forge.colors.text)
        if (isMoved) {
            Text(shownLater, style = Forge.type.caption, color = Forge.colors.textSecondary)
            ForgeTextAction(StudioText.t("Back to today's values"), onClick = onReset)
        }
    }
}

/** One measure: its name, the value the slider stands at, what that would change, and the goal it could become. */
@Composable
private fun AgeSliderRow(slider: JSONObject, stop: Int?, change: JSONObject?, onGoal: (CoreAgeLess.Lever) -> Unit, onStop: (Int) -> Unit) {
    val colors = Forge.colors
    val name = slider.optString("name")
    val now = slider.optInt("now")
    val last = slider.getJSONArray("stops").length() - 1
    val text = slider.ageStop(stop ?: now).optString("text")
    Column(Modifier.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(name, Modifier.weight(1f), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(text, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
        }
        if (last > 0) Slider((stop ?: now).toFloat(), { onStop(Math.round(it)) }, valueRange = 0f..last.toFloat(), steps = maxOf(0, last - 1),
            modifier = Modifier.semantics { contentDescription = name; stateDescription = text },
            colors = SliderDefaults.colors(thumbColor = colors.charge, activeTrackColor = colors.charge, inactiveTrackColor = colors.inset,
                                           activeTickColor = Color.Transparent, inactiveTickColor = Color.Transparent))
        // The answer follows the thumb a moment later: only a line that is about this stop is shown.
        if (stop != null && change != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(StudioText.t("Today: %@", slider.ageStop(now).optString("text")), Modifier.weight(1f), style = Forge.type.caption, color = colors.textSecondary)
                Text(signedYears(change.getDouble("years")), style = Forge.type.caption, color = colors.textSecondary)
            }
            change.str("weightText")?.let { Text(it, style = Forge.type.caption, color = colors.textSecondary) }
            change.optJSONObject("lever")?.let { LeverActions(CoreAgeLess.lever(it), onGoal, plan = false) }
        }
    }
}

/** The age the wearer wishes for in half years, and the fewest weeks of small steps that would lead there. */
@Composable
private fun AgeWishCard(facts: JSONObject, onGoal: (CoreAgeLess.Lever) -> Unit) {
    val context = LocalContext.current
    val wishes = facts.optJSONArray("wishes")
    val count = wishes?.length() ?: 0
    // A year below today is where it starts.
    var place by rememberSaveable { mutableIntStateOf(1) }
    var asked by remember { mutableIntStateOf(0) }
    var way by remember { mutableStateOf<CoreAnswer?>(null) }
    if (wishes == null || count == 0) return
    val at = place.coerceIn(0, count - 1)
    val wished = wishes.getDouble(at)
    LaunchedEffect(facts, wished, asked) {
        way = null
        // Tapping on through the years asks once, for the one it stops at.
        delay(150)
        way = CoreAgeSliders.way(context, wished)
    }
    AgelessCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AgeWishTurn(Icons.Rounded.Remove, StudioText.t("Half a year younger"), enabled = at < count - 1) { place = at + 1 }
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, horizontalAlignment = Alignment.CenterHorizontally) {
                Text(ageLessYears(wished), style = Forge.type.title1.copy(fontWeight = FontWeight.Bold), color = Forge.colors.text)
                Text(StudioText.t("years"), style = Forge.type.caption, color = Forge.colors.textSecondary)
            }
            AgeWishTurn(Icons.Rounded.Add, StudioText.t("Half a year older"), enabled = at > 0) { place = at - 1 }
        }
        val answer = way
        val said = answer?.json
        when {
            answer == null -> ForgeStateLine(ForgeShown.Loading(3))
            said == null -> ForgeStateLine(ForgeShown.Failed { asked++ })
            else -> {
                Text(said.optString("text"), style = Forge.type.body, color = Forge.colors.text)
                said.optJSONArray("steps").jsonItems().forEach { AgeWayStep(it, onGoal) }
                said.str("shownLaterText")?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
            }
        }
    }
}

@Composable
private fun AgeWishTurn(icon: ImageVector, name: String, enabled: Boolean, onClick: () -> Unit) {
    Box(Modifier.size(48.dp).clip(CircleShape).background(Forge.colors.inset).clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = name, tint = if (enabled) Forge.colors.text else Forge.colors.textTertiary)
    }
}

@Composable
private fun AgeWayStep(step: JSONObject, onGoal: (CoreAgeLess.Lever) -> Unit) {
    val colors = Forge.colors
    HubDivider(0.dp)
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(step.optString("name"), Modifier.weight(1f), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(signedYears(step.getDouble("years")), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.chargeInk)
        }
        Text(stringResource(R.string.forge_join_arrow, step.optString("fromText"), step.optString("toText")), style = Forge.type.captionNumber,
             color = colors.textSecondary)
        Text(step.optString("text"), style = Forge.type.body, color = colors.text)
        Text(step.optString("paceText"), style = Forge.type.caption, color = colors.textSecondary)
        step.str("citation")?.let { ForgeSourceLine(it, step.str("url")) }
        step.optJSONObject("lever")?.let { LeverActions(CoreAgeLess.lever(it), onGoal, plan = false) }
    }
}
