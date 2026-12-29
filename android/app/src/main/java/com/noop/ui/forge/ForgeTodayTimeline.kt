package com.noop.ui.forge

import com.noop.ui.Palette
import android.content.Context
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material.icons.rounded.WbTwilight
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import com.noop.R
import com.noop.core.CoreRead
import com.noop.core.CoreTimeline
import com.noop.core.StudioText
import com.noop.data.WorkoutRow
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.legibleOnWash
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt

/** What Today's timeline works out without the store. */
internal object TodayTimeline {
    /** "7:26": hours and minutes, as iOS's `hoursMinutes`. */
    fun hoursMinutes(minutes: Double): String {
        val total = Math.round(minutes).toInt()
        return "%d:%02d".format(Locale.ROOT, total / 60, total % 60)
    }

    /** The days on the rail: today's newest three blocks, or everything and yesterday once [open]. What was put away a
     *  moment ago ([gone]) leaves at once, before the core answered. */
    fun shown(timeline: CoreTimeline.Timeline, open: Boolean, gone: Set<String> = emptySet()): List<CoreTimeline.Day> =
        timeline.days.filter { open || it.id == timeline.today }.map { day ->
            val blocks = day.blocks.map { b -> b.copy(entries = b.entries.filter { it.id !in gone }) }.filter { it.entries.isNotEmpty() }
            day.copy(blocks = if (open) blocks else blocks.take(3))
        }

    /** Minutes asleep: the staged ones, else the night less its time awake. */
    fun asleep(night: CoreRead.Night): Double {
        val m = night.minutes.orEmpty()
        val staged = (m["deep"] ?: 0.0) + (m["rem"] ?: 0.0) + (m["light"] ?: 0.0)
        return if (staged > 0) staged else (night.endTs - night.startTs) / 60.0 - (m["wake"] ?: 0.0)
    }
}

/** One read of the page: the core's timeline and the rows beside it that its entries name. */
private class TimelineRead(val timeline: CoreTimeline.Timeline, val nights: Map<Long, CoreRead.Night>,
                           val restByDay: Map<String, Double>, val weightChange: Double?,
                           /** The coach's suggestion for today waits for an answer. */
                           val proposal: Boolean)

/** What the wearer opened, asked for or put away on the rail, and where a tap leads. */
private class TimelineHost(val context: Context, private val scope: CoroutineScope, val openWorkout: (WorkoutRow) -> Unit,
                           val onSleep: () -> Unit, val onOpen: (MoreDest) -> Unit, private val openCoach: () -> Unit) {
    var asking by mutableStateOf(emptySet<String>())
    var opened by mutableStateOf(emptySet<String>())
    var gone by mutableStateOf(emptySet<String>())
    var askLessOften by mutableStateOf<String?>(null)
    var why by mutableStateOf<CoreTimeline.Entry?>(null)
    var moment by mutableStateOf<com.noop.core.CoreMoments.Line?>(null)

    fun toggle(id: String) { opened = if (id in opened) opened - id else opened + id }

    fun quietly(work: () -> Unit) { scope.launch(Dispatchers.IO) { work() } }

    /** One model call for what stands under [id], with a spinner there until it is done. */
    fun ask(id: String, work: suspend () -> Unit) {
        if (id in asking) return
        asking = asking + id
        scope.launch { try { withContext(Dispatchers.IO) { work() } } finally { asking = asking - id } }
    }

    fun hide(id: String) { gone = gone + id; quietly { CoreTimeline.hide(id) } }

    /** The chat with the note [e] in view; [question] is sent there. */
    fun chat(e: CoreTimeline.Entry, question: String? = null) {
        scope.launch {
            e.sourceId?.let { id -> withContext(Dispatchers.IO) { CoreTimeline.focus(id) } }
            question?.let { com.noop.ui.CoachHandoff.pendingPrompt = it }
            openCoach()
        }
    }

    /** A reply: answered under the note when the coach can, else in the chat. */
    fun reply(e: CoreTimeline.Entry, text: String) {
        val id = e.sourceId ?: return
        ask(e.id) { if (!CoreTimeline.answer(context, id, text)) withContext(Dispatchers.Main) { chat(e, text) } }
    }

    fun rate(e: CoreTimeline.Entry, value: Int) {
        val id = e.sourceId ?: return
        val origin = e.origin ?: return
        quietly { if (CoreTimeline.rate(id, origin, value)) askLessOften = e.id }
    }
}

/** What the entries read beside themselves. */
private class TimelineFacts(val read: TimelineRead, val workouts: Map<String, WorkoutRow>, val night: ChargeNight, val charge: Double?,
                            val effort: Double?, val target: ClosedFloatingPointRange<Double>?, val coachOn: Boolean,
                            val adviceGiven: Boolean, val seenBefore: Long, val viewModel: AppViewModel)

/**
 * Today's timeline as the new iOS design draws it (`ForgeTodayView.dayList`): the day as a rail, newest first, the time on
 * the left, a dot on a thin line per block, a "Now" mark on top and a divider where yesterday starts. What stands in it
 * is the core's (`CoreTimeline`), the same list the iPhone draws; here it is only laid out and its entries opened.
 *
 * [charge] is the one the ring shows, [ownCharge] only today's own; [ready] once the rings were read.
 */
@Composable
internal fun ForgeTodayTimeline(viewModel: AppViewModel, undo: ForgeUndoState, ready: Boolean, charge: Double?, ownCharge: Double?,
                                effort: Double?, nightPending: Boolean, onSleep: () -> Unit, onOpen: (MoreDest) -> Unit = {},
                                /** The whole day on its own page. */
                                onAll: () -> Unit = {}) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val openWorkout = rememberWorkoutOpener(viewModel)
    val coachPage = LocalForgeOpenCoach.current
    val select = LocalForgeTabSelect.current
    val host = remember { TimelineHost(context, scope, openWorkout, onSleep, onOpen) { coachPage?.invoke(null) ?: select(ForgeTab.Coach) } }
    val workouts by viewModel.workouts.collectAsState()
    val now by produceState(System.currentTimeMillis() / 1000) { while (true) { delay(60_000); value = System.currentTimeMillis() / 1000 } }
    val coachOn = com.noop.ui.BottomBarStyleStore.coachEnabled
    val adviceId by TodayHints.coachHintId.collectAsState()
    val momentum by TodayHints.momentumKinds.collectAsState()
    val debtGrows = "sleepCatchUp" in momentum
    val needRevision by com.noop.alarm.WindDownStore.needRevision.collectAsState()
    val needMin = remember(needRevision) { com.noop.alarm.WindDownStore.from(context).sleepNeedMinutes }
    val bedtime = rememberTomorrowWake(viewModel).minusMinutes(needMin.toLong()).toEpochSecond()
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val entryRevision by CoreTimeline.revision.collectAsState()
    // A meal logged from the plus over Today, which moves no other counter.
    val foodKey = rememberDataKey("food")
    // The evening report comes with the clock and not with new data, so the page also reads again each quarter hour.
    val read by produceCachedState<TimelineRead?>(TIMELINE_KEY, null, coreRevision, entryRevision, foodKey, ready, charge, ownCharge,
                                                  adviceId, debtGrows, bedtime, coachOn, workouts, now / 900) {
        // Not before the rings: the core compares a note's figures against them.
        if (!ready) ForgeTabCache.get<Any>(TIMELINE_KEY) as? TimelineRead
        else withContext(Dispatchers.IO) {
            readTimeline(context, workouts, bedtime, debtGrows, adviceId, coachOn, charge, ownCharge)
        }
    }
    val seenBefore = rememberSeenBefore(context)
    var open by rememberSaveable { mutableStateOf(false) }
    val hiddenMoments by MarkedMomentsUi.hidden.collectAsState()
    val night = rememberChargeNight(viewModel)
    val target = todayEffortTarget(ownCharge)
    val adviceGiven = rememberTrainingGuidance() != null
    val withinRange = rememberCalmDay(viewModel)
    val calm = withinRange && !nightPending && read != null
    val byId = remember(workouts) { workouts.associateBy(CoreTimeline::workoutId) }

    val days = read?.let { TodayTimeline.shown(it.timeline, open, host.gone + hiddenMoments.map { ts -> "moment-$ts" }) }.orEmpty()
    val today = days.firstOrNull { it.id == read?.timeline?.today }
    Column {
        Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space3, bottom = ForgeMetrics.space3),
            verticalAlignment = Alignment.Bottom) {
            // The canvas text colour, as iOS's `ForgeSectionTitle`: the rail sits below the scene, where scene ink
            // (white over the picture) all but vanished on the light canvas.
            ForgeSectionLabel(stringResource(R.string.forge_timeline_title), style = Forge.type.title2,
                              color = Forge.colors.text, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.forge_tl_show_all), style = Forge.type.subhead, color = Forge.colors.accent,
                 modifier = Modifier.clickable(role = Role.Button, onClick = onAll).padding(4.dp))
        }
        val r = read
        // An empty day says why, but not while the calm line already speaks for it.
        if (r != null && today?.blocks.isNullOrEmpty() && !(calm && today != null)) {
            DayLine(if (r.timeline.hasHeartRate) StudioText.t("Nothing logged yet today. Workouts, meals and notes from the coach appear here as the day goes on.")
                    else StudioText.t("No heart rate from the strap yet today. The day fills in here once it syncs."))
        }
        if (calm && today != null) DayLine(StudioText.t("A calm day so far: your values are within your range."))
        NowMark(time(context, now))
        if (r == null) return@Column
        val facts = TimelineFacts(r, byId, night, charge, effort, target, coachOn, adviceGiven, seenBefore, viewModel)
        days.forEach { day ->
            if (day.id != r.timeline.today) DayDivider(day.date)
            day.blocks.forEach { block ->
                // Several small events keep their own times in their rows; the rail marks the block.
                if (block.rows) Railed(null, Forge.colors.textTertiary) { RowsCard(block.entries, host, facts, undo) }
                else block.entries.forEach { e ->
                    Railed(if (e.timed) time(context, e.date) else null, railTint(e.kind)) { EntryCard(e, host, facts, undo) }
                }
            }
        }
    }
    if (read != null) ForgeTextAction(if (open) stringResource(R.string.forge_hint_show_less) else StudioText.t("Earlier entries")) { open = !open }
    host.why?.let { CoachWhySheet(it) { host.why = null } }
    host.moment?.let { MarkedMomentDialog(it, undo) { host.moment = null } }
}

private const val TIMELINE_KEY = "today.timeline"

private suspend fun readTimeline(context: Context, workouts: List<WorkoutRow>, bedtime: Long, debtGrows: Boolean, adviceId: String?,
                                 coachOn: Boolean, charge: Double?, ownCharge: Double?): TimelineRead? {
    CoreRead.open(context)
    if (coachOn) com.noop.core.CoreCoach.configureFromStores(context)
    val now = System.currentTimeMillis() / 1000
    val from = now - 3 * 86_400
    val nights = CoreRead.nights(from, now)
    // The running fast keeps its notification; the ended ones are worded by the core as the Nutrition card words them.
    val fasting = com.noop.core.CoreFasting.state(context, days = 3)
    FastingNotification.follow(context, fasting?.running)
    val body = com.noop.core.CoreBody.snapshot(context, days = 30)
    val scale = UnitPrefs.effortScale(context).raw
    val timeline = CoreTimeline.read(CoreTimeline.args(
        now, workouts, nights.map { Triple(it.startTs, it.endTs, TodayTimeline.asleep(it)) }, CoreRead.naps(from, now),
        body?.weighIns.orEmpty(), com.noop.core.CoreEcg.readings(endingFrom = from).orEmpty(), fasting?.ended.orEmpty(),
        com.noop.core.CoreMoments.lines(context, from, now), bedtime, debtGrows, adviceId, coachOn, charge, ownCharge, scale,
        com.noop.analytics.HydrationStore.lastDrinks(context, 3))) ?: return null
    val day = LocalDate.now()
    val today = com.noop.ui.logicalDayNow(ZoneId.systemDefault()).toString()
    return TimelineRead(
        timeline, nights.associateBy { it.endTs },
        CoreRead.series(CoreRead.Metric.Rest, day.minusDays(3).toString(), day.toString()).associate { it.day to it.value },
        body?.weightChangeKg,
        proposal = coachOn && runCatching { com.noop.core.CoreCoach.plan(scale)?.pending?.any { it.day == today } }.getOrNull() == true)
}

/** When the wearer last left Today (0 on the first visit): what is newer carries a dot, like an unread mail. */
@Composable
private fun rememberSeenBefore(context: Context): Long {
    val prefs = remember { NoopPrefs.of(context) }
    var before by remember { mutableLongStateOf(prefs.getLong(SEEN_KEY, 0L)) }
    fun left() = prefs.edit().putLong(SEEN_KEY, System.currentTimeMillis() / 1000).apply()
    LifecycleEventEffect(Lifecycle.Event.ON_START) { before = prefs.getLong(SEEN_KEY, 0L) }
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) { left() }
    DisposableEffect(Unit) { onDispose { left() } }
    return before
}

private const val SEEN_KEY = "forge.timeline.seenAt"

/** Whether nothing speaks today, a vital was measured last night and every vital sits in the wearer's usual range, asked
 *  of the figures the Health tab counts from (iOS `calmSoFar`). */
@Composable
private fun rememberCalmDay(viewModel: AppViewModel): Boolean {
    val notice by TodayHints.hasNotice.collectAsState()
    val vitals = com.noop.ui.rememberLatestVitals(viewModel)
    val today = com.noop.ui.logicalDayNow(ZoneId.systemDefault()).toString()
    return !notice && vitals.any { it.key in BANDED_KEYS && it.value != null && it.readingDay == today } &&
        vitalsInRange(vitals)?.let { (inside, of) -> inside == of } == true
}

// The rail.

/** The column the times stand in, wider where the clock has twelve hours. */
@Composable
private fun railTimeWidth(): Dp = if (com.noop.ui.ClockPrefs.uses24Hour(LocalContext.current)) 44.dp.withText() else 62.dp.withText()

private val RAIL_LINE = 20.dp

/** The thin line the day hangs on, drawn through the dot column of every row. */
private fun Modifier.railLine(timeWidth: Dp, color: Color): Modifier = drawBehind {
    val x = (timeWidth + RAIL_LINE / 2).toPx()
    drawLine(color, Offset(x, 0f), Offset(x, size.height), 1.dp.toPx())
}

/** One block of the day: its time on the left, a dot in its colour on the line, the card. */
@Composable
private fun Railed(time: String?, tint: Color, content: @Composable () -> Unit) {
    val timeWidth = railTimeWidth()
    Row(Modifier.fillMaxWidth().railLine(timeWidth, Forge.colors.divider).padding(bottom = 12.dp)) {
        Text(time.orEmpty(), style = Forge.type.captionNumber, color = Forge.colors.textSecondary, maxLines = 1, textAlign = TextAlign.End,
             modifier = Modifier.width(timeWidth).padding(end = 6.dp, top = 14.dp))
        Box(Modifier.width(RAIL_LINE).padding(top = 18.dp), contentAlignment = Alignment.TopCenter) {
            Box(Modifier.size(12.dp).background(Forge.colors.canvas, CircleShape), contentAlignment = Alignment.Center) {
                Box(Modifier.size(8.dp).background(tint, CircleShape))
            }
        }
        Box(Modifier.weight(1f)) { content() }
    }
}

/** Where the reader stands in the day. */
@Composable
private fun NowMark(now: String) {
    val timeWidth = railTimeWidth()
    Row(Modifier.fillMaxWidth().railLine(timeWidth, Forge.colors.divider).padding(bottom = 12.dp).semantics(mergeDescendants = true) { },
        verticalAlignment = Alignment.CenterVertically) {
        Text(now, style = Forge.type.captionNumber.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.effortInk, maxLines = 1,
             textAlign = TextAlign.End, modifier = Modifier.width(timeWidth).padding(end = 6.dp))
        Box(Modifier.width(RAIL_LINE), contentAlignment = Alignment.Center) {
            Box(Modifier.size(10.dp).background(Forge.colors.effort, CircleShape))
        }
        Text(stringResource(R.string.forge_timeline_now), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Color.White,
             modifier = Modifier.background(Forge.colors.effort, CircleShape).padding(horizontal = 8.dp, vertical = 3.dp))
    }
}

/** Where yesterday begins: a solid dot, its name in bold and its date in grey. */
@Composable
private fun DayDivider(date: Long) {
    val timeWidth = railTimeWidth()
    val locale = Locale.getDefault()
    val pattern = remember(locale) { android.text.format.DateFormat.getBestDateTimePattern(locale, "EEEdMMM") }
    Row(Modifier.fillMaxWidth().railLine(timeWidth, Forge.colors.divider).padding(top = 4.dp, bottom = 16.dp)
            .semantics(mergeDescendants = true) { heading() }, verticalAlignment = Alignment.CenterVertically) {
        Spacer(Modifier.width(timeWidth))
        Box(Modifier.width(RAIL_LINE), contentAlignment = Alignment.Center) {
            Box(Modifier.size(10.dp).background(Forge.colors.text, CircleShape))
        }
        Text(stringResource(R.string.today_day_yesterday), style = Forge.type.headline.copy(fontWeight = FontWeight.Bold), color = Forge.colors.text)
        Spacer(Modifier.width(ForgeMetrics.space2))
        Text(Instant.ofEpochSecond(date).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern(pattern, locale)),
             style = Forge.type.body, color = Forge.colors.textSecondary, maxLines = 1)
    }
}

@Composable
private fun DayLine(text: String) {
    ForgeCard(Modifier.fillMaxWidth().padding(bottom = 12.dp), contentPadding = 16.dp) {
        Text(text, style = Forge.type.body, color = Forge.colors.textSecondary)
    }
}

/** What kind of moment it is, in the colours the rest of the app uses for it. */
@Composable
private fun railTint(kind: String): Color = when (kind) {
    "coach" -> Forge.colors.accent
    "workout", "walks" -> Forge.colors.effort
    "wake", "nap", "dayEnd" -> Forge.colors.rest
    "meal", "fast" -> Forge.colors.food
    else -> Forge.colors.textTertiary
}

// The cards.

/** A large entry on its own card; its time stands on the rail beside it. */
@Composable
private fun EntryCard(e: CoreTimeline.Entry, host: TimelineHost, facts: TimelineFacts, undo: ForgeUndoState) {
    var menu by remember(e.id) { mutableStateOf(false) }
    Box {
        ForgeCard(Modifier.fillMaxWidth().entryTouch(entryOpen(e, host, facts)) { menu = true }, contentPadding = 16.dp) {
            EntryBody(e, null, host, facts)
        }
        if (isNew(e, facts)) NewDot(Modifier.align(Alignment.TopEnd).padding(5.dp))
        EntryMenu(e, menu, host, undo) { menu = false }
    }
}

/** Neighbouring small events as rows of one card, so a busy day reads as a few blocks rather than a dozen equal cards. */
@Composable
private fun RowsCard(entries: List<CoreTimeline.Entry>, host: TimelineHost, facts: TimelineFacts, undo: ForgeUndoState) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        entries.forEachIndexed { i, e ->
            if (i > 0) Box(Modifier.fillMaxWidth().padding(start = 60.dp).height(ForgeMetrics.hairline).background(Forge.colors.divider))
            var menu by remember(e.id) { mutableStateOf(false) }
            Box {
                Box(Modifier.fillMaxWidth().entryTouch(entryOpen(e, host, facts)) { menu = true }.padding(horizontal = 16.dp, vertical = 12.dp)) {
                    EntryBody(e, if (e.timed) time(host.context, e.date) else null, host, facts)
                }
                if (isNew(e, facts)) NewDot(Modifier.align(Alignment.TopStart).padding(start = 8.dp, top = 10.dp))
                EntryMenu(e, menu, host, undo) { menu = false }
            }
        }
    }
}

private fun isNew(e: CoreTimeline.Entry, facts: TimelineFacts): Boolean = facts.seenBefore > 0 && e.date > facts.seenBefore

@Composable
private fun NewDot(modifier: Modifier) {
    val new = StudioText.t("New")
    Box(modifier.size(8.dp).background(Forge.colors.accent, CircleShape).semantics { contentDescription = new })
}

/** A tap opens what the entry is about, holding it opens its menu. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Modifier.entryTouch(onOpen: (() -> Unit)?, onHold: () -> Unit): Modifier {
    val more = StudioText.t("More")
    return if (onOpen != null) combinedClickable(role = Role.Button, onLongClickLabel = more, onLongClick = onHold, onClick = onOpen)
           else pointerInput(Unit) { detectTapGestures(onLongPress = { onHold() }) }.semantics { onLongClick(more) { onHold(); true } }
}

/** Where a tap on the entry leads; null for the day's close, which stands for itself. */
private fun entryOpen(e: CoreTimeline.Entry, host: TimelineHost, facts: TimelineFacts): (() -> Unit)? = when (e.kind) {
    "coach" -> ({ host.chat(e) })
    "workout" -> facts.workouts[e.sourceId]?.let { row -> { host.openWorkout(row) } }
    "walks" -> ({ host.toggle(e.id) })
    "wake", "nap" -> host.onSleep
    "weight" -> ({ host.onOpen(MoreDest.Weight) })
    "drink" -> ({ host.onOpen(MoreDest.Hydration) })
    "food" -> ({ host.onOpen(MoreDest.EnergyDay) })
    "journal" -> ({ host.onOpen(MoreDest.Insights) })
    "meal", "fast" -> ({ host.onOpen(MoreDest.Food) })
    "ecg" -> ({ host.onOpen(MoreDest.Ecg) })
    "moment" -> momentLine(e)?.let { line -> { host.moment = line } }
    else -> null
}

private fun momentLine(e: CoreTimeline.Entry): com.noop.core.CoreMoments.Line? =
    e.sourceId?.toLongOrNull()?.let { com.noop.core.CoreMoments.Line(it, e.detail.takeIf(String::isNotEmpty), e.value?.toInt()) }

/** Holding an entry: put it away, ask why, hear its kind less often or not at all, or correct what it shows. */
@Composable
private fun EntryMenu(e: CoreTimeline.Entry, open: Boolean, host: TimelineHost, undo: ForgeUndoState, onDismiss: () -> Unit) {
    DropdownMenu(expanded = open, onDismissRequest = onDismiss) {
        @Composable fun item(text: String, act: () -> Unit) =
            DropdownMenuItem(text = { Text(text, style = Forge.type.body) }, onClick = { onDismiss(); act() })
        item(StudioText.t("Hide")) { host.hide(e.id) }
        when (e.kind) {
            "coach" -> {
                item(StudioText.t("Why am I seeing this?")) { host.why = e }
                e.noteKind?.let { kind ->
                    item(StudioText.t("Less often")) { host.quietly { CoreTimeline.lessOften(kind) } }
                    item(StudioText.t("Turn this kind off")) { host.quietly { CoreTimeline.noteKind(kind, false) } }
                }
            }
            "wake", "nap" -> item(StudioText.t("Correct the night")) { host.onSleep() }
            "moment" -> momentLine(e)?.let { line ->
                item(StudioText.t("Note")) { host.moment = line }
                item(StudioText.t("Delete")) { MarkedMomentsUi.delete(host.context, line.ts, undo) }
            }
        }
    }
}

@Composable
private fun EntryBody(e: CoreTimeline.Entry, time: String?, host: TimelineHost, facts: TimelineFacts) {
    val context = host.context
    val colors = Forge.colors
    when (e.kind) {
        "coach" -> CoachEntry(e, host, facts)
        "workout" -> facts.workouts[e.sourceId]?.let { WorkoutEntry(it, time, facts.read.timeline.usual[e.sourceId]) }
        "wake" -> WakeEntry(e, host, facts)
        "nap" -> FactRow(Icons.Rounded.Bedtime, colors.rest, stringResource(R.string.forge_timeline_nap), "",
                         e.value?.let(TodayTimeline::hoursMinutes), StudioText.t("h asleep"), time)
        "walks" -> WalksEntry(e, time, host, facts)
        "weight" -> {
            val units = UnitPrefs.system(context)
            FactRow(Icons.Rounded.MonitorWeight, colors.rest, stringResource(R.string.forge_tl_weight),
                    facts.read.weightChange?.let {
                        stringResource(R.string.forge_tl_weight_30, UnitFormatter.massFromKilograms(it, units).replace("-", "−"))
                    }.orEmpty(),
                    e.value?.let { "%.1f".format(Locale.getDefault(), UnitFormatter.mass(it, units)) }, UnitFormatter.massUnit(units), time)
        }
        "drink" -> {
            val units = UnitPrefs.system(context)
            val goal = rememberWaterGoal(facts.viewModel)
            val total = remember(e.value, units, goal) { com.noop.core.CoreWater.total(e.value ?: 0.0, units, goal?.toDouble()) }
            FactRow(Icons.Rounded.WaterDrop, Palette.metricCyan, StudioText.t("Drink"), StudioText.t("Today so far"),
                    total.value, total.unit, time)
        }
        "food" -> FactRow(Icons.Rounded.Restaurant, colors.effort, StudioText.t("Food"), "", (e.value ?: 0.0).roundToInt().toString(), "kcal", time)
        "journal" -> FactRow(Icons.Rounded.MenuBook, colors.accent, StudioText.t("Journal"), "", (e.value ?: 0.0).toInt().toString(),
                             StudioText.t("entries"), time)
        "meal" -> FactRow({ MealPicture(e.sourceId) }, mealName(e.title), e.detail, (e.value ?: 0.0).roundToInt().toString(), "kcal", time)
        "fast" -> FactRow(Icons.Rounded.Timer, colors.food, stringResource(R.string.w23_fasted, e.title),
                          stringResource(R.string.w23_time_range, time(context, e.date - ((e.value ?: 0.0) * 60).toLong()), time(context, e.date)),
                          null, "", time)
        "moment" -> FactRow(Icons.Rounded.Place, colors.accent, StudioText.t("Marked moment"), e.detail, e.value?.toInt()?.toString(), "bpm", time)
        "ecg" -> FactRow(Icons.Rounded.MonitorHeart, colors.accent, stringResource(R.string.forge_tl_ecg), "", e.value?.toInt()?.toString(), "bpm", time)
        "dayEnd" -> DayEndEntry(e, facts)
    }
}

/** A session's length and its distance, or what it burned where it has none. */
@Composable
private fun workoutFacts(row: WorkoutRow): String {
    val system = UnitPrefs.distanceSystem(LocalContext.current)
    val distance = row.distanceM?.takeIf { it > 0 }?.let { UnitFormatter.distanceFromMeters(it, system) }
    return listOfNotNull(stringResource(R.string.forge_timeline_minutes, (sessionSeconds(row) / 60).toInt()),
                         distance ?: row.energyKcal?.takeIf { it > 0 }?.let { "${it.roundToInt()} kcal" }).joinToString(" · ")
}

private fun sessionSeconds(row: WorkoutRow): Double = row.durationS ?: (row.endTs - row.startTs).coerceAtLeast(0).toDouble()

@Composable
private fun WorkoutEntry(row: WorkoutRow, time: String?, usual: String?) {
    val format = rememberEffortFormat()
    // Its sport's own symbol and colour, as iOS's `workoutCard`.
    FactRow(com.noop.ui.sportIcon(row.sport), forgeSportTint(row.sport), rememberSessionName(row),
            listOfNotNull(workoutFacts(row), usual).joinToString(" · "), row.strain?.let(format), stringResource(R.string.forge_effort), time)
}

/** The day's detected and imported walks in one entry; opened, each one leads to its own page. */
@Composable
private fun WalksEntry(e: CoreTimeline.Entry, time: String?, host: TimelineHost, facts: TimelineFacts) {
    val rows = e.walkIds.mapNotNull { facts.workouts[it] }
    val open = e.id in host.opened
    val meters = rows.sumOf { it.distanceM ?: 0.0 }
    val hint = StudioText.t(if (open) "Hides the walks" else "Shows each walk")
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.semantics { stateDescription = hint }) {
            FactRow(Icons.Rounded.DirectionsWalk, forgeSportTint("Walking"), stringResource(R.string.forge_tl_walks, rows.size),
                    if (meters > 0) UnitFormatter.distanceFromMeters(meters, UnitPrefs.distanceSystem(host.context)) else "",
                    e.value?.let { durationWords(it) }, "", time)
        }
        if (open) rows.forEach { row ->
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { host.openWorkout(row) }.padding(vertical = ForgeMetrics.space2),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(time(host.context, row.startTs), style = Forge.type.bodyNumber, color = Forge.colors.textSecondary)
                Text(workoutFacts(row), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary, modifier = Modifier.size(18.dp))
            }
        }
    }
}

/** The meal's own photo, or the still life of its main food group. */
@Composable
private fun MealPicture(source: String?) {
    val round = Modifier.size(34.dp).clip(CircleShape)
    val motif = foodMotifDrawable(source?.removePrefix("motif:"))
    when {
        source?.startsWith("photo:") == true -> FoodPhotoPicture(source.removePrefix("photo:"), round)
        motif != null -> FoodMotifPicture(motif, round)
        else -> RoundIcon(Icons.Rounded.Restaurant, Forge.colors.food)
    }
}

/** The night in one block: when it ran, its Rest, how long, its stages. */
@Composable
private fun NightSummary(night: CoreRead.Night, facts: TimelineFacts) {
    val context = LocalContext.current
    val colors = Forge.colors
    val rest = facts.read.restByDay[Instant.ofEpochSecond(night.endTs).atZone(ZoneId.systemDefault()).toLocalDate().toString()]
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        FactRow(Icons.Rounded.WbTwilight, colors.rest, stringResource(R.string.forge_timeline_woke_up),
                listOfNotNull(StudioText.t("%@ to %@", time(context, night.startTs), time(context, night.endTs)),
                              rest?.let { "${stringResource(R.string.forge_rest)} ${it.roundToInt()}" }).joinToString(" · "),
                durationWords(TodayTimeline.asleep(night)), StudioText.t("asleep"), detailWhole = true)
        val m = night.minutes.orEmpty()
        val parts = listOf(Triple(ThemeStage.DEEP, m["deep"] ?: 0.0, colors.sleepDeep), Triple(ThemeStage.LIGHT, m["light"] ?: 0.0, colors.sleepLight),
                           Triple(ThemeStage.REM, m["rem"] ?: 0.0, colors.sleepRem), Triple(ThemeStage.AWAKE, m["wake"] ?: 0.0, colors.sleepAwake))
        if (parts.sumOf { it.second } > 0) StageStrip(parts)
    }
}

/** Waking up; this morning's night with no coach note over it is the morning report: what moved the Charge, and what it
 *  means for training, in the words Momentum uses for the same band. */
@Composable
private fun WakeEntry(e: CoreTimeline.Entry, host: TimelineHost, facts: TimelineFacts) {
    val timeline = facts.read.timeline
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        val night = facts.read.nights[e.date]
        if (night != null) NightSummary(night, facts)
        else FactRow(Icons.Rounded.WbTwilight, Forge.colors.rest, stringResource(R.string.forge_timeline_woke_up), "",
                     e.value?.let(TodayTimeline::hoursMinutes), StudioText.t("h asleep"))
        if (com.noop.ui.logicalDay(Instant.ofEpochSecond(e.date + 4 * 3600).atZone(ZoneId.systemDefault())).toString() != timeline.today) return@Column
        DriverRows(facts.night)
        if (facts.read.proposal) SuggestionChip()
        else timeline.morningLine?.let { line ->
            // Once the morning advice is given, the message card says what the day is for; this card then keeps only the way
            // into it, so it can neither repeat nor contradict the advice.
            if (!facts.adviceGiven) Text(line, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            // The line leads somewhere: a calm breath on a low day, a session on a good one.
            if (timeline.lowCharge) ForgeCapsuleChip(StudioText.t("Breathe for two minutes"), Icons.Rounded.Air, prominent = true) { host.onOpen(MoreDest.Breathe) }
            else ForgeCapsuleChip(StudioText.t("Start a session"), Icons.Rounded.DirectionsRun, prominent = true) { ForgeLogRequest.startWorkout = true }
        }
        if (timeline.lowCharge) ForgeCauseChips(facts.viewModel)
        facts.charge?.let { charge ->
            val figures = listOf("Charge ${charge.roundToInt()}") + facts.night.drivers.take(3).map { "${coreDriverName(it.label)} ${driverValue(it)}" }
            Explain("morning", StudioText.t("This morning's Charge"), figures.joinToString(", "), host, timeline)
        }
    }
}

@Composable
private fun SuggestionChip() =
    ForgeCapsuleChip(StudioText.t("See the suggestion"), Icons.Rounded.CalendarMonth, prominent = true) { ForgeHelpRequest.open("plan") }

/** The night's two strongest drivers on the wearer's usual range; the rest wait on the Charge page, one tap away. */
@Composable
private fun DriverRows(night: ChargeNight) {
    if (night.drivers.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Column(Modifier.fillMaxWidth().background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(horizontal = 14.dp, vertical = 2.dp)) {
            ChargeDriverRows(night.drivers.take(2), night.ranges)
        }
        if (night.drivers.size > 2) Row(Modifier.clickable(role = Role.Button) { com.noop.widget.ScoreNavigation.open.value = "charge" }
                                            .padding(vertical = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("All factors"), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = Forge.colors.accent)
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(18.dp))
        }
    }
}

/** "Explain this" on an entry, and the coach's two sentences once written. Nothing without a coach. */
@Composable
private fun Explain(key: String, title: String, figures: String, host: TimelineHost, timeline: CoreTimeline.Timeline) {
    val text = timeline.explanations[key]
    when {
        text != null -> Box(Modifier.fillMaxWidth().background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius)).padding(12.dp)) {
            Text(noteText(text), style = Forge.type.body, color = Forge.colors.textSecondary)
        }
        !timeline.coachReady -> Unit
        key in host.asking -> Waiting()
        else -> ForgeCapsuleChip(StudioText.t("Explain this"), Icons.Rounded.AutoAwesome) {
            host.ask(key) { CoreTimeline.explain(host.context, key, title, figures) }
        }
    }
}

@Composable
internal fun Waiting() =
    androidx.compose.material3.CircularProgressIndicator(Modifier.size(20.dp), color = Forge.colors.textSecondary, strokeWidth = 2.dp)

/** The entry's icon on its wash; its title with the time and, under it, the detail beside the figure (iOS `factRow`).
 *  [detailWhole]: the detail is said in full, so where it does not fit beside the figure, the figure takes the line below. */
@Composable
private fun FactRow(icon: ImageVector, tint: Color, title: String, detail: String, value: String?, unit: String, time: String? = null,
                    detailWhole: Boolean = false) =
    FactRow({ RoundIcon(icon, tint) }, title, detail, value, unit, time, detailWhole)

@Composable
private fun RoundIcon(icon: ImageVector, tint: Color) =
    Box(Modifier.size(34.dp).background(tint.copy(alpha = 0.16f), CircleShape), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = null, tint = tint.legibleOnWash(0.16f), modifier = Modifier.size(18.dp))
    }

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FactRow(icon: @Composable () -> Unit, title: String, detail: String, value: String?, unit: String, time: String? = null,
                    detailWhole: Boolean = false) {
    val colors = Forge.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        icon()
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Row {
                Text(title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text, maxLines = 2,
                     overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f).alignByBaseline())
                time?.let {
                    Text(it, style = Forge.type.captionNumber, color = colors.textSecondary, maxLines = 1,
                         modifier = Modifier.padding(start = 6.dp).alignByBaseline())
                }
            }
            if (detailWhole) FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(detail, style = Forge.type.caption, color = colors.textSecondary, modifier = Modifier.align(Alignment.CenterVertically))
                if (value != null) FactFigure(value, unit)
            } else if (detail.isNotEmpty() || value != null) Row(verticalAlignment = Alignment.CenterVertically) {
                Text(detail, style = Forge.type.caption, color = colors.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis,
                     modifier = Modifier.weight(1f))
                if (value != null) {
                    Spacer(Modifier.width(6.dp))
                    FactFigure(value, unit)
                }
            }
        }
    }
}

@Composable
private fun FactFigure(value: String, unit: String) =
    ForgeFigureText(value, Forge.type.bodyNumber.copy(fontSize = Forge.type.title2.fontSize * forgeFigureScale), Forge.colors.text, unit = unit)

private fun time(context: Context, ts: Long): String {
    val pattern = if (com.noop.ui.ClockPrefs.uses24Hour(context)) "H:mm" else "h:mm a"
    return Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern(pattern, Locale.getDefault()))
}

/** The evening report, as iOS's `dayEndCard`: Effort against today's target, the sessions, tomorrow, the bedtime and what helps. */
@Composable
private fun DayEndEntry(e: CoreTimeline.Entry, facts: TimelineFacts) {
    val colors = Forge.colors
    val target = facts.target
    val effort = facts.effort
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Bedtime, contentDescription = null, tint = colors.textSecondary, modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(6.dp))
            Text(stringResource(R.string.forge_de_title), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary)
        }
        if (effort != null && target != null) EffortTargetBar(effort, target)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(when (e.sessions) { 0 -> stringResource(R.string.forge_de_none); 1 -> stringResource(R.string.forge_de_one)
                                      else -> stringResource(R.string.forge_de_many, e.sessions) }, style = Forge.type.body, color = colors.textSecondary)
            if (e.detail.isNotEmpty()) Text(e.detail, style = Forge.type.body, color = colors.textSecondary)
            e.bedtime?.let { Text(stringResource(R.string.forge_de_bed, time(LocalContext.current, it)), style = Forge.type.body, color = colors.textSecondary) }
            // What tomorrow needs most: a growing sleep debt first, then a day above its Effort target.
            val help = when {
                e.bedtime != null -> stringResource(R.string.forge_de_help_sleep)
                effort != null && target != null && effort > target.endInclusive -> stringResource(R.string.forge_de_help_easy)
                else -> null
            }
            help?.let { Text(it, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text) }
        }
    }
}

/** The day's Effort on its scale with the target as a band (iOS `ForgeEffortTargetBar`). */
@Composable
private fun EffortTargetBar(effort: Double, target: ClosedFloatingPointRange<Double>) {
    val colors = Forge.colors
    val format = rememberEffortFormat()
    Column(Modifier.fillMaxWidth().background(colors.systemFill, RoundedCornerShape(ForgeMetrics.buttonRadius)).padding(12.dp)) {
        androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(12.dp)) {
            val w = size.width
            val round = CornerRadius(6.dp.toPx(), 6.dp.toPx())
            drawRoundRect(colors.divider, size = size, cornerRadius = round)
            drawRoundRect(colors.effort.copy(alpha = 0.3f), Offset((w * target.start / 100).toFloat(), 0f),
                          Size((w * (target.endInclusive - target.start) / 100).toFloat(), size.height), round)
            drawCircle(colors.effort, 6.dp.toPx(), Offset((w * (effort / 100)).toFloat().coerceIn(6.dp.toPx(), w - 6.dp.toPx()), size.height / 2))
        }
        Text(StudioText.t("Effort %@, target %@ to %@", format(effort), format(target.start), format(target.endInclusive)),
             style = Forge.type.caption, color = colors.textSecondary, modifier = Modifier.padding(top = 6.dp))
    }
}

// What the note card (`ForgeTodayCoachNote`) draws from here.

/** Today's two strongest drivers under a morning note, the session under the note about it, the day against its target
 *  under the recap: read on the phone, never written by the model (iOS `noteFigures`). */
@Composable
internal fun NoteFigures(origin: String?, ofToday: Boolean, night: ChargeNight, session: WorkoutRow?, effort: Double?,
                         target: ClosedFloatingPointRange<Double>?, onWorkout: (WorkoutRow) -> Unit) {
    val colors = Forge.colors
    if ((origin == "brief" || origin == "checkIn") && ofToday && night.drivers.isNotEmpty()) {
        DriverRows(night)
    } else if (session != null) {
        val format = rememberEffortFormat()
        Row(Modifier.fillMaxWidth().background(colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius))
                .clickable(role = Role.Button) { onWorkout(session) }.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
            RoundIcon(com.noop.ui.sportIcon(session.sport), forgeSportTint(session.sport))
            Column(Modifier.weight(1f).padding(horizontal = 10.dp)) {
                Text(rememberSessionName(session), style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                Text(workoutFacts(session), style = Forge.type.caption, color = colors.textSecondary)
            }
            session.strain?.let { FactFigure(format(it), "") }
        }
        com.noop.ui.parseZonePercents(session.zonesJSON)?.let { ForgeZoneBar(it, sessionSeconds(session) / 60) }
    } else if (origin == "evening" && ofToday && effort != null && target != null) {
        EffortTargetBar(effort, target)
    }
}

/** A coach note on the rail, wired to what the page read (iOS `coachCard`). */
@Composable
private fun CoachEntry(e: CoreTimeline.Entry, host: TimelineHost, facts: TimelineFacts) {
    val zone = ZoneId.systemDefault()
    val ofToday = Instant.ofEpochSecond(e.date).atZone(zone).toLocalDate() == LocalDate.now(zone)
    CoachNoteCard(
        e, coachOn = facts.coachOn, asking = e.id in host.asking, opened = e.id in host.opened, askLessOften = host.askLessOften == e.id,
        suggestion = e.origin == "brief" && ofToday && facts.read.proposal,
        figures = {
            NoteFigures(e.origin, ofToday, facts.night, e.workoutId?.let { facts.workouts[it] }, facts.effort, facts.target, host.openWorkout)
            // The night a morning note reads, inside the note instead of beside it.
            e.wake?.let { facts.read.nights[it] }?.let { night ->
                Box(Modifier.fillMaxWidth().background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.innerRadius))
                        .clickable(role = Role.Button, onClick = host.onSleep).padding(12.dp)) { NightSummary(night, facts) }
            }
        },
        actions = CoachNoteActions(
            onWhy = { host.why = e }, onRead = { host.toggle(e.id) }, onChat = { host.chat(e) }, onReply = { host.reply(e, it) },
            onRate = { host.rate(e, it) }, onRewrite = { host.ask(e.id) { CoreTimeline.rewrite(host.context) } },
            onLessOften = { yes ->
                host.askLessOften = null
                e.noteKind?.takeIf { yes }?.let { kind -> host.quietly { CoreTimeline.lessOften(kind) } }
            }))
}
