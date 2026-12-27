package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.HealthAndSafety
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import com.noop.core.CoreAnswer
import com.noop.core.CoreRunWalk
import com.noop.core.CoreStudio
import com.noop.core.CoreStudio.int
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs
import com.noop.ui.forge.studio.StudioGuidedSessionView
import com.noop.ui.forge.studio.StudioPhotoHeader
import com.noop.ui.forge.studio.StudioReminderScheduler
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import androidx.compose.foundation.clickable
import androidx.compose.ui.Alignment

/**
 * Running with walking breaks (iOS `ForgeRunWalkPage`): one question and the days, then the plan's stages up to five kilometres
 * in one go. Nobody skips a stage; the plan moves on from how the runs went and the wearer can always slow it down. All words
 * and steps come from the core (`studio.runWalk.*`).
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeRunWalkPage(viewModel: AppViewModel, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val key = rememberDataKey("strength", "workouts")
    var again by remember { mutableIntStateOf(0) }
    var state by remember { mutableStateOf<CoreAnswer?>(null) }
    var offer by remember { mutableStateOf<CoreAnswer?>(null) }
    var picked by remember { mutableStateOf<String?>(null) }
    var days by remember { mutableStateOf<Set<Int>>(emptySet()) }
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    var askFailed by remember { mutableStateOf(false) }
    var guided by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(key, again) {
        withContext(Dispatchers.IO) { CoreStudio.load(context) }
        val read = CoreRunWalk.state(context)
        if (read.json?.optString("standing") == "none") {
            val o = CoreRunWalk.offer(context)
            if (days.isEmpty()) o.json?.optJSONArray("suggested")?.let { a -> days = (0 until a.length()).map { a.optInt(it) }.toSet() }
            offer = o
        }
        state = read
    }
    val notSaved = StudioText.t("This could not be saved. Please try again.")

    /** One change: its answer is the new standing, or the plan stays as it is and the page says so. */
    fun change(run: suspend () -> CoreAnswer) {
        scope.launch {
            busy = true
            problem = null
            val out = run()
            if (out.json != null) {
                if (out.json.optBoolean("endOlderPlan")) NoopPrefs.of(context).edit().remove("training.runPlan").apply()
                state = out
                runCatching { StudioReminderScheduler.replanIfChanged(context) }
            } else problem = notSaved
            busy = false
        }
    }

    ForgePlainPage(MoreDest.RunWalk.pageTitle(), onBack) {
        val s = state?.json
        val o = offer?.json
        when {
            state == null -> ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Loading(4)) }
            s == null || (s.optString("standing") == "none" && o == null) ->
                ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(ForgeShown.Failed { state = null; offer = null; again++ }) }
            s.optString("standing") == "none" && o!!.optBoolean("blocked") -> ForgeCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.Rounded.HealthAndSafety, null, tint = Forge.colors.trainingAccent, modifier = Modifier.size(30.dp))
                    Text(o.optString("safety"), style = Forge.type.body, color = Forge.colors.text)
                    ForgeQuietText(StudioText.t("The app starts no running plan while a warning sign is open."))
                }
            }
            s.optString("standing") == "none" -> Offer(o!!, picked, days, busy, problem, onPick = { picked = it }, onDay = { d ->
                days = if (d in days) days - d else if (days.size < o.optInt("maxDays", 4)) days + d else days
            }) { change { CoreRunWalk.start(context, picked, days.sorted()) } }
            else -> {
                Standing(s, onOpen) { today ->
                    guided = JSONObject().put("session", today).put("planId", s.optString("planId")).put("profile", s.optJSONObject("profile") ?: JSONObject())
                        .apply { s.int("week")?.let { put("week", it) } }
                }
                s.optJSONObject("latest")?.let { latest ->
                    RunWalkAskCard(latest, busy, askFailed) { answer ->
                        scope.launch {
                            busy = true
                            val out = CoreRunWalk.finish(context, latest.optInt("week"), latest.optString("sessionId"), 0, finished = true, answer = answer)
                            askFailed = out.json == null
                            if (out.json != null) state = out
                            busy = false
                        }
                    }
                }
                if (s.str("reachedOn") == null) Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    PlanHeading(StudioText.t("You set the pace"))
                    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                        s.optJSONArray("changes").objects().forEachIndexed { i, c ->
                            if (i > 0) Box(Modifier.padding(start = 16.dp).fillMaxWidth().height(ForgeMetrics.hairline).background(Forge.colors.divider))
                            Box(Modifier.fillMaxWidth().heightIn(min = 52.dp)
                                    .clickable(enabled = !busy, role = Role.Button) { change { CoreRunWalk.change(context, c.optString("key")) } }
                                    .padding(horizontal = 16.dp, vertical = 8.dp), contentAlignment = Alignment.CenterStart) {
                                Text(c.optString("text"), style = Forge.type.body, color = Forge.colors.text)
                            }
                        }
                    }
                }
                problem?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
            }
        }
    }
    guided?.let { script ->
        val close: () -> Unit = { guided = null; again++ }
        ForgeOverlayPage(onDismiss = close) {
            BackHandler { close() }
            StudioGuidedSessionView(script = script, heartRate = { viewModel.bpm.value }, onFinish = { close() })
        }
    }
}

@Composable
private fun Offer(o: JSONObject, picked: String?, days: Set<Int>, busy: Boolean, problem: String?, onPick: (String) -> Unit, onDay: (Int) -> Unit, onStart: () -> Unit) {
    val older = o.str("olderPlan")
    StudioPhotoHeader(photo = o.optString("photo"), title = o.optString("title"), height = 200.dp, modifier = Modifier.clip(RoundedCornerShape(ForgeMetrics.cardRadius)))
    Text(o.optString("pitch"), style = Forge.type.body, color = Forge.colors.text)
    if (older != null) ForgeCard(Modifier.fillMaxWidth()) {
        Text(older, style = Forge.type.body, color = Forge.colors.text)
        o.str("olderStepText")?.let { ForgeQuietText(it) }
    } else Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        PlanHeading(o.optString("question"))
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            o.optJSONArray("answers").objects().forEachIndexed { i, a ->
                PlanChoiceRow(a.optString("text"), on = picked == a.optString("key"), divider = i > 0) { onPick(a.optString("key")) }
            }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        PlanHeading(StudioText.t("On which days?"))
        val names = o.optJSONArray("dayNames").objects().let { all ->
            if (com.noop.ui.NoopPrefs.of(LocalContext.current).getString("training.weekStartsOn", null) == "sunday") all.takeLast(1) + all.dropLast(1) else all
        }
        PlanChipGrid(names, 4) { d, m -> PlanChip(d.optString("short"), d.optInt("key") in days, m, name = d.optString("name")) { onDay(d.optInt("key")) } }
        ForgeQuietText(StudioText.t("Two to four days, best with a day off between them."))
    }
    ForgeQuietText(o.optString("safety"))
    problem?.let { Text(it, style = Forge.type.body, color = Forge.colors.text) }
    val answered = older != null || picked != null
    val ready = answered && days.size in o.optInt("minDays", 2)..o.optInt("maxDays", 4)
    PlanSolidButton(StudioText.t(if (older == null) "Start this plan" else "Yes, go on with this one"), "figure.run", busy = busy, enabled = ready, onClick = onStart)
    if (!ready) ForgeQuietText(StudioText.t(if (!answered) "Answer the question first." else "Choose two to four days."))
}

@Composable
private fun Standing(s: JSONObject, onOpen: (MoreDest) -> Unit, onStart: (JSONObject) -> Unit) {
    val reached = s.str("reachedOn") != null
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        StudioPhotoHeader(photo = s.optString("photo"), title = s.optString("now"), eyebrow = s.str("stage"), height = 220.dp,
                          modifier = Modifier.clip(RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius)))
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            // The stages as one row of short bars: done, now, still ahead.
            val stage = s.optString("stage")
            Row(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = stage }, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                repeat(s.optInt("stepCount")) { i ->
                    val step = s.optInt("step")
                    val fill = Forge.colors.trainingAccent
                    Box(Modifier.weight(1f).height(8.dp).background(if (reached || i < step) fill else if (i == step) fill.copy(alpha = 0.45f) else Forge.colors.inset, CircleShape))
                }
            }
            Text(s.optString("next"), style = Forge.type.headline, color = Forge.colors.text)
            if (!reached) ForgeQuietText(s.optString("easy"))
            val today = s.optJSONObject("today")
            val pause = s.str("pauseText")
            when {
                pause != null -> {
                    Text(pause, style = Forge.type.body, color = Forge.colors.text)
                    if (pageReady("planPause")) ForgeTextAction(s.optString("backText"), Forge.colors.trainingAccent) { onOpen(MoreDest.PlanPause) }
                }
                today != null && !s.optBoolean("todayDone") -> PlanSolidButton(s.optString("startText"), "play.fill") { onStart(today) }
                else -> s.str("nextDay")?.let { Text(StudioText.t("Next run: %@", it), style = Forge.type.body, color = Forge.colors.text) }
            }
        }
    }
}
