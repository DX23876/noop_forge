package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.LocalCafe
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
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
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.HydrationStore
import com.noop.core.CoreBody
import com.noop.core.CoreDayPage
import com.noop.core.CoreDayPlan
import com.noop.core.CoreEcg
import com.noop.core.CoreFasting
import com.noop.core.CoreFood
import com.noop.core.CoreMoments
import com.noop.core.CoreRead
import com.noop.core.CoreShadow
import com.noop.core.CoreWater
import com.noop.core.CoreWeight
import com.noop.core.CoreWorkoutRows
import com.noop.core.StudioText
import com.noop.data.WorkoutRow
import com.noop.ingest.FoodHealthConnect
import com.noop.notif.DayPlanReminder
import com.noop.ui.AppViewModel
import com.noop.ui.EffortScale
import com.noop.ui.MomentsStore
import com.noop.ui.Palette
import com.noop.ui.ProfileStore
import com.noop.ui.TodayScores
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.WorkoutEditing
import com.noop.ui.addCaffeineIntake
import com.noop.ui.legibleOnWash
import com.noop.ui.loadCaffeineIntakes
import com.noop.ui.logicalDayNow
import com.noop.ui.removeCaffeineIntake
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/*
 * The day along its line (iOS `ForgeTodayDayPage`): the wearer's pulse from top to bottom, what happened beside it, what
 * is planned as an outline. An empty stretch is a place to log something at that time. The line, the rows and the words
 * are the core's (`CoreDayPage`); here they are laid out, opened, moved and deleted.
 *
 * Analysis migration required: no. Presentation of stored values.
 */

/** What the page read for one day, with the stored rows its entries name. */
private class DayTrailRead(val day: String, val page: CoreDayPage.Page, val drinks: Map<String, Pair<HydrationStore.Drink, String>>,
                           val weights: Map<String, CoreBody.Reading>, val workouts: Map<String, WorkoutRow>, val foods: Map<String, CoreFood.Entry>,
                           /** What is planned after today; empty on a past day. */
                           val comingUp: List<CoreDayPlan.Occurrence> = emptyList())

/** The colour levels' anchors as they stood on [day]: the zones and the last resting pulse up to it. */
private fun pulseAnchors(context: Context, day: String): Pair<List<Double>, Double?> =
    ProfileStore.from(context.applicationContext).hrZoneSet.zones.map { it.lower } to
        CoreRead.series(CoreRead.Metric.RestingHr, LocalDate.parse(day).minusDays(60).toString(), day).lastOrNull { it.value > 0 }?.value

private suspend fun readDayTrail(context: Context, viewModel: AppViewModel, day: String, bedtime: Long?, effort: (Double) -> String): DayTrailRead? {
    CoreRead.open(context)
    val app = context.applicationContext
    val zone = ZoneId.systemDefault()
    val date = LocalDate.parse(day)
    val now = System.currentTimeMillis() / 1000
    val midnight = date.atStartOfDay(zone).toEpochSecond()
    val next = date.plusDays(1).atStartOfDay(zone).toEpochSecond()
    val back = (ChronoUnit.DAYS.between(date, LocalDate.now(zone)).toInt() + 3).coerceAtLeast(2)
    val from = midnight - 43_200
    val to = next + 86_400
    val (zones, resting) = pulseAnchors(context, day)
    fun <T> rows(list: List<T>, row: (T) -> JSONObject) = JSONArray().also { a -> list.forEach { a.put(row(it)) } }

    val workouts = CoreWorkoutRows.rows(back, dismissedTrainingWorkouts(context)).orEmpty().filter { it.endTs >= from && it.startTs < to }
    val titles = CoreWorkoutRows.sessionTitles(from, to)
    val distance = UnitPrefs.distanceSystem(context)
    fun facts(row: WorkoutRow): String {
        val seconds = row.durationS ?: (row.endTs - row.startTs).coerceAtLeast(0).toDouble()
        val far = row.distanceM?.takeIf { it > 0 }?.let { UnitFormatter.distanceFromMeters(it, distance) }
        return listOfNotNull(durationWords(seconds / 60), far ?: row.energyKcal?.takeIf { it > 0 }?.let { "${it.roundToInt()} kcal" }).joinToString(" · ")
    }
    // A late drink or meal counts to the evening before, so the days beside are read too.
    val days = listOf(-1L, 0L, 1L).map { date.plusDays(it).toString() }
    val drinks = days.flatMap { key -> HydrationStore.drinksOn(context, viewModel.repo, key).map { it to key } }.associateBy { it.first.id }
    val foods = days.flatMap { key -> CoreFood.day(key)?.meals.orEmpty().flatMap { it.entries } }.associateBy { it.id }
    val body = UnitPrefs.system(context)
    val weights = CoreBody.snapshot(context, days = back)?.weighIns.orEmpty().filter { it.takenAt != null && it.id != null }.associateBy { it.id!! }
    val args = JSONObject().put("day", day).put("zoneLowerBpm", JSONArray(zones)).putOpt("restingHR", resting).put("units", body.raw).putOpt("bedtime", bedtime)
        .put("nights", rows(CoreRead.nights(from, to)) { JSONObject().put("start", it.startTs).put("end", it.endTs).put("asleep", TodayTimeline.asleep(it)) })
        .put("naps", rows(CoreRead.naps(from, to)) { JSONObject().put("start", it.startTs).put("end", it.endTs).put("asleep", it.asleepMinutes) })
        .put("workouts", rows(workouts) {
            JSONObject().put("start", it.startTs).put("end", it.endTs).put("sport", it.sport).put("name", sessionName(it, titles)).put("detail", facts(it))
                .putOpt("effort", it.strain?.let(effort))
        })
        .put("drinks", rows(drinks.values.toList()) { (drink, _) -> JSONObject().put("id", drink.id).put("at", drink.at).put("ml", drink.ml) })
        .put("caffeine", rows(loadCaffeineIntakes(app)) { JSONObject().put("id", it.id).put("at", it.atEpochSec).putOpt("mg", it.mg) })
        .put("weights", rows(weights.values.toList()) {
            JSONObject().put("id", it.id).put("at", it.takenAt).put("text", UnitFormatter.massFromKilograms(it.value, body))
        })
        .put("ecgs", rows(CoreEcg.readings(endingFrom = from).orEmpty()) { JSONObject().put("id", it.id).put("at", it.startTs + it.seconds).putOpt("hr", it.averageHr) })
        .put("moments", rows(CoreMoments.lines(context, from, minOf(now, to))) { JSONObject().put("ts", it.ts).putOpt("note", it.note).putOpt("pulse", it.pulse) })
    val page = CoreDayPage.page(args) ?: return null
    return DayTrailRead(day, page, drinks, weights, workouts.associateBy { "${it.startTs}|${it.sport}" }, foods,
                        if (now < page.to) CoreDayPlan.upcoming(context, day).orEmpty() else emptyList())
}

// MARK: The page

/** The whole day over Today, turned by the arrows, the week above and a swipe. Today is the last day. */
@Composable
internal fun ForgeDayPage(viewModel: AppViewModel, day: String, onBack: () -> Unit, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    var shown by rememberSaveable { mutableStateOf(day) }
    val undo = rememberForgeUndoState()
    val today = logicalDayNow().toString()
    val turn: (Long) -> Unit = { by -> LocalDate.parse(shown).plusDays(by).toString().let { if (it <= logicalDayNow().toString()) shown = it } }
    val revision = rememberDataKey("daily", "series", "sleep", "workouts")
    val scores by produceState<Pair<String, CoreRead.Day?>?>(null, shown, revision) {
        val key = shown
        value = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val row = CoreRead.day(key) ?: return@withContext key to null
            key to (TodayScores.resolve(context, LocalDate.parse(key))?.let { row.copy(charge = it.charge, rest = it.rest, effort = it.effort) } ?: row)
        }
    }
    val row = scores?.takeIf { it.first == shown }?.second
    var score by remember { mutableStateOf<CoreRead.Metric?>(null) }
    val pull = with(LocalDensity.current) { 70.dp.toPx() }
    Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.systemBars)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
                   .pointerInput(Unit) {
                       var moved = 0f
                       detectHorizontalDragGestures(onDragStart = { moved = 0f }, onDragEnd = { if (abs(moved) > pull) turn(if (moved > 0) -1 else 1) }) { _, by -> moved += by }
                   }
                   .padding(horizontal = ForgeMetrics.gutter).padding(bottom = ForgeMetrics.space8),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            PageTitle(StudioText.t("Your day"), onBack)
            val current = LocalDate.parse(shown)
            ForgeScoreDayBar(ForgeScoreDayControl(scoreDayTitle(current), current, read = null, previousDay = current.minusDays(1).toString(),
                                                  nextDay = current.plusDays(1).toString().takeIf { it <= today }) { shown = minOf(it, today) })
            ForgeDayWeek(shown) { shown = it }
            ForgeDayTrail(viewModel, shown, row, undo, onOpen)
            // The rings stay on Today; here the scores are the first lines of what was measured.
            // A day without a stored row has nothing to list, so nothing seems to load.
            if (row != null || scores?.first != shown) ForgePastDayFacts(shown, row, viewModel, listsWorkouts = false) { score = it }
        }
        ForgeScorePages(score, row, row?.charge, viewModel, shown.takeIf { it < today }, null) { score = null }
        ForgeUndoBarHost(undo, Modifier.align(Alignment.BottomCenter))
    }
}

/** Seven days up to today, or the seven before those, each as its own small line; a tap turns the page to it. A Monday
 *  shows a week that has been, not one to come. */
@Composable
private fun ForgeDayWeek(day: String, onPick: (String) -> Unit) {
    val context = LocalContext.current
    val locale = Locale.getDefault()
    val today = logicalDayNow()
    val start = today.minusDays(ChronoUnit.DAYS.between(LocalDate.parse(day), today).coerceAtLeast(0) / 7 * 7 + 6)
    val revision by CoreShadow.dataRevision.collectAsState()
    val hours by produceCachedState<List<List<Double?>>>("day.week.$start", emptyList(), revision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val (zones, resting) = pulseAnchors(context, start.plusDays(6).toString())
            CoreDayPage.week(start.toString(), zones, resting).orEmpty()
        }
    }
    val words = DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(locale, "EEEEdMMMM"), locale)
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 6.dp) {
        Row(Modifier.fillMaxWidth()) {
            (0L..6L).forEach { n ->
                val date = start.plusDays(n)
                val key = date.toString()
                val isOn = key == day
                val ahead = date > today
                Column(Modifier.weight(1f).clip(RoundedCornerShape(ForgeMetrics.innerRadius))
                           .background(if (isOn) Forge.colors.inset else Color.Transparent)
                           .clickable(enabled = !ahead, role = Role.Button) { onPick(key) }
                           .clearAndSetSemantics { contentDescription = date.format(words); selected = isOn; role = Role.Button; if (!ahead) onClick { onPick(key); true } }
                           .padding(vertical = 6.dp),
                       horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(date.dayOfWeek.getDisplayName(TextStyle.NARROW_STANDALONE, locale), style = Forge.type.caption, color = Forge.colors.textSecondary, maxLines = 1)
                    ForgeDaySmallTrail(hours.getOrNull(n.toInt()).orEmpty(), Modifier.size(18.dp, 36.dp))
                    Text(date.dayOfMonth.toString(), style = Forge.type.footnote.copy(fontWeight = if (isOn) FontWeight.Bold else FontWeight.Medium),
                         color = if (ahead) Forge.colors.textTertiary else Forge.colors.text, maxLines = 1)
                }
            }
        }
    }
}

// MARK: The line and its rows

private val LINE_WIDTH = 52.dp

/** The line of [day] with everything beside it; reads itself and reads again when something it shows changed. [row] is
 *  the day's stored figures, for the page behind its night. */
@Composable
internal fun ForgeDayTrail(viewModel: AppViewModel, day: String, row: CoreRead.Day?, undo: ForgeUndoState, onOpen: (MoreDest) -> Unit) {
    val context = LocalContext.current
    val effort = rememberEffortFormat()
    val revision by CoreShadow.dataRevision.collectAsState()
    val water by HydrationStore.mutationSeq.collectAsState()
    val foodKey = rememberDataKey("food")
    val moments by MarkedMomentsUi.hidden.collectAsState()
    var changes by remember { mutableIntStateOf(0) }
    val isToday = day == logicalDayNow().toString()
    // Now moves on while the page is open.
    val clock by produceState(0L, isToday) { while (isToday) { delay(120_000); value += 1 } }
    val needRevision by com.noop.alarm.WindDownStore.needRevision.collectAsState()
    val needMin = remember(needRevision) { com.noop.alarm.WindDownStore.from(context).sleepNeedMinutes }
    val wake = rememberTomorrowWake(viewModel)
    val bedtime = wake.minusMinutes(needMin.toLong()).toEpochSecond().takeIf { isToday }
    val stored by produceCachedState<DayTrailRead?>("day.trail.$day", null, day, revision, water, foodKey, changes, clock, bedtime) {
        withContext(Dispatchers.IO) { readDayTrail(context, viewModel, day, bedtime, effort) }
    }
    var gone by remember(day) { mutableStateOf(emptySet<String>()) }
    var logging by remember { mutableStateOf<Long?>(null) }
    var planning by remember { mutableStateOf<DayPlanTarget?>(null) }
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    var opened by remember { mutableStateOf<CoreDayPage.Entry?>(null) }
    var moment by remember { mutableStateOf<CoreMoments.Line?>(null) }
    var sleep by remember(day) { mutableStateOf<CoreRead.Metric?>(null) }
    val openWorkout = rememberWorkoutOpener(viewModel)
    val read = stored?.takeIf { it.day == day }
    if (read == null) { ForgeLinesLoading(); return }
    val hidden = gone + moments.map { "moment-$it" }

    ForgeDayRows(read.page, hidden, onEntry = { e ->
        if (e.kind == "plan") planning = DayPlanTarget.Plan(e.refs[0], e.refs[1], repeats = e.detail != null)
        else if (e.kind == "moment") moment = CoreMoments.Line(e.start, e.detail, e.value?.filter(Char::isDigit)?.toIntOrNull()) else opened = e
    }, onFree = { row, share ->
        if (row.ahead) planning = DayPlanTarget.New(CoreDayPage.moment(row, share)) else logging = minOf(CoreDayPage.moment(row, share), read.page.now)
    }, onTick = { e ->
        scope.launch {
            if (!CoreDayPlan.done(context, e.refs[0], e.refs[1], e.done != true).ok) { sayNotSaved(context); return@launch }
            DayPlanReminder.refreshSoon(context, changed = true)
            ForgeHaptic.SUCCESS.play(view)
            changes += 1
        }
    })
    if (read.comingUp.isNotEmpty()) ForgeDayComingUp(read.comingUp) { planning = DayPlanTarget.Plan(it.planId, it.day, it.repeats) }
    planning?.let { target -> ForgeDayPlanSheet(target, onChanged = { changes += 1 }, onTraining = { onOpen(MoreDest.WeekPlan) }, onDismiss = { planning = null }) }

    logging?.let { at -> ForgeDayLogSheet(viewModel, at) { logging = null; changes += 1 } }
    ForgeScorePages(sleep, row, row?.charge, viewModel, day.takeIf { !isToday }, null) { sleep = null }
    moment?.let { MarkedMomentDialog(it, undo) { moment = null; changes += 1 } }
    opened?.let { entry ->
        val page: (() -> Unit)? = when (entry.kind) {
            "workout" -> read.workouts[entry.refs.firstOrNull()]?.let { row -> { openWorkout(row) } }
            "night", "nap" -> ({ sleep = CoreRead.Metric.Rest })
            "meal" -> ({ onOpen(MoreDest.Food) })
            "planned" -> ({ onOpen(MoreDest.WeekPlan) })
            "drinks" -> ({ onOpen(MoreDest.Hydration) })
            "weight" -> ({ onOpen(MoreDest.Weight) })
            "ecg" -> ({ onOpen(MoreDest.Ecg) })
            else -> null
        }
        ForgeDayEntrySheet(entry, read.page.around[entry.id], canChange = canChange(entry, read),
            onMove = { at ->
                (withContext(Dispatchers.IO) { move(context, viewModel, entry, read, at) }).also { if (it) changes += 1 }
            },
            onDelete = {
                opened = null
                gone = gone + entry.id
                undo.offer(StudioText.t("Deleted: %@", entry.title), failure = StudioText.t("Not deleted. Your entry is still there."),
                           undo = { gone = gone - entry.id },
                           commit = { withContext(Dispatchers.IO) { remove(context, viewModel, entry, read) }.also { if (it) changes += 1 } })
            }, onOpen = page?.let { { opened = null; it() } }, onDismiss = { opened = null })
    }
}

@Composable
private fun ForgeDayRows(page: CoreDayPage.Page, hidden: Set<String>, onEntry: (CoreDayPage.Entry) -> Unit, onFree: (CoreDayPage.Row, Float) -> Unit,
                         onTick: (CoreDayPage.Entry) -> Unit) {
    val context = LocalContext.current
    val timeWidth: Dp = if (com.noop.ui.ClockPrefs.uses24Hour(context)) 46.dp.withText() else 64.dp.withText()
    val byId = remember(page) { page.entries.associateBy { it.id } }
    val places = remember(page) { mutableStateMapOf<String, Pair<Float, Float>>() }
    val ink = DayTrailLine.rememberInk()
    val clock = rememberClockFormatter()
    fun at(ts: Long) = Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault()).format(clock)
    // One place says that an empty stretch can be used: the latest behind now and the first ahead. All of them take a tap.
    val hints = remember(page) { setOfNotNull(page.rows.lastOrNull { it.kind == "free" && !it.ahead }?.id, page.rows.firstOrNull { it.kind == "free" && it.ahead }?.id) }
    // Two things at one time say it once.
    val repeated = remember(page, hidden) {
        page.rows.mapNotNull { row -> byId[row.entry]?.takeIf { it.id !in hidden }?.let { row.id to it.start / 60 } }
            .zipWithNext().filter { (a, b) -> a.second == b.second }.map { it.second.first }.toSet()
    }
    Column(Modifier.fillMaxWidth().drawWithCache {
        val segments = page.rows.mapNotNull { row -> places[row.id]?.let { (top, bottom) -> DayTrailLine.Segment(row.from, row.to, top, bottom) } }
        val runs = DayTrailLine.runs(page, segments, 3.dp.toPx())
        onDrawBehind { with(DayTrailLine) { drawDayTrail(runs, (timeWidth + LINE_WIDTH / 2).toPx(), ink) } }
    }) {
        page.rows.forEach { row ->
            val place = Modifier.fillMaxWidth().onGloballyPositioned { places[row.id] = it.positionInParent().y to it.positionInParent().y + it.size.height }
            when (row.kind) {
                "now" -> Row(place.heightIn(min = 36.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                    Text(at(page.now), Modifier.width(timeWidth), style = Forge.type.caption.copy(fontWeight = FontWeight.Bold), color = Forge.sceneInk.text, maxLines = 1)
                    Box(Modifier.width(LINE_WIDTH), contentAlignment = Alignment.Center) { ForgeDayNowPoint(page.levels.lastOrNull { it != null } ?: 0.0) }
                    Text(StudioText.t("Now"), style = Forge.type.footnote.copy(fontWeight = FontWeight.Bold), color = Forge.sceneInk.text)
                }
                "free" -> {
                    val label = if (row.ahead) StudioText.t("Plan something") else StudioText.t("Log something at %@", at((row.from + row.to) / 2))
                    Row(place.height(row.minHeight.dp).pointerInput(row) { detectTapGestures { tap -> onFree(row, tap.y / size.height) } }
                            .semantics(mergeDescendants = true) { contentDescription = label; role = Role.Button; onClick { onFree(row, 0.5f); true } },
                        verticalAlignment = Alignment.CenterVertically) {
                        Spacer(Modifier.width(timeWidth + LINE_WIDTH))
                        if (row.id in hints) {
                            Icon(Icons.Rounded.Add, contentDescription = null, tint = Forge.sceneInk.secondary, modifier = Modifier.size(16.dp))
                            val words = if (row.ahead) StudioText.t("Plan something") else StudioText.t("Add entry")
                            Text(words, Modifier.padding(start = 6.dp).clearAndSetSemantics {},
                                 style = Forge.type.footnote, color = Forge.sceneInk.secondary)
                        }
                    }
                }
                else -> byId[row.entry]?.let { entry ->
                    // A deleted entry leaves its stretch of the line empty until the page reads again.
                    // Something long is as tall as it lasted and says when it ended, unless something else began meanwhile.
                    val end = entry.end?.takeIf { !entry.ahead && row.to >= it && row.minHeight >= 84 }
                    val tall = (row.minHeight - 8).dp
                    Row(place.heightIn(min = row.minHeight.dp).padding(vertical = if (row.quiet) 2.dp else 4.dp)) {
                        if (entry.id !in hidden) {
                            Column(Modifier.width(timeWidth).then(if (end != null) Modifier.height(tall) else Modifier).padding(vertical = if (row.quiet) 10.dp else 13.dp),
                                   verticalArrangement = Arrangement.SpaceBetween) {
                                Text(at(entry.start), style = Forge.type.captionNumber, maxLines = 1,
                                     color = if (row.id in repeated) Color.Transparent else Forge.sceneInk.secondary)
                                end?.let { Text(at(it), style = Forge.type.captionNumber, color = Forge.sceneInk.secondary, maxLines = 1) }
                            }
                            Spacer(Modifier.width(LINE_WIDTH))
                            ForgeDayEntryCard(entry, Modifier.weight(1f).then(if (end != null) Modifier.heightIn(min = tall) else Modifier), row.quiet, onTick = { onTick(entry) }) { onEntry(entry) }
                        }
                    }
                }
            }
        }
    }
}

/** One entry beside the line. Planned is an outline, happened a card. */
@Composable
private fun ForgeDayEntryCard(entry: CoreDayPage.Entry, modifier: Modifier, quiet: Boolean, onTick: () -> Unit, onClick: () -> Unit) {
    val shape = RoundedCornerShape(ForgeMetrics.innerRadius)
    val (icon, tint) = look(entry)
    val outline = Forge.colors.textTertiary
    // A quiet line has no surface of its own and stands on the scene.
    val ink = if (quiet) Forge.sceneInk.text to Forge.sceneInk.secondary else Forge.colors.text to Forge.colors.textSecondary
    val corner = ForgeMetrics.innerRadius
    Row((if (entry.ahead) modifier.clip(shape).drawBehind {
            drawRoundRect(outline, cornerRadius = CornerRadius(corner.toPx()),
                          style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx()))))
        } else if (quiet) modifier.clip(shape) else modifier.clip(shape).background(forgeCardSurface()))
            .semantics { entry.done?.let { stateDescription = if (it) StudioText.t("Ticked off") else StudioText.t("Planned") } }
            .clickable(role = Role.Button, onClick = onClick).heightIn(min = if (quiet) 40.dp else 48.dp)
            .padding(horizontal = 12.dp, vertical = if (quiet) 8.dp else 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        val done = entry.done
        if (done == null) Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(20.dp))
        // The circle ticks off, the rest of the card opens the plan. Its target is wider than it looks.
        else Icon(icon, if (done) StudioText.t("Mark as open") else StudioText.t("Mark as done"), tint = tint,
                  modifier = Modifier.size(20.dp).wrapContentSize(unbounded = true).size(44.dp).clip(CircleShape).clickable(role = Role.Checkbox, onClick = onTick).padding(12.dp))
        // Beside a name in large type a value leaves no room for a whole word: it stands under it.
        val under = LocalDensity.current.fontScale >= LARGE_TEXT
        val value: @Composable () -> Unit = { entry.value?.let { Text(it, style = Forge.type.bodyNumber, color = ink.first, maxLines = 1) } }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(entry.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = ink.first)
            if (under) value()
            entry.detail?.let { Text(it, style = Forge.type.footnote, color = ink.second, maxLines = 2, overflow = TextOverflow.Ellipsis) }
        }
        if (!under) value()
    }
}

@Composable
private fun look(entry: CoreDayPage.Entry): Pair<ImageVector, Color> {
    entry.sport?.let { return com.noop.ui.sportIcon(it) to forgeSportTint(it) }
    val colors = Forge.colors
    return when (entry.kind) {
        "night", "nap", "bedtime" -> Icons.Rounded.Bedtime to colors.rest
        "meal" -> Icons.Rounded.Restaurant to colors.food
        "fast" -> Icons.Rounded.Timer to colors.food
        "plan" -> (if (entry.done == true) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked) to colors.accent
        "drinks" -> Icons.Rounded.WaterDrop to Palette.metricCyan
        "caffeine" -> Icons.Rounded.LocalCafe to colors.accent
        "weight" -> Icons.Rounded.MonitorWeight to colors.accent
        "ecg" -> Icons.Rounded.MonitorHeart to colors.accent
        else -> Icons.Rounded.Place to colors.accent
    }
}

// MARK: Logging, opening, changing

/** Something logged at the hour that was tapped: one tap for water, coffee or a marked moment, one line for the rest. */
@Composable
private fun ForgeDayLogSheet(viewModel: AppViewModel, start: Long, onDone: () -> Unit) {
    val context = LocalContext.current
    var at by remember { mutableStateOf(start) }
    val units = UnitPrefs.system(context)
    val cup = CoreWater.quick(units).cupMl
    PrivateSheet(StudioText.t("Add entry"), onDismiss = onDone, act = null, leave = StudioText.t("Done")) {
        PrivateMoment(StudioText.t("Time"), at) { at = it }
        ForgeQuickLineField(viewModel, coachOn = false, at = at, shortcuts = listOf(
            QuickLineShortcut("${StudioText.t("Water")} · ${CoreWater.drink(cup.toDouble(), units).let { "${it.value} ${it.unit}" }}", "$cup ml water"),
            QuickLineShortcut(StudioText.t("Coffee"), "1 coffee"))) {}
        PrivateChip(StudioText.t("Mark this moment"), false) {
            MomentsStore.add(context, at * 1000)
            CoreShadow.noteDataChanged()
            onDone()
        }
    }
}

/** An entry opened: when it was, what the pulse did around it, and what can be changed. The pulse is what was measured,
 *  never a claim about why. */
@Composable
private fun ForgeDayEntrySheet(entry: CoreDayPage.Entry, around: CoreDayPage.Around?, canChange: Boolean, onMove: suspend (Long) -> Boolean,
                               onDelete: () -> Unit, onOpen: (() -> Unit)?, onDismiss: () -> Unit) {
    var at by remember(entry.id) { mutableStateOf(entry.start) }
    val clock = rememberClockFormatter()
    fun words(ts: Long) = Instant.ofEpochSecond(ts).atZone(ZoneId.systemDefault()).format(clock)
    val moves = canChange && entry.kind != "fast"
    PrivateSheet(entry.title, onDismiss = onDismiss, act = StudioText.t("Save").takeIf { moves }, leave = if (moves) StudioText.t("Cancel") else StudioText.t("Done"),
                 onSave = { if (onMove(at)) null else StudioText.t("Not saved. Try again.") }) {
        if (moves) PrivateMoment(StudioText.t("Time"), at) { at = it }
        else Fact(StudioText.t("Time"), entry.end?.let { StudioText.t("%@ to %@", words(entry.start), words(it)) } ?: words(entry.start))
        entry.value?.let {
            Fact(when (entry.kind) {
                "workout" -> stringResource(R.string.forge_effort)
                "meal" -> StudioText.t("Energy")
                "drinks", "caffeine" -> StudioText.t("Amount")
                "night", "nap" -> StudioText.t("Duration")
                else -> entry.title
            }, it)
        }
        entry.detail?.let { Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary) }
        if (around != null) {
            PrivateHeading(StudioText.t("Heart rate"))
            Row(Modifier.fillMaxWidth()) {
                Pulse(StudioText.t("Before"), around.before)
                if (entry.end != null) Pulse(StudioText.t("During"), around.during)
                Pulse(StudioText.t("After"), around.after)
            }
            Text(StudioText.t("The average half an hour before and after."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        if (onOpen != null) ForgeTextAction(StudioText.t("Open"), onClick = onOpen)
        if (canChange) ForgeTextAction(StudioText.t("Delete"), tint = Palette.statusCritical, onClick = onDelete)
    }
}

@Composable
private fun Fact(label: String, value: String) = Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
    Text(label, Modifier.weight(1f), style = Forge.type.body, color = Forge.colors.textSecondary)
    Text(value, style = Forge.type.bodyNumber, color = Forge.colors.text, textAlign = TextAlign.End)
}

@Composable
private fun androidx.compose.foundation.layout.RowScope.Pulse(label: String, bpm: Int?) {
    val spoken = listOf(label, bpm?.let { StudioText.t("%lld bpm", it) } ?: StudioText.t("No data")).joinToString(", ")
    Column(Modifier.weight(1f).clearAndSetSemantics { contentDescription = spoken }, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(bpm?.toString() ?: "–", style = Forge.type.title1, color = Forge.colors.text)
        Text(label, style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

/** What was logged by hand can be moved and deleted here; a weigh-in from the health store belongs to that app. */
private fun canChange(entry: CoreDayPage.Entry, read: DayTrailRead): Boolean = when (entry.kind) {
    "meal", "drinks", "caffeine", "fast" -> entry.refs.isNotEmpty()
    "weight" -> read.weights[entry.refs.firstOrNull()]?.source == "manual"
    else -> false
}

private suspend fun remove(context: Context, viewModel: AppViewModel, entry: CoreDayPage.Entry, read: DayTrailRead): Boolean {
    val app = context.applicationContext
    return when (entry.kind) {
        "meal" -> CoreFood.delete(entry.refs).let { removed -> FoodHealthConnect.removed(app, removed); CoreShadow.noteDataChanged(); removed.isNotEmpty() }
        "drinks" -> runCatching { entry.refs.mapNotNull { read.drinks[it] }.forEach { (drink, day) -> HydrationStore.delete(app, viewModel.repo, drink.id, day) } }.isSuccess
        "caffeine" -> { entry.refs.forEach { removeCaffeineIntake(app, it) }; true }
        "weight" -> CoreWeight.deleteWeight(app, entry.refs.first())
        "fast" -> CoreFasting.delete(app, entry.refs.first())
        else -> false
    }
}

/** Moves an entry to another time of the past; several rows of one entry keep their distances. True when written. */
private suspend fun move(context: Context, viewModel: AppViewModel, entry: CoreDayPage.Entry, read: DayTrailRead, at: Long): Boolean {
    val app = context.applicationContext
    val now = System.currentTimeMillis() / 1000
    val shift = at - entry.start
    if (at > now) return false
    if (abs(shift) < 30) return true
    // Nothing of a group may land in the future.
    fun moved(old: Long) = minOf(now, old + shift)
    return when (entry.kind) {
        "meal" -> {
            val done = entry.refs.mapNotNull { read.foods[it] }.map { CoreFood.edit(it.id, null, moved(it.loggedAt), null, changeMeal = false) }
            done.filterNotNull().forEach { (new, old) -> FoodHealthConnect.replaced(app, old, new) }
            CoreShadow.noteDataChanged()
            done.isNotEmpty() && done.all { it != null }
        }
        "drinks" -> runCatching {
            entry.refs.mapNotNull { read.drinks[it] }.forEach { (drink, day) ->
                // The new one first: a write that fails leaves the drink where it was.
                HydrationStore.log(app, viewModel.repo, drink.ml, moved(drink.at))
                HydrationStore.delete(app, viewModel.repo, drink.id, day)
            }
        }.isSuccess
        "caffeine" -> {
            loadCaffeineIntakes(app).filter { it.id in entry.refs }.forEach {
                removeCaffeineIntake(app, it.id)
                addCaffeineIntake(app, moved(it.atEpochSec), it.mg?.toString())
            }
            true
        }
        "weight" -> read.weights[entry.refs.firstOrNull()]?.let { CoreWeight.moveWeight(app, entry.refs.first(), it.value, Instant.ofEpochSecond(at)) } ?: false
        else -> false
    }
}
