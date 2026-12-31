package com.noop.ui.forge

import android.content.Context
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.BatteryFull
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.SportsScore
import androidx.compose.material.icons.rounded.Thermostat
import androidx.compose.material.icons.automirrored.rounded.DirectionsRun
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.noop.analytics.WorkoutSport
import com.noop.core.CoreAnswer
import com.noop.core.CoreRead
import com.noop.core.CoreRecords
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreTraining
import com.noop.core.RecordAttempts
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.LiveWorkoutScreen
import com.noop.ui.NoopPrefs
import com.noop.ui.WorkoutVoicePrefs
import com.noop.ui.forge.studio.studioOnPhoto
import com.noop.ui.forge.studio.studioOnPhotoSecondary
import com.noop.ui.forge.studio.studioSymbol
import com.noop.ui.rememberReduceMotion
import com.noop.ui.rememberRequestLocation
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** The record day, read once for Today, the Training tab and its page (iOS `RecordDayModel`). */
internal object RecordDayState {
    var answer by mutableStateOf<CoreAnswer?>(null)
    private var readFor: Any? = null
    private var reading: CompletableDeferred<Unit>? = null
    // Its own scope: the tab that asked may be left while it reads, and the other one shows the same card.
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    val page: JSONObject? get() = answer?.json

    suspend fun load(context: Context, key: Any, force: Boolean = false) {
        val running = reading
        if (!force && key == readFor) { running?.await(); return }
        readFor = key
        val mine = CompletableDeferred<Unit>()
        reading = mine
        val app = context.applicationContext
        val demo = planDemo(context, "demo_recordday")
        scope.launch {
            try {
                val next = CoreRecords.today(app, demo)
                // A later question won.
                if (reading === mine) {
                    if (next.ok || answer?.ok != true) answer = next
                    next.json?.let { RecordAttempts.settle(app, it) }
                }
            } finally { mine.complete(Unit) }
        }
        mine.await()
    }
}

@Composable
private fun rememberRecordDay(again: Int = 0): JSONObject? {
    val ready = pageReady("recordDay")
    val context = LocalContext.current
    val key = rememberDataKey("strength", "workouts")
    val advice = rememberTrainingGuidance()?.advice
    val unit = TrainingStepPrefs.roundArgs(context).toString()
    LaunchedEffect(ready, key, advice, again, unit) { if (ready) RecordDayState.load(context, listOf(key, advice, again, unit)) }
    return if (ready) RecordDayState.page else null
}

/** The one card of the day a record is in reach, on Today and on the Training tab. Nothing at all on every other day. */
@Composable
internal fun ForgeRecordDaySlot(viewModel: AppViewModel, onOpen: (() -> Unit)? = null) {
    // Before everything that may leave: the live page hangs on it and must outlast the card.
    val starter = rememberRecordStart(viewModel) {}
    val page = rememberRecordDay() ?: return
    val card = page.optJSONObject("card") ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val open = LocalForgeOpenDest.current
    var away by remember(card.str("day")) { mutableStateOf(false) }
    if (away) return
    RecordCard(card, page, starter, onOpen = onOpen ?: open?.let { go -> { go(MoreDest.RecordDay) } }, onDecline = {
        away = true
        scope.launch { CoreRecords.decline(context, card.optString("day")); RecordDayState.answer?.json?.remove("card") }
    })
}

private class RecordStart(val starting: Boolean, val failed: Boolean, val go: (String) -> Unit)

/** The run with its distance and time ready, or the lift as a routine in the logger. */
@Composable
private fun rememberRecordStart(vm: AppViewModel, onLeave: () -> Unit): RecordStart {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val select = LocalForgeTabSelect.current
    var starting by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var live by remember { mutableStateOf(false) }
    val run = rememberRequestLocation { granted ->
        // Without the location the workout starts all the same; the live page says what the record needs.
        val sport = WorkoutSport.all.first { it.name == "Running" }
        vm.startWorkout(sport, gpsEnabled = granted, targetZone = WorkoutVoicePrefs.targetZone(context)) { live = true }
    }
    if (live) Dialog(onDismissRequest = { live = false }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        LiveWorkoutScreen(vm = vm, onClose = { live = false })
    }
    return RecordStart(starting, failed) { day ->
        if (!starting) scope.launch {
            starting = true
            failed = false
            val out = CoreRecords.start(context, day, planDemo(context, "demo_recordday")).json
            val attempt = out?.optJSONObject("attempt")
            when {
                out?.str("start") == "run" && attempt != null -> {
                    RecordAttempts.set(context, attempt)
                    if (vm.activeWorkout.value != null) live = true else run()
                }
                out?.str("start") == "routine" -> if (startPreparedRoutine(context, out.optString("routineId"))) {
                    onLeave(); ForgeDesign.openTraining = "session"; select(ForgeTab.Training)
                } else failed = true
                else -> failed = true
            }
            starting = false
        }
    }
}

/** A routine the core prepared for today as the logger's open session. */
internal suspend fun startPreparedRoutine(context: Context, id: String): Boolean = withContext(Dispatchers.IO) {
    CoreRead.open(context)
    CoreTraining.startDraft(listOf(id), TrainingStepPrefs.roundArgs(context)) != null
}

/**
 * A photo as large as the card with the goal set big on it (iOS `ForgeRecordDayCard`). It opens on the best so far and rolls to
 * what is possible today, once; then why today, and one button.
 */
@Composable
private fun RecordCard(card: JSONObject, page: JSONObject, start: RecordStart, onOpen: (() -> Unit)?, onDecline: (() -> Unit)?) {
    val outcome = card.str("outcome")
    Box(Modifier.fillMaxWidth().heightIn(min = 440.dp).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(ForgePhoto.shade)) {
        RecordPhoto("recordPhoto_" + card.optString("photo"), Modifier.matchParentSize())
        Box(Modifier.matchParentSize().background(Brush.verticalGradient(
            0f to ForgePhoto.shade.copy(alpha = 0.45f), 0.2f to ForgePhoto.shade.copy(alpha = 0f), 0.34f to ForgePhoto.shade.copy(alpha = 0.1f),
            0.6f to ForgePhoto.shade.copy(alpha = 0.72f), 1f to ForgePhoto.shade.copy(alpha = 0.94f))))
        Row(Modifier.fillMaxWidth().heightIn(min = 60.dp)
                .then(if (onOpen == null) Modifier.semantics(mergeDescendants = true) { heading() } else Modifier.clickable(role = Role.Button, onClick = onOpen))
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Rounded.SportsScore, null, tint = studioOnPhoto, modifier = Modifier.size(22.dp))
            Text(page.optString("title"), Modifier.weight(1f), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = studioOnPhoto)
            if (onOpen != null) Icon(studioSymbol("chevron.right"), null, tint = studioOnPhoto, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 200.dp, bottom = if (outcome == null && onDecline != null) 8.dp else 20.dp),
               verticalArrangement = Arrangement.spacedBy(16.dp)) {
            if (outcome == null) Call(card, page, start, onDecline) else Outcome(card)
        }
    }
}

@Composable
private fun Call(card: JSONObject, page: JSONObject, start: RecordStart, onDecline: (() -> Unit)?) {
    val exercise = card.str("exercise")
    val figure = card.optString("figure")
    Column(Modifier.semantics(mergeDescendants = true) {}) {
        exercise?.let { Text(it, style = Forge.type.title2, color = studioOnPhoto) }
        Text(card.optString("figureLead"), style = if (exercise == null) Forge.type.title2 else Forge.type.subhead.copy(fontWeight = FontWeight.Medium),
             color = if (exercise == null) studioOnPhoto else studioOnPhotoSecondary)
        RollingFigure(card.optString("day"), card.str("figureFrom") ?: figure, figure)
        Text(card.optString("best"), style = Forge.type.body, color = studioOnPhotoSecondary)
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            // Three marks and the words that say the same.
            Row(Modifier.width(24.dp).clearAndSetSemantics {}, horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally)) {
                repeat(3) { n ->
                    Box(Modifier.size(5.dp, 14.dp).background(studioOnPhoto.copy(alpha = if (n < card.optInt("chanceLevel")) 1f else 0.3f), CircleShape))
                }
            }
            Text(card.optString("chanceText"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = studioOnPhoto)
        }
        card.optJSONArray("reasons").objects().forEach { reason ->
            Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(reasonIcon(reason.optString("id")), null, tint = studioOnPhotoSecondary, modifier = Modifier.width(24.dp).size(20.dp))
                Text(reason.optString("text"), style = Forge.type.body, color = studioOnPhoto)
            }
        }
    }
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        PlanSolidButton(page.optString("startText"), "play.fill", busy = start.starting) { start.go(card.optString("day")) }
        if (start.failed) Text(StudioText.t("This could not be started. Please try again."), Modifier.padding(top = 4.dp), style = Forge.type.caption, color = studioOnPhoto)
        if (onDecline != null) Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = onDecline), contentAlignment = Alignment.Center) {
            Text(page.optString("notTodayText"), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = studioOnPhoto)
        }
    }
}

@Composable
private fun Outcome(card: JSONObject) {
    Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(card.str("exercise") ?: card.optString("goal"), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = studioOnPhotoSecondary)
        Text(card.optString("outcomeHead"), style = Forge.type.title1.copy(fontWeight = FontWeight.Bold), color = studioOnPhoto)
        Text(card.optString("outcomeLine"), style = Forge.type.body, color = studioOnPhoto)
    }
}

private const val ROLLED = "records.rolled"

/** The figure digit by digit, from the best so far to today's goal. Once a day, and not at all with reduced motion. */
@Composable
private fun RollingFigure(day: String, from: String, to: String) {
    val prefs = NoopPrefs.of(LocalContext.current)
    val still = rememberReduceMotion()
    var shown by remember(day, to) { mutableStateOf(if (still || prefs.getString(ROLLED, null) == day) to else from) }
    LaunchedEffect(day, to) {
        if (shown == to) return@LaunchedEffect
        delay(700)
        prefs.edit().putString(ROLLED, day).apply()
        shown = to
    }
    val style = numberStyle(Forge.type.heroNumber, if (to.length > 7) 46 else 76, FontWeight.Medium).copy(fontFeatureSettings = "tnum")
    Row(Modifier.clearAndSetSemantics { contentDescription = to }) {
        shown.forEachIndexed { i, c ->
            if (still) Text(c.toString(), style = style, color = studioOnPhoto, maxLines = 1)
            else AnimatedContent(c, transitionSpec = {
                (slideInVertically(tween(900, delayMillis = i * 60)) { it } + fadeIn(tween(500, delayMillis = i * 60))) togetherWith
                    (slideOutVertically(tween(900, delayMillis = i * 60)) { -it } + fadeOut(tween(400, delayMillis = i * 60)))
            }, label = "record") { Text(it.toString(), style = style, color = studioOnPhoto, maxLines = 1) }
        }
    }
}

private fun reasonIcon(why: String): ImageVector = when (why) {
    "recentRun" -> Icons.AutoMirrored.Rounded.DirectionsRun
    "recentSet" -> Icons.Rounded.FitnessCenter
    "coolAir" -> Icons.Rounded.Thermostat
    "rested" -> Icons.Rounded.Bedtime
    else -> Icons.Rounded.BatteryFull
}

/** The photo the core names, from its top edge: faces stay in the picture, the words stand below. */
@Composable
private fun RecordPhoto(name: String, modifier: Modifier) {
    val id = com.noop.ui.forge.studio.studioPhoto(name)
    if (id != 0) Image(painterResource(id), contentDescription = null, contentScale = ContentScale.Crop, alignment = Alignment.TopCenter, modifier = modifier)
}

/**
 * The record day in full (iOS `ForgeRecordDayPage`): the card or why there is none, how it comes about, and every attempt, also the
 * ones that did not work out.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeRecordDayPage(viewModel: AppViewModel, onBack: () -> Unit, @Suppress("UNUSED_PARAMETER") onOpen: (MoreDest) -> Unit) {
    var again by remember { mutableIntStateOf(0) }
    val page = rememberRecordDay(again)
    val start = rememberRecordStart(viewModel, onBack)
    ForgePlainPage(MoreDest.RecordDay.pageTitle(), onBack) {
        if (page == null) {
            ForgeCard(Modifier.fillMaxWidth()) {
                ForgeStateLine(if (RecordDayState.answer == null) ForgeShown.Loading(4) else ForgeShown.Failed { RecordDayState.answer = null; again++ })
            }
            return@ForgePlainPage
        }
        // The page's blocks stand in the core for both phones (`RecordDayPageBlock`): no else here, so that none is left out.
        RecordDayPageBlock.entries.forEach { block ->
            when (block) {
                RecordDayPageBlock.Today -> {
                    val card = page.optJSONObject("pageCard")
                    val quiet = page.str("quiet")
                    if (card != null) {
                        RecordCard(card, page, start, onOpen = null, onDecline = null)
                        if (card.str("outcome") == null) card.str("care")?.let { Text(it, style = Forge.type.body, color = Forge.colors.textSecondary) }
                    } else if (quiet != null) ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                        RecordPhoto("recordPhoto_" + (page.str("quietPhoto") ?: "run_f"),
                                    Modifier.fillMaxWidth().height(200.dp).clip(RoundedCornerShape(topStart = ForgeMetrics.cardRadius, topEnd = ForgeMetrics.cardRadius)))
                        Text(quiet, Modifier.padding(16.dp), style = Forge.type.headline, color = Forge.colors.text)
                    }
                }
                RecordDayPageBlock.How -> {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        PlanHeading(page.optString("whenTitle"))
                        Text(page.optString("when"), style = Forge.type.body, color = Forge.colors.text)
                    }
                }
                RecordDayPageBlock.Attempts -> {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        Row(verticalAlignment = Alignment.Bottom) {
                            Box(Modifier.weight(1f)) { PlanHeading(page.optString("listTitle")) }
                            page.str("tally")?.let { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
                        }
                        val attempts = page.optJSONArray("attempts").objects()
                        if (attempts.isEmpty()) Text(page.optString("listEmpty"), style = Forge.type.body, color = Forge.colors.textSecondary)
                        else {
                            ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
                                Column { attempts.forEachIndexed { i, a -> if (i > 0) RecordHairline(); AttemptRow(a) } }
                            }
                            Text(page.optString("listNote"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun RecordHairline() = Box(Modifier.fillMaxWidth().padding(start = 16.dp).height(1.dp).background(Forge.colors.divider))

@Composable
private fun AttemptRow(a: JSONObject) {
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}.padding(horizontal = 16.dp, vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) {
            Text(a.optString("goal"), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(listOfNotNull(a.str("exercise"), a.str("date")).joinToString(" · "), style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
        Column(horizontalAlignment = Alignment.End) {
            a.str("result")?.let { Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text) }
            Text(a.optString("word"), style = Forge.type.caption, color = if (a.str("outcome") == "reached") Forge.colors.goodInk else Forge.colors.textSecondary)
        }
    }
}
