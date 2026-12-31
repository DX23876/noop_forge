package com.noop.ui.forge

import com.noop.core.ChartLine
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.sp
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreRead
import com.noop.core.CoreWeight
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import com.noop.ui.legibleOnWash
import com.noop.ui.legibleText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Fork (DX23876), owner decisions 2026-11-26: the weight page as iOS's `WeightDetailView`, in three sections
 * (overview, history, reports), every figure from the shared core's `WeightTracker` snapshot (`CoreWeight`). This
 * file words and draws; it computes nothing, so the page, the widgets and the iPhone read the scale alike.
 */
@Composable
internal fun ForgeWeightPage(onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val units = UnitPrefs.system(context)
    var page by remember { mutableStateOf<CoreWeight.Page?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var revision by remember { mutableIntStateOf(0) }
    var section by remember { mutableIntStateOf(0) }
    var logging by remember { mutableStateOf<WeighInDraft?>(null) }
    var editingEvent by remember { mutableStateOf<EventDraft?>(null) }
    var settings by remember { mutableStateOf(false) }
    // The shared undo bar (decision 7, 2026-12-17; iOS `WeightDetailView.deleteWithUndo`): a deleted weigh-in leaves
    // the logbook at once and is deleted when the bar goes.
    val undo = rememberForgeUndoState()
    var hiddenWeighIns by remember { mutableStateOf(emptySet<String>()) }
    androidx.activity.compose.BackHandler(enabled = logging != null || editingEvent != null || settings) {
        logging = null; editingEvent = null; settings = false
    }
    LaunchedEffect(revision) {
        page = withContext(Dispatchers.IO) { CoreRead.open(context); CoreWeight.page(context) }
        loaded = true
        withContext(Dispatchers.IO) { com.noop.widget.WeightWidgets.publish(context, page) }
    }
    // The write runs on IO; what it closes ([done]) and the reload change Compose state, so they run back on Main.
    fun after(done: () -> Unit = {}, block: suspend () -> Boolean) {
        scope.launch { if (withContext(Dispatchers.IO) { block() }) { done(); revision++ } }
    }
    val fmt = rememberWeightFormat(units)

    logging?.let { draft ->
        WeighInEditor(draft, fmt, onCancel = { logging = null }, onSave = { kg, at, note, mark ->
            after(done = { logging = null }) {
                val ok = if (draft.id == null) CoreWeight.logWeight(context, kg, at, note, mark)
                         else CoreWeight.updateWeight(context, draft.id, kg, at, note, mark)
                if (ok) com.noop.notif.BodyMeasurementReminder.refresh(context)
                ok
            }
        }, onDelete = draft.id?.let { id -> {
            logging = null
            hiddenWeighIns = hiddenWeighIns + id
            val label = listOfNotNull(fmt.dayMonth.format(draft.at.atZone(ZoneId.systemDefault())), draft.kg?.let(fmt::mass))
                .joinToString(", ")
            undo.offer(context.getString(R.string.forge_b_deleted, label),
                       failure = context.getString(R.string.forge_b_not_deleted_weigh_in),
                       undo = { hiddenWeighIns = hiddenWeighIns - id },
                       commit = {
                           val deleted = withContext(Dispatchers.IO) { CoreWeight.deleteWeight(context, id) }
                           hiddenWeighIns = hiddenWeighIns - id
                           revision++
                           deleted
                       })
        } })
        return
    }
    editingEvent?.let { draft ->
        EventEditor(draft, onCancel = { editingEvent = null }, onSave = { name, day ->
            after(done = { editingEvent = null }) { CoreWeight.saveEvent(draft.id, name, day) }
        }, onDelete = draft.id?.let { id -> { after(done = { editingEvent = null }) { CoreWeight.deleteEvent(id) } } })
        return
    }
    if (settings) {
        page?.let { p ->
            WeightSettingsPage(p.settings, p.snapshot?.rates, fmt, onBack = { settings = false }) { next ->
                after(done = { settings = false }) { CoreWeight.saveSettings(next) }
            }
        }
        return
    }

    Box(Modifier.fillMaxSize()) {
    SettingsColumn {
        PageTitle(stringResource(R.string.wt_title), onBack) {
            // Logging a weigh-in from the top, as iOS's header button does: on the overview the wide button sits
            // below six cards, out of a thumb's reach.
            page?.let { pg ->
                IconButton(onClick = { logging = WeighInDraft(null, pg.snapshot?.latest?.kg, Instant.now(), null) }) {
                    Icon(Icons.Rounded.AddCircle, contentDescription = stringResource(R.string.wt_log), tint = Forge.colors.accent,
                         modifier = Modifier.size(28.dp))
                }
            }
            if (page != null) IconButton(onClick = { settings = true }) {
                Icon(Icons.Rounded.Tune, contentDescription = stringResource(R.string.wt_settings), tint = Forge.colors.accent)
            }
        }
        val p = page
        val s = p?.snapshot
        if (p == null || s == null) {
            if (loaded) {
                ForgeCard(Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.wt_empty_title), style = Forge.type.headline, color = Forge.colors.text)
                    Text(stringResource(R.string.wt_empty_body), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
                LogButton { logging = WeighInDraft(null, null, Instant.now(), null) }
            } else {
                ForgePageLoading(3)
            }
            return@SettingsColumn
        }
        Hero(s, p.goalSource == "dietPlan", fmt)
        if (p.settings.shows("chart")) WeightTrend(s, fmt)
        ForgeSegmented(listOf(stringResource(R.string.wt_overview), stringResource(R.string.wt_history),
                              stringResource(R.string.wt_reports)), section,
                      // `sectionGap` above and below, as iOS's page stack sets hero, switch and first card apart.
                      Modifier.padding(vertical = ForgeMetrics.sectionGap - ForgeMetrics.gap).fillMaxWidth()) { section = it }
        when (section) {
            0 -> Overview(p, s, fmt, onRate = { mode -> after { CoreWeight.saveSettings(p.settings.copy(rateMode = mode)) } },
                          onEvent = { editingEvent = it }, onLog = { logging = WeighInDraft(null, s.latest.kg, Instant.now(), null) })
            1 -> History(p, s, fmt, hidden = hiddenWeighIns, onLog = { logging = WeighInDraft(null, s.latest.kg, Instant.now(), null) },
                         onEdit = { row -> row.reading.id?.let { logging = WeighInDraft(it, row.reading.kg, Instant.ofEpochSecond(row.reading.at), row.reading.note,
                                                                                    row.reading.waterMark) } })
            else -> Reports(p, s, fmt)
        }
        MetricMeaning("weight")
    }
    ForgeUndoBarHost(undo, Modifier.align(Alignment.BottomCenter))
    }
}

/** The core's names for a forecast's start and its planned rate's source (`WeightTracker`). */
private const val BASIS_LOW = "tenDayLow"
private const val WISH_PLAN = "dietPlan"
private const val WISH_GOAL = "goal"
private const val WISH_MANUAL = "manual"
private const val SOURCE_NOOP = "noop"

/** The colour of the weight's own marks (its line, ring and trend), as on iOS. Buttons and links take the theme's accent. */
internal val WEIGHT_TINT = ForgeTokens.Color.systemPink

internal data class WeighInDraft(val id: String?, val kg: Double?, val at: Instant, val note: String?,
                                  val waterMark: String? = null)
internal data class EventDraft(val id: String?, val name: String, val day: LocalDate)

/** Number and date formatting made once per page: a pattern per row is what filled a tester's heap (2026-11-22). */
internal class WeightFormat(val units: UnitSystem, val unit: String, private val locale: Locale) {
    private val one = NumberFormat.getNumberInstance(locale).apply { minimumFractionDigits = 1; maximumFractionDigits = 1 }
    private val two = NumberFormat.getNumberInstance(locale).apply { minimumFractionDigits = 2; maximumFractionDigits = 2 }
    private val zone = ZoneId.systemDefault()
    val dayMonth: DateTimeFormatter = DateTimeFormatter.ofPattern(
        android.text.format.DateFormat.getBestDateTimePattern(locale, "dMMM"), locale)
    val dayMonthYear: DateTimeFormatter = DateTimeFormatter.ofPattern(
        android.text.format.DateFormat.getBestDateTimePattern(locale, "dMMMy"), locale)
    val weekdayDate: DateTimeFormatter = DateTimeFormatter.ofPattern(
        android.text.format.DateFormat.getBestDateTimePattern(locale, "EEEdMMM"), locale)
    val monthYear: DateTimeFormatter = DateTimeFormatter.ofPattern(
        android.text.format.DateFormat.getBestDateTimePattern(locale, "MMMMy"), locale)
    val year: DateTimeFormatter = DateTimeFormatter.ofPattern("y", locale)
    val monthShort: DateTimeFormatter = DateTimeFormatter.ofPattern("LLL", locale)

    fun value(kg: Double): Double = if (units == UnitSystem.IMPERIAL) UnitFormatter.kgToPounds(kg) else kg
    fun number(kg: Double): String = one.format(value(kg))
    fun mass(kg: Double): String = "${number(kg)} $unit"
    fun signed(kg: Double): String = (if (kg > 0.05) "+" else if (kg < -0.05) "−" else "") + "${one.format(kotlin.math.abs(value(kg)))} $unit"
    /** A weekly rate with two decimals: at one, −0.05 kg read as −0.1 kg and the date beside it did not follow. */
    fun rate(kg: Double): String = (if (kg < 0) "−" else "+") + "${two.format(kotlin.math.abs(value(kg)))} $unit"
    fun signedNumber(kg: Double): String = (if (kg > 0.05) "+" else if (kg < -0.05) "−" else "") + one.format(kotlin.math.abs(value(kg)))
    fun day(epoch: Long, f: DateTimeFormatter = dayMonth): String = Instant.ofEpochSecond(epoch).atZone(zone).format(f)
    fun dayKey(key: String, f: DateTimeFormatter = dayMonthYear): String = runCatching { LocalDate.parse(key).format(f) }.getOrDefault(key)
}

@Composable
internal fun rememberWeightFormat(units: UnitSystem): WeightFormat {
    val unit = UnitFormatter.massUnit(units)
    return remember(units, unit) { WeightFormat(units, unit, Locale.getDefault()) }
}

@Composable
private fun Hero(s: CoreWeight.Snapshot, fromPlan: Boolean, fmt: WeightFormat) {
    val colors = Forge.colors
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                Text(fmt.mass(s.latest.kg), style = forgeFigureStyle(44f), color = colors.text, maxLines = 1)
                // Relative, as iOS says it ("2 hours ago"), so a stale weigh-in reads as stale at a glance.
                val ago = android.text.format.DateUtils.getRelativeTimeSpanString(
                    minOf(s.latest.at * 1000, System.currentTimeMillis()), System.currentTimeMillis(),
                    android.text.format.DateUtils.MINUTE_IN_MILLIS).toString()
                    // Mid-sentence: the platform capitalises the phrase on its own ("Vor 6 Tagen").
                    .replaceFirstChar { it.lowercase(java.util.Locale.getDefault()) }
                Text(stringResource(R.string.wt_last_weigh_in, ago),
                     style = Forge.type.footnote, color = colors.textSecondary)
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(fmt.mass(s.trendKg), style = forgeFigureStyle(20f), color = colors.text)
                Text(stringResource(if (s.trendSettled) R.string.wt_trend else R.string.wt_trend_settling),
                     style = Forge.type.footnote, color = colors.textSecondary)
            }
        }
        s.goal?.let { g ->
            val maintain = g.band != null || g.baseline == g.target
            Text(stringResource(if (maintain) R.string.wt_goal_stay else R.string.wt_goal, fmt.mass(g.target)),
                 style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary)
            if (fromPlan) Text(stringResource(R.string.wt_goal_from_plan), style = Forge.type.footnote, color = colors.textTertiary)
        }
    }
}

@Composable
private fun SectionTitle(text: String) {
    // The column spaces its children `gap` apart; iOS sets sections `sectionGap` apart, so the title adds the rest.
    ForgeSectionLabel(text, style = Forge.type.title2, color = Forge.colors.text,
         modifier = Modifier.padding(top = ForgeMetrics.sectionGap - ForgeMetrics.gap).semantics { heading() })
}

@Composable
private fun LogButton(onClick: () -> Unit) {
    val tint = Forge.colors.accent
    // Tinted, as iOS's prominent button draws it in the new design: a wash of the accent, the label in it.
    Box(Modifier.padding(top = ForgeMetrics.sectionGap - ForgeMetrics.gap).fillMaxWidth().height(50.dp)
            .background(tint.copy(alpha = 0.18f), RoundedCornerShape(ForgeMetrics.panelRadius))
            .clickable(onClick = onClick), contentAlignment = Alignment.Center) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.AddCircle, contentDescription = null, tint = tint.legibleOnWash(0.18f), modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(8.dp))
            Text(stringResource(R.string.wt_log), style = Forge.type.headline, color = tint.legibleOnWash(0.18f))
        }
    }
}

/** Tinted only against a goal: without one, losing is not "good" and gaining is not "bad". */
@Composable
private fun deltaColor(delta: Double?, goal: CoreWeight.Goal?): Color {
    val colors = Forge.colors
    if (delta == null || kotlin.math.abs(delta) <= 0.05 || goal == null || goal.band != null || goal.baseline == goal.target) return colors.text
    val toward = if (goal.target > goal.baseline) delta > 0 else delta < 0
    return if (toward) ForgeTokens.Color.systemGreen.resolve() else ForgeTokens.Color.systemOrange.resolve()
}

// MARK: Overview

@Composable
private fun Overview(p: CoreWeight.Page, s: CoreWeight.Snapshot, fmt: WeightFormat, onRate: (String) -> Unit,
                     onEvent: (EventDraft) -> Unit, onLog: () -> Unit) {
    val set = p.settings
    if (set.shows("milestones")) s.milestones?.let { m -> MilestonesCard(m, s.goal, fmt) }
    if (set.shows("forecast")) ForecastCard(s, fmt, onRate)
    if (set.shows("events")) EventsCard(s, fmt, onEvent)
    if (set.shows("changes")) ChangesCard(s, fmt)
    if (set.shows("week")) s.week?.let { WeekCard(it, fmt) }
    LogButton(onLog)
}

@Composable
private fun MilestonesCard(m: CoreWeight.Milestones, goal: CoreWeight.Goal?, fmt: WeightFormat) {
    val colors = Forge.colors
    val tint = ForgeArea.WEIGHT.accent(or = WEIGHT_TINT.resolve())
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(96.dp), contentAlignment = Alignment.Center) {
                val track = colors.inset
                Canvas(Modifier.size(96.dp)) {
                    val stroke = Stroke(width = 9.dp.toPx(), cap = StrokeCap.Round)
                    drawArc(track, 135f, 270f, false, style = stroke)
                    drawArc(tint, 135f, 270f * m.progress.toFloat().coerceIn(0f, 1f), false, style = stroke)
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(NumberFormat.getPercentInstance(Locale.getDefault()).format(m.progress.coerceIn(0.0, 1.0)),
                         style = forgeFigureStyle(22f), color = colors.text)
                    Text(stringResource(R.string.wt_of_the_way), style = Forge.type.caption, color = colors.textSecondary)
                }
            }
            Spacer(Modifier.width(ForgeMetrics.space4))
            Column(Modifier.weight(1f)) {
                if (m.next != null) {
                    Text(stringResource(R.string.wt_next_stop), style = Forge.type.footnote, color = colors.textSecondary)
                    Text(fmt.mass(m.next), style = forgeFigureStyle(28f), color = colors.text)
                    m.toNextKg?.let { Text(stringResource(R.string.wt_to_go, fmt.mass(it)), style = Forge.type.footnote, color = colors.textSecondary) }
                } else {
                    Text(stringResource(R.string.wt_all_stops), style = Forge.type.headline, color = colors.text)
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            m.route.forEachIndexed { i, stop ->
                val reached = stop.reachedDay != null
                if (i > 0) Box(Modifier.weight(1f).height(3.dp).background(if (reached) tint else colors.divider))
                Box(Modifier.size(14.dp).background(if (reached) tint else colors.surface, CircleShape)
                        .border(2.dp, if (reached) tint else colors.textTertiary, CircleShape))
            }
        }
        Spacer(Modifier.height(14.dp))
        Text(stringResource(R.string.wt_stops_reached, m.reachedCount, m.route.size),
             style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary)
        // Where the ring counts from, as iOS: without it "0 % of the way" beside "−3 kg since start" read as a fault.
        goal?.let { g ->
            Spacer(Modifier.height(14.dp))
            Text(stringResource(R.string.wt_goal_counted_from, fmt.mass(g.baseline), fmt.day(g.createdAt, fmt.dayMonthYear)),
                 style = Forge.type.caption, color = colors.textTertiary)
        }
    }
}

@Composable
private fun ForecastCard(s: CoreWeight.Snapshot, fmt: WeightFormat, onRate: (String) -> Unit) {
    val colors = Forge.colors
    val f = s.forecast
    val modes = listOf("current", "overall", "wish")
    SectionTitle(stringResource(R.string.wt_forecast))
    ForgeCard(Modifier.fillMaxWidth()) {
        ForgeSegmented(listOf(stringResource(R.string.wt_rate_current), stringResource(R.string.wt_rate_overall),
                              stringResource(R.string.wt_rate_plan)), modes.indexOf(f.rateMode).coerceAtLeast(0),
                       Modifier.fillMaxWidth()) { onRate(modes[it]) }
        Spacer(Modifier.height(ForgeMetrics.space3))
        Text(forecastSentence(s, fmt), style = Forge.type.body, color = colors.text)
        Spacer(Modifier.height(ForgeMetrics.space2))
        val fromLow = f.basis == BASIS_LOW
        val basisLine = if (fromLow) stringResource(R.string.wt_basis_low, fmt.mass(f.startKg), fmt.day(f.startAt))
                        else stringResource(R.string.wt_basis_trend, fmt.mass(f.startKg))
        Text(basisLine, style = Forge.type.footnote, color = colors.textSecondary)
        if (f.rateMode == "wish") {
            val wishLine = when (s.rates.wishSource) {
                WISH_PLAN -> R.string.wt_wish_plan; WISH_GOAL -> R.string.wt_wish_goal; WISH_MANUAL -> R.string.wt_wish_manual
                else -> R.string.wt_wish_none
            }
            Text(stringResource(wishLine), style = Forge.type.footnote, color = colors.textSecondary)
            if (s.rates.wishIsSteep) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Warning, null, tint = ForgeTokens.Color.systemOrange.resolve(), modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(R.string.wt_wish_steep), style = Forge.type.footnote, color = ForgeTokens.StrandPalette.statusWarningForeground.resolve())
                }
            }
        }
    }
}

@Composable
private fun forecastSentence(s: CoreWeight.Snapshot, fmt: WeightFormat): String {
    val f = s.forecast
    val rate = f.rateKgPerWeek?.let { stringResource(R.string.wt_per_week, fmt.rate(it)) } ?: "—"
    val target = fmt.mass(s.goal?.target ?: 0.0)
    return when (f.state) {
        "arriving" -> {
            val date = f.targetAt?.let { fmt.day(it, fmt.dayMonthYear) } ?: ""
            if (f.rateMode == "wish") stringResource(R.string.wt_fc_arriving_plan, rate, target, date)
            else stringResource(R.string.wt_fc_arriving, rate, target, date)
        }
        "reached" -> stringResource(R.string.wt_fc_reached)
        "movingAway" -> stringResource(R.string.wt_fc_away, rate)
        "tooSlow" -> stringResource(R.string.wt_fc_slow, rate)
        "notEnoughData" -> stringResource(if (f.rateMode == "wish") R.string.wt_fc_no_plan else R.string.wt_fc_too_few)
        "withinBand" -> stringResource(R.string.wt_fc_in_band)
        "outsideBand" -> stringResource(R.string.wt_fc_out_band)
        else -> if (f.rateKgPerWeek == null) stringResource(R.string.wt_fc_too_few) else stringResource(R.string.wt_fc_no_goal, rate)
    }
}

@Composable
private fun EventsCard(s: CoreWeight.Snapshot, fmt: WeightFormat, onEvent: (EventDraft) -> Unit) {
    val colors = Forge.colors
    val current = s.events.filter { it.phase != "archived" }
    val archived = s.events.filter { it.phase == "archived" }
    var showArchive by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { SectionTitle(stringResource(R.string.wt_dates)) }
        TextButton(onClick = { onEvent(EventDraft(null, "", LocalDate.now().plusMonths(1))) }) {
            Icon(Icons.Rounded.Add, contentDescription = null, tint = colors.accent, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(4.dp))
            Text(stringResource(R.string.wt_add), color = colors.accent, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold))
        }
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        if (current.isEmpty()) {
            Text(stringResource(R.string.wt_dates_empty), style = Forge.type.footnote, color = colors.textSecondary,
                 modifier = Modifier.padding(ForgeMetrics.space4))
        }
        current.forEachIndexed { i, e ->
            if (i > 0) HorizontalDivider(color = colors.divider, modifier = Modifier.padding(start = ForgeMetrics.space4))
            EventRow(e, fmt, onEvent)
        }
        if (archived.isNotEmpty()) {
            HorizontalDivider(color = colors.divider)
            Text(stringResource(R.string.wt_past_dates, archived.size), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.textSecondary,
                 modifier = Modifier.fillMaxWidth().clickable { showArchive = !showArchive }.padding(ForgeMetrics.space4))
            if (showArchive) archived.forEach { EventRow(it, fmt, onEvent) }
        }
    }
}

@Composable
private fun EventRow(e: CoreWeight.EventForecast, fmt: WeightFormat, onEvent: (EventDraft) -> Unit) {
    val colors = Forge.colors
    val date = fmt.dayKey(e.event.day)
    Row(Modifier.fillMaxWidth().clickable {
            onEvent(EventDraft(e.event.id, e.event.name, runCatching { LocalDate.parse(e.event.day) }.getOrDefault(LocalDate.now())))
        }.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space3),
        verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(e.event.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(when {
                e.phase != "upcoming" -> date
                e.daysAway == 0 -> stringResource(R.string.wt_date_today, date)
                else -> pluralStringResource(R.plurals.wt_date_in_days, e.daysAway, date, e.daysAway)
            }, style = Forge.type.footnote, color = colors.textSecondary)
        }
        Column(horizontalAlignment = Alignment.End) {
            if (e.phase == "upcoming") {
                Text(e.predictedKg?.let { fmt.mass(it) } ?: "—", style = forgeFigureStyle(17f), color = colors.text)
                Text(stringResource(R.string.wt_expected), style = Forge.type.caption, color = colors.textSecondary)
            } else {
                Text(e.measuredKg?.let { fmt.mass(it) } ?: "—", style = forgeFigureStyle(17f), color = colors.text)
                Text(e.predictedBeforeKg?.let { stringResource(R.string.wt_measured_vs, fmt.mass(it)) } ?: stringResource(R.string.wt_measured),
                     style = Forge.type.caption, color = colors.textSecondary)
            }
        }
    }
}

@Composable
private fun ChangesCard(s: CoreWeight.Snapshot, fmt: WeightFormat) {
    val colors = Forge.colors
    SectionTitle(StudioText.t("Change on the trend"))
    ForgeCard(Modifier.fillMaxWidth()) {
        Row {
            listOf(7, 30, 90, null).forEach { days ->
                val value = s.changes.firstOrNull { it.days == days }?.kg
                Column(Modifier.weight(1f)) {
                    Text(value?.let { fmt.signed(it) } ?: "—", style = forgeFigureStyle(18f), color = deltaColor(value, s.goal), maxLines = 1)
                    Text(if (days == null) (s.readings.minOfOrNull { it.at }?.let { StudioText.t("since %@", fmt.day(it)) } ?: stringResource(R.string.wt_since_start)) else pluralStringResource(R.plurals.wt_days, days, days),
                         style = Forge.type.footnote, color = colors.textSecondary)
                }
            }
        }
    }
}

@Composable
private fun WeekCard(w: CoreWeight.Week, fmt: WeightFormat) {
    val colors = Forge.colors
    val tint = ForgeArea.WEIGHT.accent(or = WEIGHT_TINT.resolve())
    SectionTitle(stringResource(R.string.wt_this_week))
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            // A line needs two points; a week with one weigh-in shows its figures alone.
            if (w.readings.size > 1 || w.trend.size > 1) {
                Column(Modifier.weight(1f)) {
                    WeightLines(w.readings, w.trend, null, null, Modifier.fillMaxWidth().height(110.dp), dots = false)
                    val days = (w.readings + w.trend).map { it.at }
                    val weekday = remember { DateTimeFormatter.ofPattern("EEE", Locale.getDefault()) }
                    Row(Modifier.fillMaxWidth().clearAndSetSemantics { }, horizontalArrangement = Arrangement.SpaceBetween) {
                        Text(fmt.day(days.min(), weekday), style = Forge.type.caption, color = colors.textSecondary)
                        Text(fmt.day(days.max(), weekday), style = Forge.type.caption, color = colors.textSecondary)
                    }
                }
                Spacer(Modifier.width(ForgeMetrics.space3))
            }
            Column(if (w.readings.size > 1 || w.trend.size > 1) Modifier.width(132.dp) else Modifier.fillMaxWidth(),
                   verticalArrangement = Arrangement.spacedBy(6.dp)) {
                WeekFigure(stringResource(R.string.wt_high), fmt.mass(w.high.kg), colors.textSecondary)
                WeekFigure(StudioText.t("Last"), fmt.mass(w.latest.kg), colors.text)
                WeekFigure(stringResource(R.string.wt_trend_label), fmt.mass(w.trendKg), tint)
                WeekFigure(stringResource(R.string.wt_low), fmt.mass(w.low.kg), colors.textSecondary)
            }
        }
    }
}

@Composable
private fun WeekFigure(label: String, value: String, tint: Color) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleText(), modifier = Modifier.weight(1f))
        Text(value, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
    }
}

/**
 * The scale's readings as dots (or a thin line) and the trend as the page's line, with the goal as a dashed rule and
 * a maintain goal's band behind it. Drawn here rather than in a chart library, as the other Forge cards draw theirs.
 */
@Composable
private fun WeightLines(readings: List<CoreWeight.Point>, trend: List<CoreWeight.Point>, goalKg: Double?, band: Double?,
                        modifier: Modifier, dots: Boolean = true, labels: Boolean = dots, dateTicks: DateTimeFormatter? = null,
                        /** Kilograms to the wearer's unit, so the axis reads in kg or lb as every other figure does. */
                        perKg: Double = 1.0,
                        /** Held, the readings are read one by one; the dot stands on the trend of that moment. */
                        reader: ForgeChartReader? = null, reading: ((Int) -> ChartReading?)? = null,
                        /** Where nothing was weighed for long: the trend stays open there. */
                        gaps: List<ChartGapMark> = emptyList()) {
    val colors = Forge.colors
    val tint = ForgeArea.WEIGHT.accent(or = WEIGHT_TINT.resolve())
    val goalColor = ForgeTokens.Color.systemGreen.resolve()
    val faint = colors.textTertiary
    val grid = colors.divider
    val surface = colors.surface
    val labelColor = colors.textSecondary.toArgb()
    val goalWord = stringResource(R.string.wt_goal_word)
    val density = androidx.compose.ui.platform.LocalDensity.current
    val labelPx = with(density) { 12.sp.toPx() }
    val monthFmt = remember { DateTimeFormatter.ofPattern("LLL", Locale.getDefault()) }
    val all = readings + trend
    if (all.isEmpty()) return
    val values = all.map { it.kg } + listOfNotNull(goalKg?.let { it - (band ?: 0.0) }, goalKg?.let { it + (band ?: 0.0) })
    val lo = values.min() - 0.5
    val hi = values.max() + 0.5
    val t0 = all.minOf { it.at }.toDouble()
    val t1 = all.maxOf { it.at }.toDouble().coerceAtLeast(t0 + 1)
    // The axes as iOS's chart draws them: round values in a gutter on the left, months along the bottom.
    val step = listOf(0.5, 1.0, 2.0, 5.0, 10.0, 20.0).firstOrNull { (hi - lo) * perKg / it < 4 } ?: 50.0
    val ticks = generateSequence(kotlin.math.ceil(lo * perKg / step) * step) { it + step }.takeWhile { it <= hi * perKg }.toList()
    fun tickText(v: Double) = if (step < 1) "%.1f".format(v) else "%.0f".format(v)
    val pad = with(density) { 6.dp.toPx() }
    val gutter = android.graphics.Paint().apply { textSize = labelPx }
    val left = if (labels) (ticks.maxOfOrNull { gutter.measureText(tickText(it)) } ?: 0f) + pad else 0f
    val bottom = if (labels || dateTicks != null) labelPx + pad else 0f
    val held = if (reader == null || reading == null) Modifier else {
        val spots = remember(readings, gaps) { ForgeChartReadingMath.spots(readings.map { it.at.toDouble() to it.kg }, gaps) }
        Modifier
            .forgeChartReading(reader, spots.size) { at, size -> ForgeChartReadingMath.spot(t0 + ((at.x - left) / (size.width - left)).toDouble() * (t1 - t0), spots) }
            .forgeChartMark(reader) { i -> spots.getOrNull(i)?.let { p ->
                ChartMark((left + (p.at - t0) / (t1 - t0) * (size.width - left)).toFloat(),
                          p.value?.let { ((hi - it) / (hi - lo) * (size.height - bottom)).toFloat() }, tint)
            } }
            .forgeChartSteps(reader, spots.size, reading)
    }
    Canvas(held.then(modifier)) {
        val paint = android.graphics.Paint().apply { color = labelColor; textSize = labelPx; isAntiAlias = true }
        val plotW = size.width - left
        val plotH = size.height - bottom
        fun x(t: Long) = (left + (t - t0) / (t1 - t0) * plotW).toFloat()
        fun y(v: Double) = ((hi - v) / (hi - lo)).toFloat() * plotH
        // A report's period: four dates along the bottom, as iOS's report chart marks it.
        if (dateTicks != null && !labels) {
            val zone = ZoneId.systemDefault()
            (0 until 4).forEach { i ->
                val t = t0 + (t1 - t0) * (i + 0.5f) / 4f
                val text = Instant.ofEpochSecond(t.toLong()).atZone(zone).format(dateTicks)
                drawContext.canvas.nativeCanvas.drawText(text, x(t.toLong()) - paint.measureText(text) / 2, size.height - 2f, paint)
            }
        }
        if (labels) {
            ticks.forEach { v ->
                forgeGridLine(grid, y(v / perKg), left)
                drawContext.canvas.nativeCanvas.drawText(tickText(v), 0f, y(v / perKg) + labelPx / 3, paint)
            }
            // A dotted rule at each month's start, named below the plot; a span of a day or two has none.
            val zone = ZoneId.systemDefault()
            val month = Instant.ofEpochSecond(t0.toLong()).atZone(zone).toLocalDate().withDayOfMonth(1).plusMonths(1)
            val lastDay = Instant.ofEpochSecond(t1.toLong()).atZone(zone).toLocalDate()
            val months = generateSequence(month) { it.plusMonths(1) }.takeWhile { !it.isAfter(lastDay) }.toList()
            val every = ((months.size + 5) / 6).coerceAtLeast(1)
            months.forEachIndexed { i, m ->
                if (i % every != 0) return@forEachIndexed
                val mx = x(m.atStartOfDay(zone).toEpochSecond())
                drawLine(faint.copy(alpha = 0.35f), Offset(mx, 0f), Offset(mx, plotH), 1f,
                         pathEffect = PathEffect.dashPathEffect(floatArrayOf(3f, 5f)))
                drawContext.canvas.nativeCanvas.drawText(m.format(monthFmt), mx + 4f, size.height - 2f, paint)
            }
            if (goalKg != null) {
                paint.color = goalColor.toArgb(); paint.isFakeBoldText = true
                drawContext.canvas.nativeCanvas.drawText(goalWord, left + 4f, y(goalKg) - 6f, paint)
            }
        }
        if (goalKg != null) {
            if (band != null) drawRect(goalColor.copy(alpha = 0.12f), Offset(left, y(goalKg + band)),
                                       androidx.compose.ui.geometry.Size(plotW, y(goalKg - band) - y(goalKg + band)))
            drawLine(goalColor, Offset(left, y(goalKg)), Offset(size.width, y(goalKg)), 1.5.dp.toPx(),
                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f)))
        }
        if (dots) readings.forEach { drawCircle(faint, 2.dp.toPx(), Offset(x(it.at), y(it.kg))) }
        else if (readings.size > 1) {
            val path = Path().apply { readings.forEachIndexed { i, p -> if (i == 0) moveTo(x(p.at), y(p.kg)) else lineTo(x(p.at), y(p.kg)) } }
            drawPath(path, faint, style = Stroke(1.5.dp.toPx(), cap = StrokeCap.Round))
        }
        if (trend.size > 1) {
            // A few weeks without a weigh-in are dashed; a longer silence stays open, the trend says nothing about it.
            val times = trend.map { it.at.toDouble() }
            val stretch = ForgeChartReadingMath.stretches(times, gaps)
            forgeEstimated(gaps, times, trend.map { Offset(x(it.at), y(it.kg)) }, tint)
            trend.indices.groupBy { stretch[it] }.toSortedMap().values.let { runs ->
                runs.forEachIndexed { r, run ->
                    if (run.size > 1) forgeTrendLine(run.map { Offset(x(trend[it].at), y(trend[it].kg)) }, tint, surface, floor = null, end = r == runs.size - 1)
                    else forgeEndPoint(Offset(x(trend[run[0]].at), y(trend[run[0]].kg)), tint, surface)
                }
            }
        }
    }
}

/**
 * The weigh-ins in the frame of every metric page: the span, the arrows and the swipe to the time before, the chart that is
 * read by holding, and its large view. Held, a weigh-in stands above the chart with the trend of that moment.
 */
@Composable
private fun WeightTrend(s: CoreWeight.Snapshot, fmt: WeightFormat) {
    val state = rememberMetricSpan("quarter")
    val zone = ZoneId.systemDefault()
    fun day(p: CoreWeight.Point) = Instant.ofEpochSecond(p.at).atZone(zone).toLocalDate()
    val points = remember(s) { s.readings.sortedBy { it.at }.map { day(it).toString() to it.kg } }
    val window = rememberMetricWindow(state, points)
    val readings = remember(s, window) { s.readings.filter { day(it).toString() in window }.sortedBy { it.at } }
    val trend = remember(s, window) { s.trend.filter { day(it).toString() in window }.sortedBy { it.at } }
    rememberUsual(points, "weight", format = fmt::mass)?.let {
        Text(it, style = Forge.type.body, color = Forge.colors.text)
    }
    MetricSpanSwitch(state.span) { state.choose(it) }
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(Modifier.metricTurns(state.back, window.hasEarlier) { state.back = it }, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            MetricTimeBar(window, state.back, { state.back = it }) {
                if (readings.size > 1) LargeChartButton(stringResource(R.string.wt_title), readings.first().at..readings.last().at, 6 * 86_400L) { height, looked ->
                    WeightReadable(readings.filter { it.at in looked }, trend.filter { it.at in looked }, s, fmt, height)
                }
            }
            if (readings.isEmpty()) Text(com.noop.core.StudioText.t("No data"), style = Forge.type.body, color = Forge.colors.textSecondary)
            else WeightReadable(readings, trend, s, fmt, 220.dp)
            Text(stringResource(R.string.wt_chart_legend), style = Forge.type.caption, color = Forge.colors.textSecondary)
        }
    }
}

@Composable
private fun WeightReadable(readings: List<CoreWeight.Point>, trend: List<CoreWeight.Point>, s: CoreWeight.Snapshot, fmt: WeightFormat,
                           height: androidx.compose.ui.unit.Dp) {
    val reader = rememberChartReader(readings)
    val trendWord = stringResource(R.string.wt_col_trend)
    val scaleWord = StudioText.t("Scale")
    val gaps = remember(readings) {
        com.noop.core.CoreCharts.gaps(com.noop.core.CoreCharts.Kind.MEASURE, readings.map { it.at }).map { it.mark() }
    }
    val spots = remember(readings, gaps) { ForgeChartReadingMath.spots(readings.map { it.at.toDouble() to it.kg }, gaps) }
    val read = { i: Int -> spots.getOrNull(i)?.let { spot ->
        val at = spot.at.toLong()
        // The line is the trend, so the trend is the number and the scale's own reading stands beside it, as on the iPhone.
        val line = trend.lastOrNull { it.at <= at }?.kg?.takeIf { spot.point != null }
        val beside = if (spot.point == null) spot.note else if (line == null) null else "$trendWord · $scaleWord ${fmt.mass(spot.value ?: line)}"
        ChartReading((line ?: spot.value)?.let(fmt::mass).orEmpty(), fmt.day(at, fmt.weekdayDate), beside)
    } }
    Column {
        ForgeChartReadout(reader, spots.indexOfLast { it.point != null }.takeIf { it >= 0 }, reading = read)
        WeightLines(readings, trend, s.goal?.target, s.goal?.band,
                    Modifier.fillMaxWidth().height(height).spokenChart(stringResource(R.string.wt_title), listOf(
                        ChartLine(trendWord, trend.map { it.kg }),
                        ChartLine(stringResource(R.string.wt_col_scale), readings.map { it.kg })), massFigure()),
                    perKg = fmt.value(1.0), reader = reader, reading = read, gaps = gaps)
    }
}

// MARK: History

@Composable
private fun History(p: CoreWeight.Page, s: CoreWeight.Snapshot, fmt: WeightFormat, hidden: Set<String> = emptySet(),
                    onLog: () -> Unit, onEdit: (CoreWeight.LogRow) -> Unit) {
    val colors = Forge.colors
    LogButton(onLog)
    SectionTitle(stringResource(R.string.wt_logbook))
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        Row(Modifier.padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2)) {
            Text(stringResource(R.string.wt_col_day), style = Forge.type.caption, color = colors.textSecondary, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.wt_col_scale), style = Forge.type.caption, color = colors.textSecondary, modifier = Modifier.width(72.dp), textAlign = TextAlign.End)
            Text(stringResource(R.string.wt_col_trend), style = Forge.type.caption, color = colors.textSecondary, modifier = Modifier.width(64.dp), textAlign = TextAlign.End)
            Text(stringResource(R.string.wt_col_week), style = Forge.type.caption, color = colors.textSecondary, modifier = Modifier.width(60.dp), textAlign = TextAlign.End)
        }
        val rows = remember(s.log, hidden) {
            s.log.take(400).filter { it.reading.id == null || it.reading.id !in hidden }
        }
        ForgeLongRows(rows) { row ->
            HorizontalDivider(color = colors.divider, modifier = Modifier.padding(start = ForgeMetrics.space4))
            Column(Modifier.fillMaxWidth().clickable(enabled = row.reading.id != null) { onEdit(row) }
                       .padding(horizontal = ForgeMetrics.space4, vertical = ForgeMetrics.space2)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(fmt.day(row.reading.at), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                        // Only an imported reading names its source: on every row of one's own it was noise.
                        if (row.reading.source != SOURCE_NOOP) {
                            Text(stringResource(R.string.wt_src_health), style = Forge.type.caption, color = colors.textTertiary)
                        }
                    }
                    Text(fmt.mass(row.reading.kg), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                         modifier = Modifier.width(72.dp), textAlign = TextAlign.End, maxLines = 1)
                    Text(fmt.mass(row.trendKg), style = Forge.type.subhead, color = colors.textSecondary,
                         modifier = Modifier.width(64.dp), textAlign = TextAlign.End, maxLines = 1)
                    Text(row.weeklyRateKg?.let { fmt.signedNumber(it) } ?: "—", style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                         color = deltaColor(row.weeklyRateKg, s.goal), modifier = Modifier.width(60.dp), textAlign = TextAlign.End)
                }
                row.reading.note?.takeIf { it.isNotBlank() }?.let { Text(it, style = Forge.type.footnote, color = colors.textSecondary) }
                row.reading.waterMark?.let { waterMarkName(it) }?.let { name ->
                    // As iOS's logbook: the mark with a drop, under the note.
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Rounded.WaterDrop, null,
                            tint = colors.textSecondary, modifier = Modifier.size(12.dp))
                        Text(stringResource(name), style = Forge.type.caption, color = colors.textSecondary)
                    }
                }
                row.milestoneKg?.let { m ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Flag, null, tint = ForgeArea.WEIGHT.accent(or = WEIGHT_TINT.resolve()), modifier = Modifier.size(14.dp))
                        Spacer(Modifier.width(4.dp))
                        Text(stringResource(R.string.wt_reached, fmt.mass(m)), style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold),
                             color = ForgeArea.WEIGHT.accent(or = WEIGHT_TINT.resolve()))
                    }
                }
            }
        }
    }
    Text(stringResource(R.string.wt_log_hint), style = Forge.type.footnote, color = colors.textTertiary)
}

// MARK: Reports

@Composable
private fun Reports(p: CoreWeight.Page, s: CoreWeight.Snapshot, fmt: WeightFormat) {
    var period by remember { mutableIntStateOf(0) }
    ForgeSegmented(listOf(stringResource(R.string.wt_months), stringResource(R.string.wt_years)), period, Modifier.fillMaxWidth()) { period = it }
    val list = if (period == 0) s.months else s.years
    if (list.isEmpty()) {
        ForgeCard(Modifier.fillMaxWidth()) { Text(stringResource(R.string.wt_empty_title), style = Forge.type.body, color = Forge.colors.textSecondary) }
    }
    list.take(36).forEach { ReportCard(it, s.goal, fmt) }
}

@Composable
private fun ReportCard(r: CoreWeight.Report, goal: CoreWeight.Goal?, fmt: WeightFormat) {
    val colors = Forge.colors
    val title = Instant.ofEpochSecond(r.start).atZone(ZoneId.systemDefault()).format(if (r.period == "month") fmt.monthYear else fmt.year)
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title.replaceFirstChar { it.titlecase() }, style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                 modifier = Modifier.weight(1f))
            Text(pluralStringResource(R.plurals.wt_weigh_ins, r.count, r.count), style = Forge.type.footnote, color = colors.textSecondary)
        }
        Spacer(Modifier.height(ForgeMetrics.space3))
        if (!r.enough) {
            Text(stringResource(R.string.wt_report_too_few), style = Forge.type.footnote, color = colors.textSecondary)
            return@ForgeCard
        }
        Row {
            ReportFigure(stringResource(R.string.wt_lowest), r.low?.let { fmt.mass(it.kg) } ?: "—", r.low?.let { fmt.day(it.at) }, Modifier.weight(1f))
            ReportFigure(stringResource(R.string.wt_average), r.averageKg?.let { fmt.mass(it) } ?: "—",
                         r.vsPreviousKg?.let { stringResource(R.string.wt_vs_before, fmt.signed(it)) }, Modifier.weight(1f))
        }
        Spacer(Modifier.height(ForgeMetrics.space2))
        Row {
            ReportFigure(stringResource(R.string.wt_trend_change), r.trendChangeKg?.let { fmt.signed(it) } ?: "—", null, Modifier.weight(1f))
            ReportFigure(stringResource(R.string.wt_per_week_label), r.ratePerWeekKg?.let { fmt.signed(it) } ?: "—", null, Modifier.weight(1f))
        }
        Spacer(Modifier.height(ForgeMetrics.space3))
        // The goal line only near the period's own values; far below, it flattens the period into a straight line.
        val lo = r.trend.minOfOrNull { it.kg }; val hi = r.trend.maxOfOrNull { it.kg }
        val goalNear = goal?.target?.takeIf { lo != null && hi != null && it >= lo - 2 && it <= hi + 2 }
        WeightLines(emptyList(), r.trend, goalNear, null, Modifier.fillMaxWidth().height(96.dp), labels = false,
                    dateTicks = if (r.period == "month") fmt.dayMonth else fmt.monthShort)
    }
}

@Composable
private fun ReportFigure(label: String, value: String, sub: String?, modifier: Modifier) {
    val colors = Forge.colors
    Column(modifier) {
        Text(label, style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary)
        Text(value, style = forgeFigureStyle(18f), color = colors.text)
        sub?.let { Text(it, style = Forge.type.caption, color = colors.textSecondary) }
    }
}
