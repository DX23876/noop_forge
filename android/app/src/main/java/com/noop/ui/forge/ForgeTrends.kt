package com.noop.ui.forge

import androidx.compose.ui.semantics.clearAndSetSemantics
import com.noop.core.ChartFigure
import com.noop.core.StudioText
import androidx.compose.ui.draw.clip
import androidx.compose.material.icons.rounded.EventAvailable
import androidx.compose.material.icons.rounded.EventRepeat
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material3.HorizontalDivider
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.asPaddingValues
import kotlin.math.abs
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.graphics.vector.ImageVector
import android.text.format.DateFormat
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material.icons.rounded.IosShare
import com.noop.analytics.WeeklyDigestEngine
import com.noop.analytics.WeeklyMetric
import com.noop.analytics.WeeklyMetricSummary
import com.noop.ui.UnitPrefs
import com.noop.ui.effortDisplayFactor
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.horizontalScroll
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.sp
import androidx.compose.ui.geometry.Size
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.ui.unit.Dp
import com.noop.R
import com.noop.core.CoreForgeDisplay
import com.noop.core.CoreImportedHistoryEnd
import com.noop.core.CoreRead
import com.noop.core.CoreTrendWindow
import com.noop.core.CoreTrendsChange
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt

/** The points of the [days] ending with [today], the window a trend card draws. Whether it moved is the core's. */
private fun lastDays(points: List<CoreRead.Point>, days: Int, today: LocalDate): List<CoreRead.Point> {
    val start = today.minusDays(days - 1L).toString()
    return points.filter { it.day >= start && it.day <= today.toString() }
}

/** A share of change (0.2) as the whole percent a card prints (20). */
private fun wholePercent(share: Double?): Int? = share?.let { (it * 100).roundToInt() }

private const val SHORT_DATE_SKELETON = "dMMM"

private val windows = listOf(7 to R.string.forge_days_7, 30 to R.string.forge_days_30, 90 to R.string.forge_days_90)

/** The Trends ranges as iOS offers them (`TrendsView.Range`): trailing days, null for all history. */
private enum class TrendRange(val days: Int?, val labelRes: Int, val nameRes: Int) {
    Week(7, R.string.forge_tr_w, R.string.forge_tr_week),
    Month(30, R.string.forge_tr_m, R.string.forge_tr_month),
    Quarter(90, R.string.forge_tr_3m, R.string.forge_tr_3months),
    Half(180, R.string.forge_tr_6m, R.string.forge_tr_6months),
    Year(365, R.string.forge_tr_1y, R.string.forge_tr_year),
    // Offered only where the history reaches past a year (`TrendLongView.offersTwoYears`).
    TwoYears(730, R.string.forge_lv_2y_short, R.string.forge_lv_last_2_years),
    All(null, R.string.forge_tr_all, R.string.forge_tr_all_lower),
}

/**
 * Fork (DX23876), Android parity plan 2.3: Trends as iOS lays it out (`TrendsView`): the week in review with its week
 * stepper (the three week means as rings with their change against the week before, and the digest's sentences),
 * the range bar (W, M, 3M, 6M, 1Y, ALL with the trailing caption and the reading count), Charge over the range, the
 * daily signals (heart rate variability, resting heart rate, Effort) and the link to the long training history.
 * Every series comes from the shared core; the digest is the same `WeeklyDigestEngine` the classic card used.
 */
@Composable
fun ForgeTrendsScreen(padding: PaddingValues, width: ForgeWidth, viewModel: com.noop.ui.AppViewModel,
                      onBack: (() -> Unit)? = null) {
    val context = LocalContext.current
    var rangeName by rememberSaveable { mutableStateOf(TrendRange.Quarter.name) }
    val range = TrendRange.valueOf(rangeName)
    var weekOffset by rememberSaveable { mutableIntStateOf(0) }
    // The day picked with "Jump to date", shown as its own card in "Week by week"; null for none.
    var jumpDay by rememberSaveable { mutableStateOf<String?>(null) }
    // The year letter asked for from "More" (iOS `openYearLetter`): its message id while open, and the note when the
    // year holds too few days.
    var yearLetterId by rememberSaveable { mutableStateOf<String?>(null) }
    var yearLetterMissing by remember { mutableStateOf(false) }
    var history by remember { mutableStateOf(false) }
    var reportOpen by remember { mutableStateOf(false) }
    var exploreOpen by remember { mutableStateOf(false) }
    // A past day's score page, from the day card or the Charge calendar.
    var scoreDay by remember { mutableStateOf<ForgeScoreDayTarget?>(null) }
    // The measure whose own page is open over Trends (a score's "More about", a heart tile, a row below).
    var detail by remember { mutableStateOf<CoreRead.Metric?>(null) }
    // The change summary's rows (`CoreTrendsChange`): the card under the range bar and the heart tiles read the same
    // rows, as iOS's `moveBadge` does, so a tile and the summary cannot report one measure's move differently.
    // iOS `ForgeTrendsView.span`: all history has no span before it, so it compares the last year with the one before.
    val summaryDays = (range.days ?: 365).coerceAtMost(365)
    val revision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    // The summary and the series open on what the page last read in this process (`ForgeTabCache`), so Trends opened
    // again draws its cards at once and reads again behind them; a figure is replaced only when the new read is in.
    val summaryKey = "trends.summary.$summaryDays.${LocalDate.now()}"
    var summary by remember(summaryKey) { mutableStateOf(ForgeTabCache.get<CoreTrendsChange.Summary>(summaryKey)) }
    LaunchedEffect(summaryKey, revision) {
        // Opening waits for a session the screen may still be starting, so the first read is not refused.
        summary = ForgeTabCache.put(summaryKey, withContext(Dispatchers.IO) { CoreRead.open(context); CoreTrendsChange.summary(summaryDays) })
    }
    val seriesKey = "trends.series.${LocalDate.now()}"
    var series by remember { mutableStateOf(ForgeTabCache.get<Map<CoreRead.Metric, List<CoreRead.Point>>>(seriesKey)) }
    LaunchedEffect(Unit) {
        series = ForgeTabCache.put(seriesKey, withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val today = LocalDate.now()
            listOf(CoreRead.Metric.Charge, CoreRead.Metric.Effort, CoreRead.Metric.Rest, CoreRead.Metric.Hrv,
                   CoreRead.Metric.RestingHr, CoreRead.Metric.SleepMinutes)
                .associateWith { CoreRead.series(it, "2000-01-01", today.toString()) }
        })
    }
    // The first day each score is calculated here after an imported WHOOP history (`ImportedHistoryEnd`).
    val importEnds by produceState<Map<String, String>>(emptyMap(), revision) {
        value = withContext(Dispatchers.IO) { CoreRead.open(context); CoreImportedHistoryEnd.read() }
    }
    val today = LocalDate.now()
    val colors = Forge.colors
    val effortFormat = rememberEffortFormat()
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(padding)
            .padding(horizontal = ForgeMetrics.screenPadding),
        verticalArrangement = Arrangement.spacedBy(ForgeMetrics.sectionGap),
    ) {
        Column(Modifier.padding(top = ForgeMetrics.space4)) {
            // Opened as a page (from Health) it heads itself with a back arrow, as every page does; as a tab, plainly.
            if (onBack != null) PageTitle(stringResource(R.string.nav_trends), onBack)
            else Text(stringResource(R.string.nav_trends), style = Forge.type.title1, color = Forge.sceneInk.text)
            Text(if (range == TrendRange.TwoYears) stringResource(R.string.forge_lv_last_2_years)
                 else range.days?.let { pluralStringResource(R.plurals.forge_tr_last_days, it, it) } ?: stringResource(R.string.forge_tr_all_history),
                 style = Forge.type.subhead, color = Forge.sceneInk.secondary)
        }
        // The series are kept from the first read on, so none yet means they are being read.
        val all = series ?: run { ForgePageLoading(cards = 3); return@Column }
        if (all.values.all { it.isEmpty() }) {
            Text(stringResource(R.string.forge_not_enough_days), style = Forge.type.body, color = Forge.sceneInk.secondary)
            return@Column
        }
        val firstWeekday = if (WeekStartPrefs.sundayFirst(context)) 1 else 2
        val earliestDay = all.values.mapNotNull { pts -> pts.minOfOrNull { it.day } }.minOrNull()
        // Two years only where the history reaches past one (the core's `trends.window.jump`).
        val twoYears by produceState(false, earliestDay) {
            value = withContext(Dispatchers.IO) { CoreTrendWindow.jump(null, today.toString(), earliestDay, firstWeekday).twoYears }
        }
        RangeBar(range, twoYears) { rangeName = it.name }
        ChangeSummaryCard(summaryDays, summary)
        // Each card falls back to the next wider window that holds a reading (`HostedTrendData.resolve`).
        fun window(m: CoreRead.Metric) = resolveWindow(all[m].orEmpty(), range, today).first
        // A row below opens its measure as iOS's `TabRoute.metricSourced` does: the measure's own page where Android
        // has one, else Explore on that measure.
        fun openMeasure(row: CoreTrendsChange.Row) {
            val metric = when (row.key) {
                "sleep_total_min" -> CoreRead.Metric.SleepMinutes
                "resp_rate" -> CoreRead.Metric.RespRate
                "steps" -> CoreRead.Metric.Steps
                "rest", "sleep_performance" -> CoreRead.Metric.Rest
                else -> null
            }
            if (metric != null) detail = metric
            else {
                com.noop.ui.ExploreLaunch.pendingKey = row.key
                com.noop.ui.ExploreLaunch.pendingTitle = row.title
                exploreOpen = true
            }
        }
        // How much data stands behind each card (iOS `countBasis`), over the window each card actually shows.
        val context = androidx.compose.ui.platform.LocalContext.current
        val basis by produceState<CoreDataBasis.Lines?>(null, all, range, today) {
            value = withContext(Dispatchers.IO) {
                runCatching {
                    CoreDataBasis.lines(context, today, listOf(
                        CoreRead.Metric.Charge to "recovery", CoreRead.Metric.Effort to "strain", CoreRead.Metric.Rest to "rest",
                        CoreRead.Metric.Hrv to "hrv", CoreRead.Metric.RestingHr to "rhr",
                    ).map { (m, key) ->
                        val (pts, eff) = resolveWindow(all[m].orEmpty(), range, today)
                        CoreDataBasis.Item(key, key, pts.map { it.day }, windowDays = eff.days)
                    })
                }.getOrNull()
            }
        }
        val tall = width != ForgeWidth.Compact
        // iOS `scoreCard`: Charge, Effort and Rest in one card, chosen with the capsules on top.
        var scoreName by rememberSaveable { mutableStateOf(TrendScore.Charge.name) }
        ScoreCard(TrendScore.valueOf(scoreName), { scoreName = it.name }, all, range, today, summary, summaryDays,
                  basis, importEnds, tall, effortFormat, onMore = { detail = it })
        // iOS `heartSignals`: heart rate variability and resting heart rate side by side, each with its range average,
        // the move against the window before (the summary's own row, as iOS's `moveBadge`) and its line. A tap opens
        // the measure.
        SectionHeader(StudioText.t("Heart"))
        Row(Modifier.fillMaxWidth().height(androidx.compose.foundation.layout.IntrinsicSize.Max),
            horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            listOf(
                Triple(CoreRead.Metric.Hrv, StudioText.t("HRV") to stringResource(R.string.forge_unit_ms), colors.accent),
                Triple(CoreRead.Metric.RestingHr, StudioText.t("Resting heart rate") to stringResource(R.string.forge_unit_bpm), colors.heart),
            ).forEach { (metric, names, tint) ->
                val pts = window(metric)
                val shownLine by produceState(pts, pts, range, firstWeekday) {
                    value = withContext(Dispatchers.IO) { CoreTrendWindow.line(pts, range.days, today.toString(), firstWeekday).points }
                }
                val mean = pts.map { it.value }.average().takeIf { pts.isNotEmpty() }
                val key = if (metric == CoreRead.Metric.Hrv) "hrv" else "rhr"
                val row = summary?.rows?.firstOrNull { it.key == key }
                MetricTile(
                    icon = if (metric == CoreRead.Metric.Hrv) Icons.Rounded.MonitorHeart else Icons.Rounded.Favorite,
                    tint = tint, label = names.first, value = mean?.roundToInt()?.toString(),
                    unit = names.second,
                    // A tile with nothing stored says what is missing (iOS `emptyBadge`), never a bare dash.
                    noData = basis?.items?.get(key)?.emptyLine ?: stringResource(R.string.forge_no_data),
                    modifier = Modifier.weight(1f).fillMaxHeight().clip(RoundedCornerShape(ForgeMetrics.cardRadius))
                        .clickable { detail = metric },
                    delta = row?.let { moveBadge(it) },
                    below = if (shownLine.size >= 2) {
                        { com.noop.ui.Sparkline(shownLine.map { it.value }, Modifier.padding(top = ForgeMetrics.space2), tint) }
                    } else null,
                )
            }
        }
        // One quiet line under both heart tiles (iOS `heartBasisLine`).
        basis?.heart?.let {
            Text(it, style = Forge.type.caption, color = colors.textTertiary, modifier = Modifier.padding(horizontal = 4.dp))
        }
        // iOS `otherMeasures`: every other measure the summary reads, those that moved first, the steady ones in a line.
        OtherMeasures(summary) { row -> openMeasure(row) }
        // iOS `weekSection`: the week in review sits below the measures.
        WeekReview(all, today, weekOffset, onStep = { weekOffset = it; jumpDay = null }, jumpDay = jumpDay,
                   onJump = { day ->
                       jumpDay = day
                       if (day == null) weekOffset = 0
                   }, onJumpOffset = { weekOffset = it }, onOpen = { scoreDay = it })
        // `TrendsView.yearStrip`: at least a year of Charge, all of it on ALL.
        YearCalendarCard(all[CoreRead.Metric.Charge].orEmpty(), range, today) { day ->
            scoreDay = ForgeScoreDayTarget(com.noop.core.CoreScoreDay.Kind.Charge, day)
        }
        // iOS `moreSection`: the long training history and the one-page report, as two rows.
        SectionHeader(StudioText.t("More"))
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            TrendsMoreRow(Icons.Rounded.EventRepeat, colors.effort, StudioText.t("Training history"),
                          StudioText.t("Strength, cardio and session load over months and years")) { history = true }
            HorizontalDivider(Modifier.padding(start = MenuRowLabelInset), color = colors.divider)
            // The year letter on demand (iOS `openYearLetter`): built by the core, kept in the inbox as read, opened.
            val scope = androidx.compose.runtime.rememberCoroutineScope()
            TrendsMoreRow(Icons.Rounded.EventAvailable, colors.accent, stringResource(R.string.forge_lv_your_year),
                          stringResource(R.string.forge_lv_your_year_sub)) {
                scope.launch {
                    val id = withContext(Dispatchers.IO) { openYearLetter(context) }
                    if (id != null) yearLetterId = id else yearLetterMissing = true
                }
            }
            HorizontalDivider(Modifier.padding(start = MenuRowLabelInset), color = colors.divider)
            TrendsMoreRow(Icons.Rounded.Description, colors.accent, StudioText.t("Export trends report"),
                          StudioText.t("A one-page PDF to keep or share")) { reportOpen = true }
        }
        Spacer(Modifier.height(ForgeMetrics.space2))
    }
    if (history) {
        ForgeOverlayPage(onDismiss = { history = false }) {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) { ForgeTrainingHistoryPage(onClose = { history = false }) }
        }
    }
    ForgeScoreDayOverlay(scoreDay, viewModel) { scoreDay = null }
    if (reportOpen) {
        ForgeOverlayPage(onDismiss = { reportOpen = false }) {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())
                           .padding(WindowInsets.systemBars.asPaddingValues())
                           .padding(horizontal = ForgeMetrics.screenPadding),
                       verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                    PageTitle(StudioText.t("Export trends report"), onBack = { reportOpen = false })
                    ForgeExportReportCard(viewModel)
                }
            }
        }
    }
    if (exploreOpen) {
        ForgeOverlayPage(onDismiss = { exploreOpen = false }) {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                Hosted(stringResource(R.string.nav_explore), onBack = { exploreOpen = false }) {
                    com.noop.ui.TrendsExploreScreen(viewModel)
                }
            }
        }
    }
    ForgeMetricDetail(detail, viewModel) { detail = null }
    yearLetterId?.let { id ->
        com.noop.ui.CoachLetterDialog(com.noop.ui.UpdateStore.from(context), id, onTalk = null,
                                      onDismiss = { yearLetterId = null })
    }
    if (yearLetterMissing) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { yearLetterMissing = false },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = { yearLetterMissing = false }) {
                    Text(stringResource(R.string.forge_library_ok))
                }
            },
            title = { Text(stringResource(R.string.forge_lv_not_enough_title)) },
            text = { Text(pluralStringResource(R.plurals.forge_lv_not_enough_body, YEAR_SO_FAR_MINIMUM_DAYS, YEAR_SO_FAR_MINIMUM_DAYS)) },
        )
    }
}

/** The three scores Trends' score card switches between (iOS `ForgeTrendsView.Score`). */
private enum class TrendScore(val metric: CoreRead.Metric, val labelRes: Int, val seriesKey: String) {
    Charge(CoreRead.Metric.Charge, R.string.forge_charge, "recovery"),
    Effort(CoreRead.Metric.Effort, R.string.forge_effort, "strain"),
    Rest(CoreRead.Metric.Rest, R.string.forge_rest, "rest"),
}

@Composable
private fun TrendScore.tint(): Color = when (this) {
    TrendScore.Charge -> Forge.colors.charge
    TrendScore.Effort -> Forge.colors.effort
    TrendScore.Rest -> Forge.colors.rest
}

/** A heart signal's move from the summary's own row (iOS `moveBadge`): "Steady", or the arrow and the percent. */
@Composable
private fun moveBadge(row: CoreTrendsChange.Row): String {
    val pct = abs(row.change * 100).roundToInt()
    return if (row.verdict == CoreTrendsChange.Verdict.Steady) StudioText.t("Steady")
        else (if (row.change > 0) "↑ " else "↓ ") + "$pct %"
}

/**
 * iOS `scoreCard`: the chosen score's average over the range, its move against the span before, its line (weekly
 * means from three months on, through the core, so a quarter reads as a shape rather than a comb), how much data
 * stands behind it, and the way to the score's own page.
 */
@Composable
private fun ScoreCard(score: TrendScore, onScore: (TrendScore) -> Unit, all: Map<CoreRead.Metric, List<CoreRead.Point>>,
                      range: TrendRange, today: LocalDate, summary: CoreTrendsChange.Summary?, summaryDays: Int,
                      basis: CoreDataBasis.Lines?, importEnds: Map<String, String>, tall: Boolean, effortFormat: (Double) -> String,
                      onMore: (CoreRead.Metric) -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val locale = Locale.getDefault()
    // The window falls back to the next wider range that holds a reading; the chart's span and dates follow the
    // range actually shown, never the one picked, so a widened month is not squeezed into a week's axis.
    val (pts, shownRange) = resolveWindow(all[score.metric].orEmpty(), range, today)
    val firstWeekday = if (WeekStartPrefs.sundayFirst(context)) 1 else 2
    // The line as the core draws it (`TrendLongView.line`): days, weekly means from three months, monthly past two years.
    val line by produceState(CoreTrendWindow.Line("day", pts), pts, shownRange, firstWeekday) {
        value = withContext(Dispatchers.IO) { CoreTrendWindow.line(pts, shownRange.days, today.toString(), firstWeekday) }
    }
    val shown = line.points
    // Where the imported WHOOP scores end, when both sides show in this range (`ImportedHistoryEnd.line`).
    val importEnd = importEnds[score.seriesKey]?.takeIf { shown.size >= 2 && it > shown.first().day && it <= shown.last().day }
    val format: (Double) -> String = if (score == TrendScore.Effort) effortFormat else WHOLE_NUMBER
    val spokenFactor = if (score == TrendScore.Effort) effortDisplayFactor(UnitPrefs.effortScale(LocalContext.current)) else 1.0
    // Charge and Effort read the summary's own rows; Rest, which the summary does not carry, goes through the same
    // resolver over the same two spans (iOS `changeBadge`).
    // The whole Rest series: the span before the window lies outside it, so the windowed points could never answer.
    val restAll = all[TrendScore.Rest.metric].orEmpty()
    val restMove by produceState<CoreTrendWindow.Change?>(null, restAll, summaryDays) {
        value = withContext(Dispatchers.IO) { CoreTrendWindow.span(restAll, summaryDays, today.toString()) }
    }
    val change: Pair<Double, Boolean?>? = when (score) {
        TrendScore.Rest -> restMove?.relative?.let { rel -> rel to (if (abs(rel) < 0.02) null else rel > 0) }
        else -> summary?.rows?.firstOrNull { it.key == score.seriesKey }?.let { row ->
            row.change to when (row.verdict) {
                CoreTrendsChange.Verdict.Better -> true
                CoreTrendsChange.Verdict.Worse -> false
                else -> null
            }
        }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TrendScore.entries.forEach { s ->
                val on = s == score
                val tint = s.tint()
                Row(Modifier.heightIn(min = 34.dp)
                        .background(if (on) tint.copy(alpha = 0.18f) else Color.Transparent, RoundedCornerShape(percent = 50))
                        .clip(RoundedCornerShape(percent = 50))
                        .clickable(role = Role.Tab) { onScore(s) }
                        .semantics { selected = on }
                        .padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(8.dp).background(tint, CircleShape))
                    Spacer(Modifier.width(6.dp))
                    Text(stringResource(s.labelRes), style = Forge.type.subhead.copy(
                        fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium),
                         color = if (on) colors.text else colors.textSecondary, maxLines = 1)
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        if (pts.isNotEmpty()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(format(pts.map { it.value }.average()),
                     style = Forge.type.title1.copy(fontSize = 40.sp, fontWeight = FontWeight.SemiBold), color = colors.text)
                Spacer(Modifier.width(8.dp))
                Text(StudioText.t("average"), style = Forge.type.subhead, color = colors.textSecondary)
                Spacer(Modifier.weight(1f))
                change?.let { (rel, good) ->
                    val pct = abs(rel * 100).roundToInt()
                    val tone = when (good) { true -> colors.chargeInk; false -> colors.effort; null -> colors.textSecondary }
                    Row(Modifier.heightIn(min = 28.dp).background(tone.copy(alpha = 0.12f), RoundedCornerShape(percent = 50))
                            .padding(horizontal = 10.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(if (pct == 0) "=" else if (rel > 0) "↑" else "↓",
                             style = Forge.type.footnote.copy(fontWeight = FontWeight.Bold), color = tone)
                        Spacer(Modifier.width(4.dp))
                        Text(stringResource(R.string.forge_ed_pct, pct), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = tone)
                    }
                }
            }
            Spacer(Modifier.height(14.dp))
        }
        if (pts.isEmpty() && basis != null) {
            // Nothing stored for this score at all: say what is missing rather than draw an empty curve.
            Box(Modifier.fillMaxWidth().heightIn(min = 120.dp).background(colors.heroFill, RoundedCornerShape(ForgeMetrics.space3))
                    .padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
                Text(basis.items[score.seriesKey]?.emptyState ?: stringResource(R.string.forge_not_enough_days),
                     style = Forge.type.body, color = colors.textSecondary, textAlign = TextAlign.Center)
            }
        } else if (shown.size >= 2) {
            val values = pts.map { it.value }
            val lo = if (score == TrendScore.Effort) floor(values.min() / 5) * 5 else 0.0
            val hi = if (score == TrendScore.Effort) ceil(values.max() / 5) * 5 + (if (values.max() == values.min()) 5 else 0) else 100.0
            val first = shownRange.days?.let { today.minusDays(it - 1L) } ?: LocalDate.parse(pts.first().day)
            val span = (today.toEpochDay() - first.toEpochDay() + 1).toInt()
            Row(Modifier.fillMaxWidth().height(if (tall) 200.dp else 170.dp)) {
                Column(Modifier.widthIn(min = 32.dp).fillMaxHeight().clearAndSetSemantics { }, verticalArrangement = Arrangement.SpaceBetween) {
                    Text(format(hi), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
                    Text(format((hi + lo) / 2), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
                    Text(format(lo), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
                }
                LineChart(shown, span, lo, hi, values.average(), score.tint(), Modifier.weight(1f).fillMaxSize(), boundaryDay = importEnd,
                          title = stringResource(score.labelRes), figure = ChartFigure.Number(if (spokenFactor < 1) 1 else 0),
                          spoken = { it * spokenFactor })
            }
            val f = DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, SHORT_DATE_SKELETON), locale)
            Row(Modifier.fillMaxWidth().padding(start = 32.dp, top = ForgeMetrics.space1)) {
                Text(first.format(f), style = Forge.type.caption, color = colors.textTertiary)
                Spacer(Modifier.weight(1f))
                Text(today.format(f), style = Forge.type.caption, color = colors.textTertiary)
            }
            if (importEnd != null) ForgeImportedHistoryEndNote(LocalDate.parse(importEnd))
        } else {
            Box(Modifier.fillMaxWidth().heightIn(min = 120.dp).background(colors.heroFill, RoundedCornerShape(ForgeMetrics.space3)),
                contentAlignment = Alignment.Center) {
                Text(StudioText.t("Not enough data for this window."), style = Forge.type.body, color = colors.textSecondary)
            }
        }
        if (pts.isNotEmpty()) {
            val averages = when (line.granularity) {
                "week" -> StudioText.t("Weekly averages")
                "month" -> stringResource(R.string.forge_lv_monthly_averages)
                else -> null
            }
            val parts = listOfNotNull(if (shown.size >= 2) averages else null,
                                      basis?.items?.get(score.seriesKey)?.line)
            if (parts.isNotEmpty()) {
                Spacer(Modifier.height(ForgeMetrics.space2))
                Text(parts.joinToString(" · "), style = Forge.type.caption, color = colors.textTertiary)
            }
        }
        Spacer(Modifier.height(14.dp))
        val title = stringResource(score.labelRes)
        Row(Modifier.fillMaxWidth().clickable { onMore(score.metric) }.padding(vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text(StudioText.t("More about %@", title), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.accent)
            Spacer(Modifier.weight(1f))
            Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}

/**
 * iOS `otherMeasures`: every measure the summary reads beyond the scores and the heart, in one card: those that moved
 * with their before and after and how many readings stand behind the recent span, then the steady ones in one line.
 */
@Composable
private fun OtherMeasures(summary: CoreTrendsChange.Summary?, onOpen: (CoreTrendsChange.Row) -> Unit) {
    val colors = Forge.colors
    val others = summary?.rows.orEmpty().filter { it.key !in TRENDS_SHOWN_ABOVE && it.title.isNotEmpty() }
    if (others.isEmpty()) return
    val moved = others.filter { it.verdict != CoreTrendsChange.Verdict.Steady }
    val steady = others.filter { it.verdict == CoreTrendsChange.Verdict.Steady }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionHeader(StudioText.t("Other measures"))
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
            moved.forEachIndexed { i, row ->
                if (i > 0) HorizontalDivider(Modifier.padding(start = 60.dp), color = colors.divider)
                val tint = measureTint(row.key)
                val tone = when (row.verdict) {
                    CoreTrendsChange.Verdict.Better -> colors.chargeInk
                    CoreTrendsChange.Verdict.Worse -> colors.effort
                    else -> colors.textSecondary
                }
                val pct = abs(row.change * 100).roundToInt()
                Row(Modifier.fillMaxWidth().clickable { onOpen(row) }.padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(32.dp).background(tint.copy(alpha = 0.14f), CircleShape), contentAlignment = Alignment.Center) {
                        Icon(measureIcon(row.key), null, tint = tint, modifier = Modifier.size(17.dp))
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(row.title, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                             maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text(stringResource(R.string.forge_ch_from_to, row.before, row.now), style = Forge.type.subhead, color = colors.textSecondary, maxLines = 2)
                        if (row.readingsLine.isNotEmpty()) {
                            Text(row.readingsLine, style = Forge.type.caption, color = colors.textTertiary, maxLines = 2)
                        }
                    }
                    Spacer(Modifier.width(8.dp))
                    Row(Modifier.heightIn(min = 24.dp).background(tone.copy(alpha = 0.12f), RoundedCornerShape(percent = 50))
                            .padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(if (row.change > 0) "↑" else "↓", style = Forge.type.caption.copy(fontWeight = FontWeight.Bold), color = tone)
                        Spacer(Modifier.width(3.dp))
                        Text(stringResource(R.string.forge_ed_pct, pct), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = tone)
                    }
                    Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
                }
            }
            if (steady.isNotEmpty()) {
                if (moved.isNotEmpty()) HorizontalDivider(Modifier.padding(start = 16.dp), color = colors.divider)
                val names = android.icu.text.ListFormatter.getInstance(Locale.getDefault()).format(steady.map { it.title })
                Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.Top) {
                    Text("=", style = Forge.type.subhead.copy(fontWeight = FontWeight.Bold), color = colors.textTertiary)
                    Spacer(Modifier.width(10.dp))
                    Text(StudioText.t("Holding steady: %@", names), style = Forge.type.subhead, color = colors.textSecondary)
                }
            }
        }
    }
}

/** The measures the score card and the heart tiles already show (iOS `ForgeTrendsView.shownAbove`). */
private val TRENDS_SHOWN_ABOVE = setOf("recovery", "strain", "hrv", "rhr")

/** One row of the "More" card: a tinted symbol, a title, a line under it and a chevron (iOS `ForgeRow`). */
@Composable
private fun TrendsMoreRow(icon: ImageVector, tint: Color, title: String, subtitle: String, onClick: () -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically) {
        ForgeMenuIcon(icon, tint, MenuTileSize)
        Spacer(Modifier.width(ForgeMetrics.space3))
        Column(Modifier.weight(1f)) {
            Text(title, style = Forge.type.body, color = colors.text)
            Text(subtitle, style = Forge.type.footnote, color = colors.textSecondary)
        }
        Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary, modifier = Modifier.size(18.dp))
    }
}

/**
 * The points of the smallest window at or wider than [selected] that holds any, and that window (iOS
 * `HostedTrendData.resolve`); all history when none does, so a new wearer never sees an empty card.
 */
private fun resolveWindow(points: List<CoreRead.Point>, selected: TrendRange, today: LocalDate): Pair<List<CoreRead.Point>, TrendRange> {
    for (r in TrendRange.entries.drop(selected.ordinal)) {
        val window = inRange(points, r, today)
        if (window.isNotEmpty()) return window to r
    }
    return inRange(points, TrendRange.All, today) to TrendRange.All
}

/** The points inside [range] ending today; all of them for all history. */
private fun inRange(points: List<CoreRead.Point>, range: TrendRange, today: LocalDate): List<CoreRead.Point> {
    val days = range.days ?: return points.filter { it.day <= today.toString() }
    val start = today.minusDays(days - 1L).toString()
    return points.filter { it.day >= start && it.day <= today.toString() }
}

/** The week in review (`TrendsView.weeklyDigestNav`): the stepper, the rings, the digest's sentences. */
@Composable
private fun WeekReview(all: Map<CoreRead.Metric, List<CoreRead.Point>>, today: LocalDate, offset: Int, onStep: (Int) -> Unit,
                       jumpDay: String?, onJump: (String?) -> Unit, onJumpOffset: (Int) -> Unit,
                       onOpen: (ForgeScoreDayTarget) -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val factor = effortDisplayFactor(UnitPrefs.effortScale(context))
    val anchor = today.plusWeeks(offset.toLong()).toString()
    // The whole history goes through both, so they run for another week or other figures and not for every redraw.
    val digest = remember(all, anchor, factor) {
        fun map(m: CoreRead.Metric) = all[m].orEmpty().associate { it.day to it.value }
        WeeklyDigestEngine.build(mapOf(
            WeeklyMetric.CHARGE to map(CoreRead.Metric.Charge), WeeklyMetric.EFFORT to map(CoreRead.Metric.Effort),
            WeeklyMetric.REST to map(CoreRead.Metric.Rest), WeeklyMetric.RHR to map(CoreRead.Metric.RestingHr),
            WeeklyMetric.HRV to map(CoreRead.Metric.Hrv)), anchor, factor)
    }
    val earliest = remember(all, today) {
        all.values.flatten().minOfOrNull { it.day }?.let(LocalDate::parse) ?: today
    }
    val minOffset = -(java.time.temporal.ChronoUnit.WEEKS.between(earliest, today)).toInt()
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        SectionHeader(StudioText.t("Week by week"))
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { onStep(maxOf(minOffset, offset - 1)) }, enabled = offset > minOffset) {
                Icon(Icons.Rounded.ChevronLeft, stringResource(R.string.forge_tr_prev_week),
                     tint = if (offset > minOffset) colors.accent else colors.textTertiary)
            }
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(when (offset) {
                    0 -> stringResource(R.string.forge_tr_this_week)
                    -1 -> stringResource(R.string.forge_tr_last_week)
                    else -> stringResource(R.string.forge_tr_weeks_ago, -offset)
                }, style = Forge.type.headline, color = Forge.sceneInk.text)
                val daysLine = joinDot(weekRange(digest.weekStart, digest.weekEnd),
                                       stringResource(R.string.forge_tr_days_of_7, digest.daysWithData))
                Text(daysLine,
                     style = Forge.type.subhead, color = Forge.sceneInk.secondary, maxLines = 2)
            }
            IconButton(onClick = { onStep(minOf(0, offset + 1)) }, enabled = offset < 0) {
                Icon(Icons.Rounded.ChevronRight, stringResource(R.string.forge_tr_next_week),
                     tint = if (offset < 0) colors.accent else colors.textTertiary)
            }
        }
        JumpRow(earliest, today, jumpDay, onJump = { day ->
            onJump(day)
            if (day != null) {
                val firstWeekday = if (WeekStartPrefs.sundayFirst(context)) 1 else 2
                scope.launch {
                    onJumpOffset(withContext(Dispatchers.IO) {
                        CoreTrendWindow.jump(day, today.toString(), earliest.toString(), firstWeekday).offset
                    })
                }
            }
        })
        jumpDay?.let { day -> DayCard(all, day) { onOpen(ForgeScoreDayTarget(it, day)) } }
        if (digest.isEmpty) {
            ForgeCard(Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.forge_tr_no_readings), style = Forge.type.headline, color = colors.text)
                Text(stringResource(R.string.forge_tr_no_readings_note), style = Forge.type.subhead, color = colors.textSecondary)
            }
            return@Column
        }
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.heroRadius, contentPadding = 0.dp) {
            // Today's ring layout, as iOS's `DigestOrganicRingRow` sizes them with `LiquidHeroRingLayout`.
            BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = HeroRingLayout.horizontalPadding,
                                                               vertical = ForgeMetrics.space4)) {
                val diameter = HeroRingLayout.diameter(maxWidth)
                Row(Modifier.fillMaxWidth()) {
                    val charge = digest.summary(WeeklyMetric.CHARGE)
                    WeekRing(R.string.forge_charge, charge,
                             charge?.thisWeek?.takeIf { it.n > 0 }?.mean?.let { colors.chargeRing(it) } ?: colors.charge,
                             OrganicMetric.Charge, diameter, colors.charge, Modifier.weight(1f))
                    WeekRing(R.string.forge_effort, digest.summary(WeeklyMetric.EFFORT), colors.effort, OrganicMetric.Effort,
                             diameter, colors.effort, Modifier.weight(1f), rememberEffortFormat())
                    WeekRing(R.string.forge_rest, digest.summary(WeeklyMetric.REST), colors.rest, OrganicMetric.Rest,
                             diameter, colors.rest, Modifier.weight(1f))
                }
            }
        }
        // iOS `TrendsWeekByDay`: how the week got to its means, one row of seven bars each for the three scores.
        WeekByDay(all, digest.weekStart)
        // "Share recap": iOS shares the card as an image; Android hands the same recap to the share sheet as text.
        val title = when (offset) {
            0 -> stringResource(R.string.forge_tr_this_week)
            -1 -> stringResource(R.string.forge_tr_last_week)
            else -> stringResource(R.string.forge_tr_weeks_ago, -offset)
        }
        val labels = listOf(stringResource(R.string.forge_charge) to WeeklyMetric.CHARGE,
                            stringResource(R.string.forge_effort) to WeeklyMetric.EFFORT,
                            stringResource(R.string.forge_rest) to WeeklyMetric.REST)
        val chooser = stringResource(R.string.forge_tr_share_recap)
        // A plain accent link, as iOS draws "Share recap" under the week.
        Row(Modifier.clip(RoundedCornerShape(8.dp)).clickable {
            val text = buildString {
                appendLine("NOOP · $title (${weekRange(digest.weekStart, digest.weekEnd)})")
                labels.forEach { (label, metric) ->
                    digest.summary(metric)?.thisWeek?.takeIf { it.n > 0 }?.let { appendLine("$label: ${it.mean.roundToInt()}") }
                }
            }.trim()
            val send = android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain")
                .putExtra(android.content.Intent.EXTRA_TEXT, text)
            context.startActivity(android.content.Intent.createChooser(send, chooser))
        }.padding(horizontal = 4.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.IosShare, null, tint = colors.accent, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(chooser, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.accent)
        }
    }
}

/**
 * "Jump to date" (iOS `jumpRow`): any day from the first one held to today. The week above moves to the week that
 * holds it (`TrendLongView.weekOffset`) and the day shows as its own card; "Today" goes back.
 */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun JumpRow(earliest: LocalDate, today: LocalDate, jumpDay: String?, onJump: (String?) -> Unit) {
    val colors = Forge.colors
    var open by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.clip(RoundedCornerShape(8.dp)).clickable { open = true }.padding(horizontal = 4.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.EventAvailable, null, tint = colors.accent, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(stringResource(R.string.forge_lv_jump), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.accent)
        }
        Spacer(Modifier.weight(1f))
        if (jumpDay != null) {
            androidx.compose.material3.TextButton(onClick = { onJump(null) }) {
                Text(stringResource(R.string.forge_lv_today), color = colors.accent)
            }
        }
    }
    if (!open) return
    val zone = java.time.ZoneOffset.UTC
    val first = earliest.atStartOfDay(zone).toInstant().toEpochMilli()
    val last = today.atStartOfDay(zone).toInstant().toEpochMilli()
    val state = androidx.compose.material3.rememberDatePickerState(
        initialSelectedDateMillis = (jumpDay?.let(LocalDate::parse) ?: today).atStartOfDay(zone).toInstant().toEpochMilli(),
        selectableDates = object : androidx.compose.material3.SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis in first..last
        },
    )
    androidx.compose.material3.DatePickerDialog(
        onDismissRequest = { open = false },
        confirmButton = {
            androidx.compose.material3.TextButton(onClick = {
                open = false
                state.selectedDateMillis?.let { ms ->
                    onJump(java.time.Instant.ofEpochMilli(ms).atZone(zone).toLocalDate().toString())
                }
            }) { Text(stringResource(R.string.forge_library_ok)) }
        },
        dismissButton = {
            androidx.compose.material3.TextButton(onClick = { open = false }) { Text(stringResource(R.string.forge_th_cancel)) }
        },
    ) { androidx.compose.material3.DatePicker(state) }
}

/** The picked day as it was stored (iOS `dayCard`): its three scores, the night and the two heart signals. */
@Composable
private fun DayCard(all: Map<CoreRead.Metric, List<CoreRead.Point>>, key: String,
                    onOpen: (com.noop.core.CoreScoreDay.Kind) -> Unit) {
    val colors = Forge.colors
    val locale = Locale.getDefault()
    val effortFormat = rememberEffortFormat()
    fun value(m: CoreRead.Metric) = all[m].orEmpty().firstOrNull { it.day == key }?.value
    val sleep = value(CoreRead.Metric.SleepMinutes)?.takeIf { it > 0 }?.roundToInt()
    val figures = listOf(
        stringResource(R.string.forge_charge) to value(CoreRead.Metric.Charge)?.roundToInt()?.toString(),
        stringResource(R.string.forge_effort) to value(CoreRead.Metric.Effort)?.let(effortFormat),
        stringResource(R.string.forge_rest) to value(CoreRead.Metric.Rest)?.roundToInt()?.toString(),
        stringResource(R.string.forge_lv_sleep) to sleep?.let { "${it / 60}:${"%02d".format(it % 60)} h" },
        StudioText.t("HRV") to value(CoreRead.Metric.Hrv)?.roundToInt()?.let { "$it ${stringResource(R.string.forge_unit_ms)}" },
        StudioText.t("Resting heart rate") to value(CoreRead.Metric.RestingHr)?.roundToInt()?.let { "$it ${stringResource(R.string.forge_unit_bpm)}" },
    )
    val date = LocalDate.parse(key)
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(date.format(DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, JUMP_DAY_SKELETON), locale)),
             style = Forge.type.headline, color = colors.text)
        Spacer(Modifier.height(ForgeMetrics.space3))
        if (figures.all { it.second == null }) {
            Text(stringResource(R.string.forge_lv_nothing_recorded), style = Forge.type.body, color = colors.textSecondary)
            return@ForgeCard
        }
        // The scores and the night open their page on that day.
        val pages = listOf(com.noop.core.CoreScoreDay.Kind.Charge, com.noop.core.CoreScoreDay.Kind.Effort,
                           com.noop.core.CoreScoreDay.Kind.Rest, com.noop.core.CoreScoreDay.Kind.Rest, null, null)
        figures.zip(pages).chunked(3).forEach { row ->
            Row(Modifier.fillMaxWidth().padding(bottom = ForgeMetrics.space3)) {
                row.forEach { (figure, page) ->
                    val (label, v) = figure
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}
                               .then(if (page == null) Modifier else Modifier.clickable(role = Role.Button) { onOpen(page) })) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(v ?: "–", style = Forge.type.headline, color = colors.text, maxLines = 1)
                            if (page != null) Icon(Icons.Rounded.ChevronRight, null, tint = colors.textTertiary,
                                                   modifier = Modifier.size(16.dp))
                        }
                        Text(label, style = Forge.type.caption, color = colors.textSecondary, maxLines = 2)
                    }
                }
            }
        }
    }
}

/**
 * The week day by day (iOS `TrendsWeekByDay`): seven bars from the week's first day for Charge, Effort and Rest. A
 * day without a score is a small mark on the baseline, never a zero bar.
 */
@Composable
private fun WeekByDay(all: Map<CoreRead.Metric, List<CoreRead.Point>>, weekStart: String) {
    val context = LocalContext.current
    val colors = Forge.colors
    val locale = Locale.getDefault()
    val start = runCatching { LocalDate.parse(weekStart) }.getOrNull() ?: return
    val keys = (0..6).map { start.plusDays(it.toLong()) }
    val factor = effortDisplayFactor(UnitPrefs.effortScale(context))
    val effortMax = 100.0 * factor
    fun row(m: CoreRead.Metric) = all[m].orEmpty().associate { it.day to it.value }.let { by -> keys.map { by[it.toString()] } }
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(StudioText.t("By day"), style = Forge.type.headline, color = colors.text)
        Spacer(Modifier.height(ForgeMetrics.space3))
        listOf(
            Triple(stringResource(R.string.forge_charge), colors.charge, row(CoreRead.Metric.Charge) to 100.0),
            Triple(stringResource(R.string.forge_effort), colors.effort, row(CoreRead.Metric.Effort).map { v -> v?.let { it * factor } } to effortMax),
            Triple(stringResource(R.string.forge_rest), colors.rest, row(CoreRead.Metric.Rest) to 100.0),
        ).forEach { (name, tint, data) ->
            val (values, max) = data
            Row(Modifier.fillMaxWidth().padding(bottom = ForgeMetrics.space3).semantics(mergeDescendants = true) {
                    contentDescription = name + ": " + values.joinToString(", ") { it?.roundToInt()?.toString() ?: "–" }
                }, verticalAlignment = Alignment.Bottom) {
                Text(name, style = Forge.type.caption, color = colors.textSecondary, maxLines = 1,
                     modifier = Modifier.width(58.dp))
                Spacer(Modifier.width(ForgeMetrics.space2))
                Row(Modifier.weight(1f).height(34.dp), horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.Bottom) {
                    values.forEach { v ->
                        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.BottomCenter) {
                            if (v != null) {
                                val fraction = (v / max).coerceIn(0.04, 1.0).toFloat()
                                Box(Modifier.fillMaxWidth().fillMaxHeight(fraction)
                                        .background(tint.copy(alpha = 0.85f), RoundedCornerShape(3.dp)))
                            } else {
                                Box(Modifier.fillMaxWidth().height(3.dp).background(colors.divider, RoundedCornerShape(50)))
                            }
                        }
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth()) {
            Spacer(Modifier.width(58.dp + ForgeMetrics.space2))
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                keys.forEach { d ->
                    Text(d.dayOfWeek.getDisplayName(java.time.format.TextStyle.NARROW, locale),
                         style = Forge.type.caption, color = colors.textTertiary, textAlign = TextAlign.Center,
                         modifier = Modifier.weight(1f))
                }
            }
        }
    }
}

private fun joinDot(a: String, b: String) = "$a · $b"
private fun withUnit(value: String, unit: String) = if (unit.isEmpty()) value else "$value $unit"
private fun signedValue(d: Double, format: (Double) -> String) = (if (d >= 0) "+" else "−") + format(kotlin.math.abs(d))

/** The week-over-week chip: an arrow and the change; below one percent "<1%", as the digest card says it. */
private fun weekChip(pct: Double): String {
    val arrow = if (pct >= 0) "↗" else "↘"
    val size = if (kotlin.math.abs(pct) < 1) "<1%" else "${if (pct >= 0) "+" else "−"}${kotlin.math.abs(pct).roundToInt()}%"
    return "$arrow $size"
}

private fun weekRange(start: String, end: String): String {
    val locale = Locale.getDefault()
    val f = DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, SHORT_DATE_SKELETON), locale)
    return "${LocalDate.parse(start).format(f)}–${LocalDate.parse(end).format(f)}"
}

/** One week mean as Today's organic ring, its label above and its week-over-week change as a chip below. */
@Composable
private fun WeekRing(labelRes: Int, s: WeeklyMetricSummary?, tint: Color, metric: OrganicMetric, diameter: Dp,
                     labelTint: Color, modifier: Modifier = Modifier, format: (Double) -> String = WHOLE_NUMBER) {
    val colors = Forge.colors
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        // The label keeps its domain's colour; only the ring follows the value (`DigestOrganicRingRow.cell`).
        Text(stringResource(labelRes), style = Forge.type.overline, color = labelTint, maxLines = 1)
        Box(Modifier.fillMaxWidth().height(diameter), contentAlignment = Alignment.Center) {
            OrganicRing(s?.thisWeek?.takeIf { it.n > 0 }?.mean, tint, diameter, metric, Modifier.requiredSize(diameter), format)
        }
        val pct = s?.weekOverWeek?.pctChange
        if (s != null && pct != null && s.weekOverWeek.current.n > 0 && s.weekOverWeek.previous.n > 0) {
            val chip = when {
                s.isRoughComparison || s.wowGoodness == 0 -> colors.textTertiary
                s.wowGoodness > 0 -> colors.recoveryStops.last().second
                else -> colors.recoveryStops.first().second
            }
            Text(weekChip(pct), style = Forge.type.captionNumber,
                 color = chip, maxLines = 1,
                 modifier = Modifier.background(chip.copy(alpha = 0.14f), RoundedCornerShape(percent = 50))
                     .padding(horizontal = 8.dp, vertical = 2.dp))
        } else Text(" ", style = Forge.type.captionNumber)
    }
}

/** The range pills (iOS `ForgeTrendsView.rangePicker`): one capsule, the chosen range filled in the accent. */
@Composable
private fun RangeBar(range: TrendRange, twoYears: Boolean, onPick: (TrendRange) -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().background(colors.surface.copy(alpha = 0.72f), RoundedCornerShape(percent = 50)).padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        TrendRange.entries.filter { it != TrendRange.TwoYears || twoYears }.forEach { r ->
            val selected = r == range
            Box(Modifier.weight(1f).heightIn(min = 34.dp)
                    .background(if (selected) colors.accent else Color.Transparent, RoundedCornerShape(percent = 50))
                    .clip(RoundedCornerShape(percent = 50))
                    .clickable(role = Role.Tab) { onPick(r) }
                    .semantics { this.selected = selected },
                contentAlignment = Alignment.Center) {
                Text(rangeShort(r), style = Forge.type.footnote.copy(fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold),
                     color = if (selected) colors.onAccent else colors.textSecondary, maxLines = 1)
            }
        }
    }
}

/** The pill's word for a range, as iOS's `rangeShort`. */
@Composable
private fun rangeShort(r: TrendRange): String = when (r) {
    TrendRange.Week -> StudioText.t("Week")
    TrendRange.Month -> StudioText.t("Month")
    TrendRange.Quarter -> StudioText.t("3 mo.")
    TrendRange.Half -> StudioText.t("6 mo.")
    TrendRange.Year -> StudioText.t("Year")
    TrendRange.TwoYears -> stringResource(R.string.forge_lv_2y_short)
    TrendRange.All -> StudioText.t("All")
}

/**
 * One metric over the range as iOS's `ChartCard`: the title and the trailing caption, the window's average on the right
 * (`trailing: avg`), the line with its mean, the axis dates, and the trend chip (the recent half against the earlier
 * half). A score passes [fixedRange] to keep its whole scale, as the Charge chart's `valueRange: 0...106` does.
 */
@Composable
private fun RangeCard(title: String, subtitle: String, unit: String, points: List<CoreRead.Point>, range: TrendRange,
                      today: LocalDate, tint: Color, higherIsBetter: Boolean?, tall: Boolean,
                      format: (Double) -> String = WHOLE_NUMBER, fixedRange: ClosedFloatingPointRange<Double>? = null,
                      basis: CoreDataBasis.Line? = null, loading: Boolean = false) {
    val colors = Forge.colors
    val locale = Locale.getDefault()
    // `TrendsView.periodChange` through the core (`TrendWindow.halves`): the later half of the shown readings against
    // the earlier half, split by date with the coverage rule, so a half holding almost nothing shows no chip.
    val move by produceState<CoreTrendWindow.Change?>(null, points) {
        value = withContext(Dispatchers.IO) { CoreTrendWindow.halves(points) }
    }
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f)) {
                Text(title, style = Forge.type.overline, color = colors.textSecondary, maxLines = 1,
                     overflow = TextOverflow.Ellipsis)
                Text(subtitle, style = Forge.type.subhead, color = colors.textSecondary)
            }
            if (points.isNotEmpty()) {
                // The figure is the window's average, as iOS says in words beside it.
                Column(horizontalAlignment = Alignment.End) {
                    Text(withUnit(format(points.map { it.value }.average()), unit), style = Forge.type.title2, color = colors.text)
                    Text(stringResource(R.string.forge_hr_avg), style = Forge.type.caption, color = colors.textSecondary)
                }
            }
        }
        if (loading) {
            ForgeLinesLoading(modifier = Modifier.padding(top = ForgeMetrics.space2))
            return@ForgeCard
        }
        if (points.size < 2) {
            Spacer(Modifier.height(ForgeMetrics.space2))
            // Nothing stored at all says what is missing and when it fills (iOS `DataBasisWording.emptyState`).
            Text(if (points.isEmpty() && basis != null) basis.emptyState else stringResource(R.string.forge_not_enough_days),
                 style = Forge.type.body, color = colors.textTertiary)
            if (points.isNotEmpty()) basis?.line?.let {
                Text(it, style = Forge.type.caption, color = colors.textTertiary)
            }
            return@ForgeCard
        }
        Spacer(Modifier.height(ForgeMetrics.space4))
        val values = points.map { it.value }
        val lo = fixedRange?.start ?: (floor(values.min() / 5) * 5)
        val hi = fixedRange?.endInclusive ?: (ceil(values.max() / 5) * 5 + if (values.max() == values.min()) 5 else 0)
        val first = range.days?.let { today.minusDays(it - 1L) } ?: LocalDate.parse(points.first().day)
        val span = (today.toEpochDay() - first.toEpochDay() + 1).toInt()
        Row(Modifier.fillMaxWidth().height(if (tall) 200.dp else 150.dp)) {
            // As wide as its longest label, at least 32 dp: a fixed 32 dp broke five-digit steps ("1094" over "0").
            Column(Modifier.widthIn(min = 32.dp).fillMaxHeight().clearAndSetSemantics { }, verticalArrangement = Arrangement.SpaceBetween) {
                Text(format(hi), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
                Text(format((hi + lo) / 2), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
                Text(format(lo), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
            }
            LineChart(points, span, lo, hi, values.average(), tint, Modifier.weight(1f).fillMaxSize(), title = title,
                      figure = ChartFigure.Number(if (values.max() - values.min() < 10) 1 else 0, unit))
        }
        val f = DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, SHORT_DATE_SKELETON), locale)
        Row(Modifier.fillMaxWidth().padding(start = 32.dp, top = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
            Text(first.format(f), style = Forge.type.caption, color = colors.textTertiary)
            Spacer(Modifier.weight(1f))
            Text(today.format(f), style = Forge.type.caption, color = colors.textTertiary)
        }
        // How much data stands behind the line (iOS: "Weekly averages · 42 nights behind this").
        basis?.line?.let {
            Text(it, style = Forge.type.caption, color = colors.textTertiary, modifier = Modifier.padding(start = 32.dp))
        }
        move?.absolute?.takeIf { kotlin.math.abs(it) > 0.0001 }?.let { d ->
            val chip = when {
                higherIsBetter == null -> colors.textTertiary
                (d > 0) == higherIsBetter -> colors.recoveryStops.last().second
                else -> colors.recoveryStops.first().second
            }
            Spacer(Modifier.height(ForgeMetrics.space2))
            Text(stringResource(R.string.forge_tr_trend).uppercase(), style = Forge.type.footnote, color = colors.textTertiary)
            Text(signedValue(d, format), style = Forge.type.captionNumber, color = chip,
                 modifier = Modifier.background(chip.copy(alpha = 0.14f), RoundedCornerShape(percent = 50))
                     .padding(horizontal = 8.dp, vertical = 2.dp))
        }
    }
}

@Composable
private fun WindowPicker(days: Int, onPick: (Int) -> Unit) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().background(colors.heroFill, RoundedCornerShape(percent = 50)).padding(4.dp)) {
        windows.forEach { (d, label) ->
            val selected = d == days
            Box(
                Modifier.weight(1f).height(ForgeMetrics.minHitTarget - 4.dp)
                    .background(if (selected) colors.surfaceTop else Color.Transparent, RoundedCornerShape(percent = 50))
                    .clickable(role = Role.Tab) { onPick(d) },
                contentAlignment = Alignment.Center,
            ) {
                Text(stringResource(label), style = Forge.type.headline,
                     color = if (selected) colors.text else colors.textSecondary, maxLines = 1)
            }
        }
    }
}

/** The colour a change is drawn in: good, bad, or neutral when neither direction is better. */
@Composable
private fun changeColor(change: Int, higherIsBetter: Boolean?): Color = when {
    higherIsBetter == null || change == 0 -> Forge.colors.textSecondary
    (change > 0) == higherIsBetter -> Forge.colors.recoveryStops.last().second
    else -> Forge.colors.recoveryStops.first().second
}

private fun signed(change: Int) = if (change > 0) "+$change%" else "$change%"

@Composable
private fun TrendCard(titleRes: Int, unit: String, current: List<CoreRead.Point>, average: Double?, change: Int?, days: Int,
                      tint: Color, higherIsBetter: Boolean, tall: Boolean, hours: Boolean = false, loading: Boolean = false) {
    // A duration in minutes reads as hours and minutes ("6:53 h"), as its Today tile shows it.
    val hoursUnit = stringResource(R.string.forge_goals_u_h)
    val axis: (Double) -> String = { v -> if (hours) TodayTimeline.hoursMinutes(v) else v.roundToInt().toString() }
    val colors = Forge.colors
    val locale = Locale.getDefault()
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(titleRes), style = Forge.type.overline, color = colors.textSecondary,
             maxLines = 1, overflow = TextOverflow.Ellipsis)
        Spacer(Modifier.height(ForgeMetrics.space1))
        val avg = average
        if (loading) {
            ForgeLinesLoading(modifier = Modifier.padding(vertical = ForgeMetrics.space2))
            return@ForgeCard
        }
        if (avg == null || current.size < 2) {
            Text(stringResource(R.string.forge_not_enough_days), style = Forge.type.body, color = colors.textTertiary)
            return@ForgeCard
        }
        val avgText = if (hours) stringResource(R.string.forge_pair_words, TodayTimeline.hoursMinutes(avg), hoursUnit)
                      else stringResource(R.string.forge_value_unit, avg.roundToInt(), unit)
        Text(stringResource(R.string.forge_average_value, avgText), style = Forge.type.title2,
             color = colors.text, maxLines = 1)
        change?.let {
            Text(stringResource(R.string.forge_vs_previous, signed(it), days), style = Forge.type.caption,
                 color = changeColor(it, higherIsBetter), maxLines = 1)
        }
        Spacer(Modifier.height(ForgeMetrics.space4))
        val values = current.map { it.value }
        val lo = floor(values.min() / 5) * 5
        val hi = ceil(values.max() / 5) * 5 + if (values.max() == values.min()) 5 else 0
        Row(Modifier.fillMaxWidth().height(if (tall) 200.dp else 150.dp)) {
            // As wide as its longest label, at least 32 dp: a fixed 32 dp broke five-digit steps ("1094" over "0").
            Column(Modifier.widthIn(min = 32.dp).fillMaxHeight().clearAndSetSemantics { }, verticalArrangement = Arrangement.SpaceBetween) {
                Text(axis(hi), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
                Text(axis((hi + lo) / 2), style = Forge.type.caption, color = colors.textTertiary,
                     maxLines = 1, softWrap = false)
                Text(axis(lo), style = Forge.type.caption, color = colors.textTertiary, maxLines = 1, softWrap = false)
            }
            LineChart(current, days, lo, hi, avg, tint, Modifier.weight(1f).fillMaxSize(), title = stringResource(titleRes),
                      figure = if (hours) ChartFigure.Duration else ChartFigure.Number(if (hi - lo < 10) 1 else 0, unit))
        }
        val f = DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(locale, SHORT_DATE_SKELETON), locale)
        Row(Modifier.fillMaxWidth().padding(start = 32.dp, top = ForgeMetrics.space1)) {
            Text(LocalDate.now().minusDays(days - 1L).format(f), style = Forge.type.caption, color = colors.textTertiary)
            Spacer(Modifier.weight(1f))
            Text(LocalDate.now().format(f), style = Forge.type.caption, color = colors.textTertiary)
        }
    }
}

@Composable
internal fun LineChart(points: List<CoreRead.Point>, days: Int, lo: Double, hi: Double, average: Double?, tint: Color,
                      modifier: Modifier, title: String? = null, figure: ChartFigure = ChartFigure.Number(),
                      spoken: (Double) -> Double = { it }, boundaryDay: String? = null) {
    val colors = Forge.colors
    val first = LocalDate.now().minusDays(days - 1L)
    // Without a title the card around it already says the figures (a Today tile), and the line stays quiet.
    val said = if (title == null) Modifier else Modifier.spokenChart(title, points.map { spoken(it.value) }, figure)
    Canvas(modifier.then(said)) {
        fun x(p: CoreRead.Point): Float {
            val i = LocalDate.parse(p.day).toEpochDay() - first.toEpochDay()
            return if (days <= 1) size.width / 2 else i.toFloat() / (days - 1) * size.width
        }
        fun y(v: Double): Float = size.height - ((v - lo) / (hi - lo)).toFloat() * size.height
        listOf(lo, (lo + hi) / 2, hi).forEach { v ->
            drawLine(colors.divider.copy(alpha = 0.35f), Offset(0f, y(v)), Offset(size.width, y(v)), strokeWidth = 1f)
        }
        // A caller with nothing to draw there passes none: a dashed rule is a CLAIM about the wearer's
        // usual, and a card that already states that usual in words must not re-derive it from the
        // plotted points and risk the picture and the sentence disagreeing.
        average?.let {
            drawLine(tint.copy(alpha = 0.6f), Offset(0f, y(it)), Offset(size.width, y(it)), strokeWidth = 2f,
                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 8f)))
        }
        // The day the series changes its origin at; the caller labels it below the chart.
        if (boundaryDay != null && days > 1) {
            val bx = (LocalDate.parse(boundaryDay).toEpochDay() - first.toEpochDay()).toFloat() / (days - 1) * size.width
            drawLine(colors.textSecondary, Offset(bx, 0f), Offset(bx, size.height), strokeWidth = 1.dp.toPx(),
                     pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 3.dp.toPx())))
        }
        val line = Path()
        points.forEachIndexed { i, p -> if (i == 0) line.moveTo(x(p), y(p.value)) else line.lineTo(x(p), y(p.value)) }
        val fill = Path().apply {
            addPath(line)
            lineTo(x(points.last()), size.height)
            lineTo(x(points.first()), size.height)
            close()
        }
        drawPath(fill, Brush.verticalGradient(listOf(tint.copy(alpha = 0.28f), tint.copy(alpha = 0f))))
        drawPath(line, tint, style = Stroke(width = 5f, cap = StrokeCap.Round))
        if (days <= 30) points.forEach { drawCircle(tint, radius = 6f, center = Offset(x(it), y(it.value))) }
        val lastPoint = points.last()
        drawCircle(colors.surface, radius = 9f, center = Offset(x(lastPoint), y(lastPoint.value)))
        drawCircle(tint, radius = 6f, center = Offset(x(lastPoint), y(lastPoint.value)))
    }
}

/**
 * One metric's trend on its own page, opened from a key-metric tile on Today (iOS opens the metric's detail from the
 * same tile): the window picker and the metric's trend card over the last six months, from the shared core.
 */
@Composable
internal fun ForgeMetricTrendPage(metric: CoreRead.Metric, titleRes: Int, unit: String, tint: Color, higherIsBetter: Boolean,
                                  onAskCoach: ((title: String, summary: String) -> Unit)? = null, onBack: () -> Unit) {
    val hours = metric == CoreRead.Metric.SleepMinutes
    val context = LocalContext.current
    var days by rememberSaveable { mutableIntStateOf(30) }
    var points by remember { mutableStateOf<List<CoreRead.Point>?>(null) }
    LaunchedEffect(metric) {
        points = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val today = LocalDate.now()
            CoreRead.series(metric, today.minusDays(179).toString(), today.toString())
        }
    }
    val today = LocalDate.now()
    val all = points.orEmpty()
    val current = remember(all, days) { lastDays(all, days, today) }
    val average = current.map { it.value }.average().takeIf { current.isNotEmpty() }
    // Both judged in the core: the shown days against the days before (`WhatChanged.change`, with the coverage rule
    // of decision 2026-11-15) and the verdict word (`MetricDetailTrend.rangeVerdict`, as the Health detail reads it).
    val change by produceState<Int?>(null, all, days) {
        value = withContext(Dispatchers.IO) { wholePercent(CoreTrendWindow.span(all, days, today.toString())?.relative) }
    }
    val verdict by produceState<String?>(null, current) {
        value = current.lastOrNull()?.let { latest ->
            withContext(Dispatchers.IO) { CoreForgeDisplay.rangeVerdict(latest.value, current.map { it.value }) }
        }
    }
    SettingsColumn {
        PageTitle(stringResource(titleRes), onBack)
        WindowPicker(days) { days = it }
        TrendCard(titleRes, unit, current, average, change, days, tint, higherIsBetter, tall = true, hours = hours,
                  loading = points == null)
        // The verdict in a word, as iOS's metric detail says it: where the latest value sits against the person's own
        // spread over the shown window (needs a week of readings).
        verdict?.let { v ->
            val inRange = v == "in"
            val word = when (v) {
                "above" -> R.string.forge_range_above
                "below" -> R.string.forge_range_below
                else -> R.string.forge_h_badge_in_range
            }
            val colors = Forge.colors
            Text(stringResource(word), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                 modifier = Modifier.background((if (inRange) colors.charge else colors.effort).copy(alpha = 0.28f), CircleShape)
                     .padding(horizontal = 12.dp, vertical = 5.dp))
        }
        // "Ask coach" (`TodayView`'s card context): what the page shows, as the line the coach reads.
        val title = stringResource(titleRes)
        val latest = current.lastOrNull()
        if (onAskCoach != null && latest != null) {
            val summary = "$title: ${latest.value.roundToInt()} $unit (${latest.day})." +
                (average?.let { " ${days}d average: ${it.roundToInt()} $unit." } ?: "") +
                (change?.let { " Change against the ${days} days before: $it %." } ?: "")
            androidx.compose.material3.TextButton(onClick = { onAskCoach(title, summary) }) {
                Text(stringResource(R.string.forge_ask_coach), style = Forge.type.headline, color = tint)
            }
        }
    }
}

/** A Trends card hosted on Today (Today's "Added cards"): the metric over the trailing 30 days from the core. */
@Composable
internal fun ForgeHostedTrend(metric: CoreRead.Metric) {
    val context = LocalContext.current
    var points by remember(metric) { mutableStateOf<List<CoreRead.Point>?>(null) }
    LaunchedEffect(metric) {
        points = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreRead.series(metric, LocalDate.now().minusDays(29).toString(), LocalDate.now().toString())
        }
    }
    val colors = Forge.colors
    val (title, unit, tint, better) = when (metric) {
        CoreRead.Metric.Hrv -> listOf(stringResource(R.string.forge_tr_hrv), stringResource(R.string.forge_unit_ms), colors.accent, true)
        CoreRead.Metric.RestingHr -> listOf(stringResource(R.string.forge_tr_rhr), stringResource(R.string.forge_unit_bpm), colors.heart, false)
        else -> listOf(stringResource(R.string.forge_effort), "", colors.effort, null)
    }
    RangeCard(title as String, stringResource(R.string.forge_tr_trailing_days, 30), unit as String, points.orEmpty(), TrendRange.Month,
              LocalDate.now(), tint as Color, better as Boolean?, tall = false, loading = points == null)
}

/** How much stored data stands behind a measure (`basis.lines`, the iPhone's `DataBasisWording`). */
internal object CoreDataBasis {
    data class Item(val id: String, val key: String, val dayKeys: List<String> = emptyList(), val windowDays: Int? = null,
                    val weeks: Int? = null, val readings: Int? = null)
    data class Line(val line: String?, val emptyLine: String, val emptyState: String, val nothingRecent: String?)
    data class Lines(val items: Map<String, Line>, val heart: String?)

    /** The wearer's week start as the core counts weeks: 1 Sunday, 2 Monday. */
    fun firstWeekday(context: android.content.Context): Int =
        if (com.noop.ui.NoopPrefs.of(context).getString("training.weekStartsOn", null) == "sunday") 1 else 2

    fun lines(context: android.content.Context, today: LocalDate, items: List<Item>): Lines? {
        val args = org.json.JSONObject().put("today", today.toString()).put("firstWeekday", firstWeekday(context))
            .put("items", org.json.JSONArray(items.map { i ->
                org.json.JSONObject().put("id", i.id).put("key", i.key).put("dayKeys", org.json.JSONArray(i.dayKeys)).apply {
                    i.windowDays?.let { put("windowDays", it) }
                    i.weeks?.let { put("weeks", it) }
                    i.readings?.let { put("readings", it) }
                }
            }))
        val o = com.noop.core.SwiftCore.call("basis.lines", args.toString())
            ?.let { runCatching { org.json.JSONObject(it) }.getOrNull() } ?: return null
        fun org.json.JSONObject.s(k: String) = if (!has(k) || isNull(k)) null else optString(k)
        val raw = o.optJSONObject("items") ?: return null
        val map = raw.keys().asSequence().associateWith { k ->
            val l = raw.getJSONObject(k)
            Line(l.s("line"), l.optString("emptyLine"), l.optString("emptyState"), l.s("nothingRecent"))
        }
        return Lines(map, o.s("heart"))
    }
}

/** The worn view of the Trends calendar from the core (`trends.wearCalendar`), words included. */
internal object CoreWearCalendar {
    /** How strongly a worn but quiet day is filled (iOS `ForgeWearStrip.wornOpacity`). */
    const val WORN_ALPHA = 0.38f

    data class Calendar(val states: String, val firstDay: LocalDate?, val title: String, val caption: String,
                        val summary: String, val chargeLabel: String, val wornLabel: String, val viewLabel: String,
                        val legendNotWorn: String, val legendWorn: String, val legendActive: String) {
        /** 'n', 'w' or 'a' for a day in the calendar, null before its first day or after its last. */
        fun state(day: LocalDate): Char? {
            val first = firstDay ?: return null
            val i = (day.toEpochDay() - first.toEpochDay()).toInt()
            return states.getOrNull(i)
        }
    }

    fun read(span: Int): Calendar? {
        val o = com.noop.core.SwiftCore.call("trends.wearCalendar", org.json.JSONObject().put("span", span).toString())
            ?.let { runCatching { org.json.JSONObject(it) }.getOrNull() } ?: return null
        return Calendar(o.optString("states"),
                        if (o.isNull("firstDay") || !o.has("firstDay")) null else runCatching { LocalDate.parse(o.getString("firstDay")) }.getOrNull(),
                        o.optString("title"), o.optString("caption"), o.optString("summary"), o.optString("chargeLabel"),
                        o.optString("wornLabel"), o.optString("viewLabel"), o.optString("legendNotWorn"),
                        o.optString("legendWorn"), o.optString("legendActive"))
    }
}

/**
 * The year calendar of Charge as iOS draws it (`YearHeatStrip` in `TrendsView.yearStrip`): weeks as columns, Monday
 * first, each day tinted by its Charge on the recovery scale, days without one as a faint square; at least a year,
 * all history on ALL, scrolled to the newest week. The legend runs from depleted to peaked.
 */
@Composable
private fun YearCalendarCard(charge: List<CoreRead.Point>, range: TrendRange, today: LocalDate, onOpen: (String) -> Unit) {
    val colors = Forge.colors
    val byDay = remember(charge) { charge.associate { it.day to it.value } }
    val first = charge.minOfOrNull { it.day }?.let(LocalDate::parse)
    val span = maxOf(range.days ?: (first?.let { (today.toEpochDay() - it.toEpochDay() + 1).toInt() } ?: 365), 365)
    val start = today.minusDays(span - 1L)
    val monday = start.minusDays((start.dayOfWeek.value - 1).toLong())
    val weeks = ((today.toEpochDay() - monday.toEpochDay()) / 7 + 1).toInt()
    val scored = (0 until span).count { byDay.containsKey(start.plusDays(it.toLong()).toString()) }
    val chargeTitle = if (range == TrendRange.All && span > 365) stringResource(R.string.forge_tr_charge_all)
                      else stringResource(R.string.forge_tr_charge_year)
    val locale = Locale.getDefault()
    // The second view: which days the strap was worn and which of those were active (iOS `ForgeWearStrip`), from the
    // core's `WearCalendar`. Read once the view is chosen.
    var worn by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    val revision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val wear by produceState<CoreWearCalendar.Calendar?>(null, span, revision) {
        value = withContext(Dispatchers.IO) { runCatching { CoreWearCalendar.read(span) }.getOrNull() }
    }
    val wc = wear
    val title = if (worn && wc != null) wc.title else chargeTitle
    // The day tapped in the Charge view, named under the legend with the way to its page.
    var tapped by remember { mutableStateOf<String?>(null) }
    ForgeCard(Modifier.fillMaxWidth()) {
        // The caption under the title, as on the iPhone: beside it, a long worn caption squeezed the title into a
        // break in the middle of the word.
        Column {
            Text(stringResource(R.string.forge_tr_calendar), style = Forge.type.overline, color = colors.textSecondary)
            Text(title, style = Forge.type.headline, color = colors.text, maxLines = 1)
            Text(if (worn && wc != null) wc.caption else stringResource(R.string.forge_tr_n_days, scored),
                 style = Forge.type.footnote, color = colors.textTertiary)
        }
        if (wc != null) {
            Spacer(Modifier.height(ForgeMetrics.space2))
            ForgeSegmented(listOf(wc.chargeLabel, wc.wornLabel), if (worn) 1 else 0,
                           Modifier.fillMaxWidth().semantics { contentDescription = wc.viewLabel }) { worn = it == 1 }
        }
        Spacer(Modifier.height(ForgeMetrics.space3))
        val cell = 12.dp; val gap = 3.dp; val label = 12.dp
        val scroll = rememberScrollState()
        LaunchedEffect(scroll.maxValue) { scroll.scrollTo(scroll.maxValue) }
        val inset = colors.inset
        val text = colors.textTertiary
        val textPx = with(androidx.compose.ui.platform.LocalDensity.current) { 9.sp.toPx() }
        Row {
        // Monday, Wednesday, Friday and Sunday on the left, as iOS labels its rows.
        Box(Modifier.width(22.dp).height(label + (cell + gap) * 7)) {
            listOf(0, 2, 4, 6).forEach { d ->
                Text(java.time.DayOfWeek.of(d + 1).getDisplayName(java.time.format.TextStyle.SHORT, locale).trimEnd('.'),
                     style = Forge.type.caption, color = colors.textTertiary, maxLines = 1,
                     modifier = Modifier.offset(y = label + (cell + gap) * d - 2.dp))
            }
        }
        Box(Modifier.weight(1f).horizontalScroll(scroll)) {
            Canvas(Modifier.width((cell + gap) * weeks).height(label + (cell + gap) * 7)
                       .pointerInput(worn, start, today) {
                           if (worn) return@pointerInput
                           detectTapGestures { at ->
                               val stride = (cell + gap).toPx()
                               val row = ((at.y - label.toPx()) / stride).let { if (it < 0) -1 else it.toInt() }
                               val day = monday.plusWeeks((at.x / stride).toLong()).plusDays(row.toLong())
                               if (row in 0..6 && !day.isBefore(start) && !day.isAfter(today)) tapped = day.toString()
                           }
                       }) {
                val c = cell.toPx(); val g = gap.toPx(); val top = label.toPx()
                val paint = android.graphics.Paint().apply { color = text.toArgb(); textSize = textPx; isAntiAlias = true }
                for (w in 0 until weeks) {
                    val weekStart = monday.plusWeeks(w.toLong())
                    if (weekStart.dayOfMonth <= 7) {
                        drawContext.canvas.nativeCanvas.drawText(
                            weekStart.month.getDisplayName(java.time.format.TextStyle.SHORT, locale), w * (c + g), textPx, paint)
                    }
                    for (d in 0 until 7) {
                        val day = weekStart.plusDays(d.toLong())
                        if (day.isBefore(start) || day.isAfter(today)) continue
                        val fill = if (worn && wc != null) {
                            // Worn days in the page's accent, never traffic-light colours: wearing is not good or bad.
                            when (wc.state(day)) {
                                'a' -> colors.accent
                                'w' -> colors.accent.copy(alpha = CoreWearCalendar.WORN_ALPHA)
                                'n' -> inset
                                else -> null
                            }
                        } else byDay[day.toString()]?.let { colors.chargeRing(it) } ?: inset
                        fill ?: continue
                        drawRoundRect(fill,
                                      topLeft = Offset(w * (c + g), top + d * (c + g)), size = Size(c, c),
                                      cornerRadius = androidx.compose.ui.geometry.CornerRadius(c * 0.25f, c * 0.25f))
                    }
                }
            }
        }
        }
        Spacer(Modifier.height(ForgeMetrics.space3))
        if (worn && wc != null) {
            Row(Modifier.semantics(mergeDescendants = true) { contentDescription = wc.summary },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                listOf(inset to wc.legendNotWorn, colors.accent.copy(alpha = CoreWearCalendar.WORN_ALPHA) to wc.legendWorn,
                       colors.accent to wc.legendActive).forEach { (fill, label) ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(10.dp).background(fill, RoundedCornerShape(2.5.dp)))
                        Spacer(Modifier.width(6.dp))
                        Text(label, style = Forge.type.caption, color = colors.textSecondary, maxLines = 1)
                    }
                }
            }
            return@ForgeCard
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.forge_tr_depleted), style = Forge.type.footnote, color = colors.textTertiary)
            Spacer(Modifier.width(ForgeMetrics.space2))
            Box(Modifier.weight(1f).height(6.dp).background(
                Brush.horizontalGradient(colors.recoveryStops.map { it.second }), RoundedCornerShape(percent = 50)))
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(stringResource(R.string.forge_tr_peaked), style = Forge.type.footnote, color = colors.textTertiary)
        }
        tapped?.let { day -> ForgeCalendarDayRow(day, byDay[day]) { onOpen(day) } }
            ?: ForgeScoreDayHint()
    }
}

/**
 * The measure names for the shared summary's keys, from strings the app already carries. They match the iPhone's
 * catalog titles except in letter case and in one wording, "Time asleep" for the iPhone's "Asleep Time".
 */
private fun changeTitleRes(key: String): Int? = when (key) {
    "recovery" -> R.string.forge_charge
    "hrv" -> R.string.forge_tr_hrv
    "rhr" -> R.string.forge_tr_rhr
    "sleep_total_min" -> R.string.forge_sl_time_asleep
    "sleep_consistency" -> R.string.forge_ageless_c_sleepConsistency
    "resp_rate" -> R.string.today_driver_respiratory
    "stress" -> R.string.forge_mc_day_stress
    "steps" -> R.string.forge_steps
    "strain" -> R.string.forge_effort
    "weight" -> R.string.forge_body_weight
    else -> null
}

/**
 * iOS `TrendsChangeSummary` headline card: every key daily measure against the span before it, the headline and
 * the better, worse and steady tally. The rows, their verdicts, the measure the headline names and the headline's
 * kind all come from the shared core (`CoreTrendsChange`), so this card and the iPhone's cannot disagree; only the
 * words are chosen here.
 */
@Composable
private fun ChangeSummaryCard(days: Int, summary: CoreTrendsChange.Summary?) {
    val colors = Forge.colors
    val loaded = summary ?: return
    val rows = loaded.rows
    if (rows.isEmpty()) return
    val leadTitle = loaded.lead?.let { changeTitleRes(it.key) }?.let { stringResource(it) }
    val (title, detail) = when {
        loaded.headline == CoreTrendsChange.Headline.Strong && leadTitle != null ->
            stringResource(R.string.forge_tr_strong) to stringResource(R.string.forge_tr_improved_most, leadTitle)
        loaded.headline == CoreTrendsChange.Headline.Tougher && leadTitle != null ->
            stringResource(R.string.forge_tr_tougher) to stringResource(R.string.forge_tr_needs_attention, leadTitle)
        loaded.headline == CoreTrendsChange.Headline.Mixed && leadTitle != null ->
            stringResource(R.string.forge_tr_mixed) to stringResource(R.string.forge_tr_moved_most, leadTitle)
        else -> stringResource(R.string.forge_tr_steady_title) to stringResource(R.string.forge_tr_no_change)
    }
    val better = loaded.better
    val worse = loaded.worse
    val steady = loaded.steady
    val good = colors.charge
    val bad = colors.effort
    val quiet = colors.textTertiary
    // Washed in Charge when more got better, in Effort when more got worse (iOS `overview`).
    val wash = when { better > worse -> colors.charge; worse > better -> colors.effort; else -> null }
    ForgeCard(Modifier.fillMaxWidth(), wash = wash) {
        Text(pluralStringResource(R.plurals.forge_tr_compared, days, days),
             style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.textSecondary)
        Spacer(Modifier.height(ForgeMetrics.space3))
        Text(title, style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = colors.text)
        Spacer(Modifier.height(4.dp))
        Text(detail, style = Forge.type.body, color = colors.text)
        // What the lead's move means, in the iPhone's words for it (`TrendsChangeSummary.meaning`).
        loaded.lead?.let { lead -> changeMeaning(lead) }?.let {
            Spacer(Modifier.height(6.dp))
            Text(it, style = Forge.type.caption, color = colors.textSecondary)
        }
        Spacer(Modifier.height(ForgeMetrics.space3))
        Row(Modifier.fillMaxWidth().height(8.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            listOf(better to good, worse to bad, steady to quiet.copy(alpha = 0.4f)).filter { it.first > 0 }.forEach { (n, c) ->
                Box(Modifier.weight(n.toFloat()).fillMaxHeight().background(c, RoundedCornerShape(percent = 50)))
            }
        }
        Spacer(Modifier.height(ForgeMetrics.space2))
        Row(horizontalArrangement = Arrangement.spacedBy(20.dp)) {
            listOf(Triple(better, R.string.forge_tr_better, good), Triple(worse, R.string.forge_tr_worse, bad),
                   Triple(steady, R.string.forge_tr_steady_word, quiet)).forEach { (n, word, c) ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(8.dp).background(c, CircleShape))
                    Spacer(Modifier.width(6.dp))
                    Text(listOf(n.toString(), stringResource(word)).joinToString(" "), style = Forge.type.footnote, color = colors.textSecondary)
                }
            }
        }
    }
}

/** The PDF report export in the Forge card: a short blurb, the range, and one accent capsule (iOS `exportReportRow`). */
@Composable
private fun ForgeExportReportCard(vm: com.noop.ui.AppViewModel) {
    val context = LocalContext.current
    val colors = Forge.colors
    val days by vm.recentDays.collectAsStateWithLifecycle()
    var range by rememberSaveable { mutableStateOf(com.noop.ui.ReportRange.Days90) }
    var stressByDay by remember { mutableStateOf<Map<String, Double>>(emptyMap()) }
    LaunchedEffect(Unit) {
        val rows = runCatching { vm.repo.metricSeries("my-whoop", "stress", "0000-01-01", "9999-12-31") }.getOrDefault(emptyList())
        stressByDay = rows.associate { it.day to it.value }
    }
    val ranges = com.noop.ui.ReportRange.entries.toList()
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(stringResource(R.string.l10n_trends_report_trends_report_pdf_481e8a5f), style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = colors.text)
        Spacer(Modifier.height(ForgeMetrics.space1))
        Text(stringResource(R.string.l10n_trends_report_a_clean_shareable_one_page_pdf_a3c4f889), style = Forge.type.subhead, color = colors.textSecondary)
        Spacer(Modifier.height(ForgeMetrics.space3))
        ForgeSegmented(ranges.map { it.label }, ranges.indexOf(range), Modifier.fillMaxWidth()) { range = ranges[it] }
        Spacer(Modifier.height(ForgeMetrics.space3))
        Box(Modifier.fillMaxWidth().height(48.dp).background(colors.accent, CircleShape)
                .clickable(role = androidx.compose.ui.semantics.Role.Button) {
                    com.noop.ui.TrendsReportShare.export(context, days, range, stressByDay)
                }, contentAlignment = Alignment.Center) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                androidx.compose.material3.Icon(Icons.Rounded.IosShare, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text(stringResource(R.string.l10n_trends_report_export_pdf_3dd7d56a), style = Forge.type.headline, color = Color.White)
            }
        }
    }
}

/** What a measure's move means, by its verdict and direction: the iPhone's sentence for it (`TrendsChangeSummary.meaning`). */
private fun changeMeaning(row: CoreTrendsChange.Row): String {
    if (row.verdict == CoreTrendsChange.Verdict.Steady) {
        return StudioText.t("No real change. Steady is good when the level is where you want it.")
    }
    val better = row.verdict == CoreTrendsChange.Verdict.Better
    val key = when (row.key) {
        "recovery" -> if (better) "Your body bounced back better on most mornings. Keep the habits that got you here."
                      else "Your body recovered less on most mornings. An easier day or an earlier night helps it catch up."
        "hrv" -> if (better) "Higher variability usually means your nervous system is relaxed and recovering well."
                 else "Lower variability often follows hard training, short sleep, stress or a cold coming on."
        "rhr" -> if (better) "A lower resting pulse is a classic sign of growing fitness and good recovery."
                 else "A rising resting pulse can mean fatigue, stress, alcohol or a cold. Worth an easier day."
        "sleep_total_min" -> if (better) "More sleep gives your body more time to repair. It shows up in your scores."
                             else "Shorter nights add up. Even 30 minutes earlier to bed makes a difference."
        "sleep_consistency" -> if (better) "Regular bed and wake times keep your body clock steady and your sleep deeper."
                               else "Your sleep times drifted. A fixed wake time is the easiest anchor."
        "stress" -> if (better) "Calmer days: your heart spent less time under strain outside of training."
                    else "More strain in daily life. Short breaks and slow breathing help your body settle."
        "steps" -> if (better) "More everyday movement is one of the strongest levers for long-term health."
                   else "Fewer steps than before. A short walk after meals is an easy way back."
        "strain" -> if (row.change > 0) "You trained more than before. Make sure your recovery keeps pace."
                    else "You trained less than before. Fine for a rest week, otherwise a nudge to move."
        "resp_rate" -> "Breathing rate at night usually stays very stable. A clear, lasting rise can be an early sign of illness."
        else -> "Day-to-day weight is mostly water. The trend over several weeks is what counts."
    }
    return StudioText.t(key)
}

/** The jump-to-date card's date: weekday, day, month and year in the wearer's locale order. */
private const val JUMP_DAY_SKELETON = "EEEEdMMMMyyyy"
