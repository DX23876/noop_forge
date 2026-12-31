package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.HealthAndSafety
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material3.Icon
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreDaySession
import com.noop.core.CoreRead
import com.noop.core.CoreStudio
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreTraining
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.forge.studio.StudioGuidedSessionView
import com.noop.ui.forge.studio.StudioPhotoHeader
import com.noop.ui.forge.studio.studioSymbol
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** The extra of a start route in the demo build, for a photo round; null in every other build. */
internal fun planDemo(context: android.content.Context, name: String): String? =
    if (com.noop.BuildConfig.DEMO_ROUTES) (context as? android.app.Activity)?.intent?.getStringExtra(name) else null

private suspend fun readDay(context: android.content.Context): CoreAnswer {
    withContext(Dispatchers.IO) { CoreStudio.load(context) }
    return CoreDaySession.today(context, demo = planDemo(context, "demo_daysession"))
}

/** Today's session as the line under "Start training" needs it (iOS `DaySessionModel`); null while it is read or not built. */
@Composable
internal fun rememberDaySession(): JSONObject? {
    val ready = pageReady("daySession")
    val context = LocalContext.current
    val key = rememberDataKey("strength", "workouts")
    var day by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(ready, key) { if (ready) readDay(context).json?.let { day = it } }
    return day
}

/** One line on a day without a plan; the core gives none where a plan, a finished workout or a warning sign speaks. */
@Composable
internal fun ForgeDaySessionLine(day: JSONObject?) {
    val line = day?.str("line") ?: return
    val open = LocalForgeOpenDest.current ?: return
    val symbol = when (day.str("state")) {
        "session" -> day.optJSONObject("session")?.str("symbol")
        "paused" -> "pause.circle"
        else -> "moon.zzz"
    }
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).clickable(role = Role.Button) { open(MoreDest.DaySession) }
            .semantics(mergeDescendants = true) {}.padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(studioSymbol(symbol), null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(24.dp))
        Column(Modifier.weight(1f)) {
            Text(day.optString("title"), style = Forge.type.caption, color = Forge.colors.textSecondary)
            Text(line, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
        }
        Icon(studioSymbol("chevron.right"), null, tint = Forge.colors.textSecondary, modifier = Modifier.size(16.dp))
    }
}

/**
 * The session itself (iOS `ForgeDaySessionPage`): what, how long, how hard, why this one, one button to start, and what would do
 * as well. Every word and the choice come from the core (`studio.day.*`).
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeDaySessionPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val select = LocalForgeTabSelect.current
    val key = rememberDataKey("strength", "workouts")
    var again by remember { mutableIntStateOf(0) }
    var answer by remember { mutableStateOf<CoreAnswer?>(null) }
    // The one taken from "Or this instead".
    var chosen by remember { mutableStateOf<JSONObject?>(null) }
    var guided by remember { mutableStateOf<JSONObject?>(null) }
    var starting by remember { mutableStateOf(false) }
    var notStarted by remember { mutableStateOf(false) }
    var saved by remember { mutableStateOf(false) }
    LaunchedEffect(key, again) { readDay(context).let { if (it.ok || answer?.ok != true) answer = it } }

    /** A routine of the plan, or one the core made for today, in the logger. */
    suspend fun startRoutine(id: String) {
        val draft = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreTraining.startDraft(listOf(id), TrainingStepPrefs.roundArgs(context))
        }
        if (draft == null) notStarted = true
        else { onBack(); ForgeDesign.openTraining = "session"; select(ForgeTab.Training) }
    }

    /** A session of the followed plan, which counts in it. */
    fun startPlanned(row: JSONObject, day: JSONObject) {
        when (row.str("start")) {
            "guided" -> guided = JSONObject().put("session", row.optJSONObject("session")).put("planId", day.optString("planId")).put("profile", day.optJSONObject("profile"))
            "routine" -> row.str("routineId")?.let { id -> scope.launch { starting = true; notStarted = false; startRoutine(id); starting = false } }
        }
    }

    fun start(choice: JSONObject) {
        val session = choice.optJSONObject("session") ?: return
        scope.launch {
            starting = true
            notStarted = false
            val out = CoreDaySession.start(context, session).json
            when (out?.str("start")) {
                "guided" -> guided = JSONObject().put("session", out.optJSONObject("session")).put("profile", out.optJSONObject("profile"))
                "routine" -> startRoutine(out.optString("routineId"))
                else -> notStarted = true
            }
            starting = false
        }
    }

    ForgePlainPage(MoreDest.DaySession.pageTitle(), onBack) {
        val day = answer?.json
        if (saved) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(studioSymbol("checkmark.circle"), null, tint = Forge.colors.text)
            Text(StudioText.t("Saved with your workouts."), style = Forge.type.body, color = Forge.colors.text)
        }
        if (day == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (answer == null) ForgeShown.Loading(4) else ForgeShown.Failed { answer = null; again++ })
            }
            return@ForgePlainPage
        }
        val all = listOfNotNull(day.optJSONObject("session")) + day.optJSONArray("others").objects()
        val shown = chosen?.let { c -> all.firstOrNull { it.toString() == c.toString() } } ?: day.optJSONObject("session")
        if (shown != null) SessionCard(shown, day.optString("startText"), starting, notStarted) { start(shown) }
        else when (day.str("state")) {
            "paused" -> if (day.optBoolean("seeDoctor")) Sentence(day, Icons.Rounded.HealthAndSafety, pauseWay(onOpen))
                        else Sentence(day, studioSymbol("pause.circle"), pauseWay(onOpen))
            "planned" -> {
                val way = StudioText.t("This week's plan") to { onBack(); ForgeDesign.openTraining = "weekPlan"; select(ForgeTab.Training) }
                when (day.str("plan")) {
                    "sessions" -> {
                        day.optJSONArray("planned").objects().forEach { row ->
                            PlannedCard(row, day.optString("startText"), starting, notStarted) { startPlanned(row, day) }
                        }
                        ForgeTextAction(way.first, Forge.colors.trainingAccent, way.second)
                    }
                    "done" -> Sentence(day, studioSymbol("checkmark.circle"), way)
                    "rest" -> { RestPhoto(); Sentence(day, studioSymbol("moon.zzz"), way) }
                    else -> Sentence(day, studioSymbol("calendar"), way)
                }
            }
            "stop" -> Sentence(day, Icons.Rounded.HealthAndSafety)
            "waiting" -> Sentence(day, studioSymbol("bed.double"))
            "done" -> Sentence(day, studioSymbol("checkmark.circle"))
            else -> { RestPhoto(); Sentence(day, studioSymbol("moon.zzz")) }
        }
        val others = all.filter { it !== shown }
        if (others.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            PlanHeading(day.optString("instead"))
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                others.forEachIndexed { i, c ->
                    TrainingGroupRow(studioSymbol(c.str("symbol")), com.noop.ui.forge.studio.studioTint(c.str("tint")), c.optString("what"), c.optString("howLong"), i > 0) { chosen = c }
                }
            }
        }
        if (shown != null) (day.str("restToo") ?: day.str("text"))?.let { ForgeQuietText(it) }
        if (com.noop.ui.BottomBarStyleStore.coachEnabled && day.str("state") in setOf("session", "rest")) {
            val prompt = StudioText.t("Look at my Charge, this week's training and my routines, and suggest what I should train today.")
            ForgeTextAction(StudioText.t("Ask the coach instead"), Forge.colors.trainingAccent) {
                com.noop.ui.CoachHandoff.pendingPrompt = prompt; onBack(); select(ForgeTab.Coach)
            }
        }
    }
    // Without a plan the core saves it as an ordinary workout; the followed plan's own session counts in it.
    guided?.let { script ->
        val close: () -> Unit = { guided = null; again++ }
        ForgeOverlayPage(onDismiss = close) {
            BackHandler { close() }
            StudioGuidedSessionView(script = script, heartRate = { viewModel.bpm.value },
                                    onFinish = { out -> if (out.optBoolean("recorded")) saved = true; close() })
        }
    }
}

@Composable
private fun pauseWay(onOpen: (MoreDest) -> Unit): Pair<String, () -> Unit>? =
    if (pageReady("planPause")) MoreDest.PlanPause.pageTitle() to { onOpen(MoreDest.PlanPause) } else null

/** The photo of its kind with what and how long, then how hard and why, then the one button. */
@Composable
private fun SessionCard(c: JSONObject, startText: String, starting: Boolean, notStarted: Boolean, onStart: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        StudioPhotoHeader(photo = c.optString("photo"), title = c.optString("what"), eyebrow = c.str("howLong"), height = 220.dp,
                          modifier = Modifier.clip(RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius)))
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Fact(Icons.Rounded.Speed, c.optString("howHard"))
            Fact(studioSymbol("lightbulb"), c.optString("why"))
            PlanSolidButton(startText, "play.fill", busy = starting, onClick = onStart)
            if (notStarted) Text(StudioText.t("This could not be started. Please try again."), style = Forge.type.caption, color = Forge.colors.text)
        }
    }
}

/** A session of the followed plan: its photo with name and length, and its start where it has one. */
@Composable
private fun PlannedCard(row: JSONObject, startText: String, starting: Boolean, notStarted: Boolean, onStart: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        StudioPhotoHeader(photo = row.optString("photo"), title = row.optString("title"), eyebrow = row.str("howLong"), height = 220.dp,
                          modifier = Modifier.clip(RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius)))
        if (row.str("start") != null) Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            PlanSolidButton(startText, "play.fill", busy = starting, onClick = onStart)
            if (notStarted) Text(StudioText.t("This could not be started. Please try again."), style = Forge.type.caption, color = Forge.colors.text)
        }
    }
}

@Composable
private fun Fact(icon: ImageVector, text: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(icon, null, tint = Forge.colors.textSecondary, modifier = Modifier.size(22.dp))
        Text(text, style = Forge.type.body, color = Forge.colors.text)
    }
}

/** A day off has a picture too: the shoes that stay by the door. */
@Composable
private fun RestPhoto() = ForgePagePhoto(com.noop.R.drawable.msg_rest_shoes, height = 150.dp)

@Composable
private fun Sentence(day: JSONObject, icon: ImageVector, way: Pair<String, () -> Unit>? = null) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(icon, null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(30.dp))
            Text(day.str("text").orEmpty(), style = Forge.type.headline, color = Forge.colors.text)
            way?.let { (label, go) -> ForgeTextAction(label, Forge.colors.trainingAccent, go) }
        }
    }
}
