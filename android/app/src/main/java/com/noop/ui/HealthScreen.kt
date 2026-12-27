package com.noop.ui

import com.noop.R
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.TextButton
import com.noop.core.StudioText
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.collectAsState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.abs
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.analytics.FitnessAgeEngine
import com.noop.analytics.SkinTempDisplay
import com.noop.analytics.VitalBands
import com.noop.data.DailyMetric
import com.noop.data.WhoopRepository
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * #801: whether the cycle-awareness OPT-IN invitation should be offered for a profile with this [sex]
 * value. Cycle phase is read from the menstrual skin-temperature shift, so the invitation is NOT offered
 * for a male profile; "female"/"nonbinary" (and any unrecognised value, default-show rather than hide)
 * qualify. Pure so it's unit-tested directly; mirrors the iOS SkinTempSection.cycleOptInApplies
 * (`profile.sex.lowercased() != "male"`). ProfileStore.sex is "male" | "female" | "nonbinary".
 */
internal fun cycleOptInApplies(sex: String): Boolean = sex.lowercase(Locale.US) != "male"

/** #hide-cycle: whether the cycle-awareness OFFER is VISIBLE — eligible by sex AND not hidden by the
 *  user's "not for me" opt-out. USER-controlled, never age-based. Pure, unit-tested; twin of iOS
 *  ProfileStore.cycleAwarenessVisible(sex:hidden:). */
internal fun cycleAwarenessVisible(sex: String, hidden: Boolean): Boolean =
    cycleOptInApplies(sex) && !hidden

// MARK: - Fitness Age
//
// The on-device "Fitness Age": a weekly number (the engine keys it to each week's Saturday) that maps
// resting HR + recent activity against population norms for your age. The AUTHORITATIVE value is the
// latest "fitness_age" the IntelligenceEngine writes into metricSeries under the computed "-noop"
// source — this section only READS it; it never recomputes the headline. Honest framing throughout:
// it's a fitness comparison (± 5 yr band), never a biological age, and weight/height/waist live under
// "Sharpens your VO₂max", never as if they sharpen the age. When no value exists yet we show the
// readiness checklist instead, so the user knows exactly what's still needed.

/**
 * The symbol a stored Fitness Age needs when it is sitting on a reporting bound (#2173).
 *
 * `FitnessAgeEngine` clamps to [minAge, maxAge], so every model output below 20 is stored as exactly
 * 20.0 and every output above 80 as exactly 80.0. A reader cannot tell those from a genuine 20 or 80,
 * and the number looks as exact as any other, which is what makes a floored reading read like a sync
 * or scoring fault rather than the edge of the scale.
 *
 * Decided from the value rather than carried out of the engine deliberately. The clamp returns the
 * bound constant itself, so equality is exact and needs no tolerance, and deciding here covers the
 * weekly rows already persisted, which no flag added today could reach. The cost is that a reading
 * that is genuinely 20.0 is also called "20 or younger", which is true of it, so nothing is claimed
 * that is not known. Saying "<20" would need the unclamped value, and that is gone by the time
 * anything is stored.
 */
internal fun fitnessAgeBoundSymbol(value: Double): String = when {
    value <= FitnessAgeEngine.minAge -> "≤"
    value >= FitnessAgeEngine.maxAge -> "≥"
    else -> ""
}

// MARK: - Vital model

internal data class VitalDetailModel(
    val key: String,
    val title: String,
    val unit: String,
    val color: Color,
    val readings: List<VitalReading>,
    val format: (Double) -> String,
    /** #1847: why the screen is not showing what Settings asked for. Null when it is. */
    val fallbackNote: String? = null,
) {
    /** (day, value) projection the trend chart + range helpers consume — SAME order as [readings], so the
     *  chart, the header count, and the table can never drift apart. */
    val points: List<Pair<String, Double>> get() = readings.map { it.day to it.value }
}

/** Metric-detail keys that are NOT plain DailyMetric columns but series the engines/importers persist
 *  (Fitness Age + Vitality under the computed strap, Steps estimate, Apple active energy). Each Today
 *  dashboard card taps through to ITS OWN focused trend here (2026-07-03), so these load their
 *  series from the repo on demand rather than off the cached `days` columns. Mirrors iOS metricDetail. */
// #1391/#1404: vo2max_est is a COMPUTED weekly series under the "-noop" spine, like fitness_age/vitality —
// so its detail must route to buildSeriesVitalDetail (which reads metricSeriesComputedUnion), NOT the
// DailyMetric-backed buildVitalDetail. #1404 added the vo2max_est CASE to the series builder but omitted it
// here, so isSeriesBacked was false and the tap-through fell to the DailyMetric builder → empty trend.
private val SERIES_BACKED_VITAL_KEYS = setOf("fitness_age", "vitality", "steps_est", "active_kcal", "rest", "vo2max_est")

@Composable
fun VitalDetailScreen(vm: AppViewModel, key: String, onAskCoach: ((title: String, summary: String) -> Unit)? = null) {
    val days by vm.recentDays.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val tempUnit = UnitPrefs.temperature(context)
    // The Effort detail renders per the user's Effort display scale (0-100 vs 0-21), like the Today tile.
    val effortScale = UnitPrefs.effortScale(context)
    // #103/queue-11a follow-up: same reactive source the Key Metrics tile already collects — reused here so this screen's spo2 candidate
    // fallback (in buildVitalDetail) stays in sync with the tile it drills in from.
    //
    // The FLOW is swapped per metric, not the collect call. Only the Blood Oxygen detail reads this map,
    // but this composable serves every vital, and subscribing the real flow runs a database union
    // (`metricSeriesComputedUnion`) that Resting HR / HRV / Skin Temp would pay for and discard —
    // `WhileSubscribed(5_000)` means arriving more than five seconds after the tile unsubscribed re-runs
    // it, which is the normal Today → Health → tap path. Gating the CALL instead (`key == "spo2" && …`)
    // would put a composable in a conditionally-evaluated position and corrupt the slot table when the
    // key changes; swapping the flow keeps exactly one unconditional call site. It also keeps the
    // `remember` below stable for every other vital, since the map is then a constant.
    val candidateFlow: StateFlow<Map<String, Double>> = remember(key) {
        if (key == "spo2") vm.spo2CandidateByDay else MutableStateFlow(emptyMap())
    }
    val spo2CandidateByDay by candidateFlow.collectAsStateWithLifecycle()
    val isSeriesBacked = key in SERIES_BACKED_VITAL_KEYS
    val isStepsDetail = key == "steps_est"
    val activeStrapId by vm.activeStrapIdFlow.collectAsStateWithLifecycle()

    // Series-backed metrics are loaded async from metricSeries; the plain daily vitals build synchronously
    // off the cached `days`. `seriesLoaded` guards the empty-state so a still-loading trend doesn't flash
    // "not enough history" before its rows arrive.
    var seriesDetail by remember(key) { mutableStateOf<VitalDetailModel?>(null) }
    var seriesLoaded by remember(key) { mutableStateOf(false) }
    // Manual-refresh plumbing for the Fitness Age without a value yet: the refresh
    // button recomputes then bumps this tick, re-running the series read so a fresh value shows at once.
    var refreshTick by remember { mutableStateOf(0) }
    var refreshing by remember { mutableStateOf(false) }
    if (isSeriesBacked) {
        LaunchedEffect(key, refreshTick) {
            // Several of these series are the core's own tile reads, which wait for it.
            seriesDetail = withContext(Dispatchers.IO) { buildSeriesVitalDetail(vm, key) }
            seriesLoaded = true
        }
    }
    // #1846: read the preference OUTSIDE remember (a Composable call is not allowed in its calculation)
    // and make it a KEY, so flipping the setting rebuilds the model instead of serving a cached one.
    val skinTempPreferred = UnitPrefs.skinTempPreferred(LocalContext.current)
    val roomDetail = if (isSeriesBacked) seriesDetail
    else remember(days, key, tempUnit, effortScale, spo2CandidateByDay, skinTempPreferred) {
        buildVitalDetail(days, key, tempUnit, effortScale, spo2CandidateByDay, skinTempPreferred)
    }
    // The Today tile that opens this page reads the shared core (`CoreRead.day`, `CoreRead.series`,
    // `CoreTile.history`), and the page reads the same rather than `recentDays`, which falls back to the app's own
    // merge of the daily rows until the core's input lanes are ready. A tester saw blood oxygen at 93 % on the tile
    // and 95 % on the page it opened (2026-12-16).
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val coreReadings by produceState<CoreVitalReadings?>(null, key, coreRevision, skinTempPreferred) {
        value = withContext(Dispatchers.IO) { coreVitalReadings(key, skinTempPreferred) }
    }
    val coreLoaded = key !in CORE_READ_VITAL_KEYS || !com.noop.core.SwiftCore.available || coreReadings != null
    val detail = remember(roomDetail, coreReadings, days, spo2CandidateByDay, tempUnit) {
        roomDetail?.let { withCoreReadings(it, coreReadings, days, activeStrapId, spo2CandidateByDay, tempUnit) }
    }
    // The span and how far back its chart is turned, for as long as the page is open.
    val turned = com.noop.ui.forge.rememberMetricSpan()

    // #430 parity: the detail carries the SAME backdrop as the screen that pushed it — the day-cycle sky
    // when the setting is on (full-viewport when "Sky behind cards" is also on, so the transparent cards
    // reveal it the whole way down; the top band otherwise), the plain canvas when off. Same gates the
    // Today screen uses.
    val showDayCycleBackground = remember { NoopPrefs.showDayCycleBackground(context) }
    val skyBehindCards = remember { NoopPrefs.skyBehindCards(context) }
    val pageTitle = detail?.title ?: uiString(if (isStepsDetail) R.string.l10n_health_screen_steps_cdde4f20 else R.string.cx_vital_signs)
    ScreenScaffold(
        title = pageTitle,
        // The HRV page explains the gaps between heartbeats beside its title, as iOS's metric page does.
        trailing = if (key == "hrv") ({
            com.noop.ui.forge.ExplainerInfoButton(R.string.forge_ex_hrv_title, R.string.forge_ex_hrv_text) {
                com.noop.ui.forge.ExplainerHeartbeats()
            }
        }) else null,
        topBackground = screenBackdropSlot(showDayCycleBackground, skyBehindCards),
        // Sky-behind-cards needs the full-viewport container too — the band container's status-bar
        // offset left the lower cards on plain canvas (tester report).
        fullBleedBackground = screenBackdropFullBleed(showDayCycleBackground, skyBehindCards),
    ) {
        if ((isSeriesBacked && !seriesLoaded) || !coreLoaded) {
            DataPendingNote(
                title = StudioText.t("Reading your history"),
                body = StudioText.t("Reading your %@…", pageTitle.lowercase()),
            )
            return@ScreenScaffold
        }
        if (detail == null || detail.points.isEmpty()) {
            if (isStepsDetail) {
                DataPendingNote(title = uiString(R.string.steps_empty_title), body = uiString(R.string.steps_empty_body))
                return@ScreenScaffold
            }
            // Fitness Age with no value yet: how many nights it still needs, and a way to ask for it now, as iOS's
            // metric page. The checklist behind it stands on the AgeLess page.
            if (key == "fitness_age") {
                val lead by produceState<String?>(null, refreshTick) {
                    value = withContext(Dispatchers.IO) {
                        com.noop.core.CoreRead.open(context)
                        runCatching { com.noop.core.CoreAgeLess.fitness(context)?.lead }.getOrNull()
                    }
                }
                NoopCard {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        lead?.let { Text(it, style = NoopType.subhead, color = Palette.textSecondary) }
                        if (refreshing) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp, color = Palette.accent)
                        else TextButton(onClick = {
                            refreshing = true
                            vm.refreshFitnessAgeNow { refreshing = false; refreshTick++ }
                        }) { Text(StudioText.t("Refresh Fitness Age"), style = NoopType.subhead, color = Palette.accent) }
                    }
                }
                return@ScreenScaffold
            }
            // What is missing in the words every page uses for it, and where a history can come from (iOS `MetricStateMissing`).
            val missing by produceState(
                remember(key) { com.noop.core.CoreCharts.missing(com.noop.core.CoreCharts.Need.READING) }, key,
            ) {
                val metric = vitalStateMetric(key)
                if (metric != null) withContext(Dispatchers.IO) { com.noop.core.CoreCharts.state(context, metric) }?.let { value = it }
            }
            var sourcesOpen by remember { mutableStateOf(false) }
            DataPendingNote(title = missing?.text ?: StudioText.t("No data"), body = missing?.hint.orEmpty())
            OutlinedButton(onClick = { sourcesOpen = true }) { Text(StudioText.t("Open Data Sources")) }
            if (sourcesOpen) com.noop.ui.forge.ForgeOverlayPage(onDismiss = { sourcesOpen = false }) {
                com.noop.ui.forge.ForgeSettings(vm, onClose = { sourcesOpen = false },
                                                initialSub = com.noop.ui.forge.ForgeSettingsSub.DataSources)
            }
            return@ScreenScaffold
        }

        // #943 (ryanbr): gate the range chips by available history so short history can't draw six
        // byte-identical charts. A locked selection (e.g. the MONTH default during the first week)
        // coerces DOWN to the largest unlocked range so a calibrating user always has a live chart.
        val unlockedRanges = remember(detail) { unlockedVitalRanges(vitalHistorySpanDays(detail.points)) }
        // The switch falls back to the longest span there is history for, as the iPhone's does.
        LaunchedEffect(unlockedRanges) {
            val now = vitalRangeOf(turned.span)
            if (now !in unlockedRanges) {
                val spans = com.noop.core.CoreCharts.spans()
                (spans.main + spans.more).firstOrNull { vitalRangeOf(it.id) == coercedVitalRange(now, unlockedRanges) }?.let { turned.choose(it.id) }
            }
        }
        val window = com.noop.ui.forge.rememberMetricWindow(turned, detail.points)
        // The days a chart turned back in time shows; null while it ends on the newest reading.
        val turnedTo = window.takeIf { turned.back > 0 && it.from != null }
        val effectiveRange = vitalRangeOf(turned.span)
        // The trend chart, the "N readings" header, AND the readings table all derive from this ONE
        // windowed list, so the count and the rows can never disagree (task #8). filteredPoints is just
        // its (day, value) projection for the existing chart/stat code.
        val inWindow = remember(detail, window) {
            detail.readings.filter { it.day in window && it.value.isFinite() }
        }
        val filteredReadings = remember(inWindow, effectiveRange, isStepsDetail) {
            if (isStepsDetail) filterStepReadings(inWindow, effectiveRange) else inWindow
        }
        val stepsSeries = remember(inWindow, effectiveRange, isStepsDetail) {
            if (isStepsDetail) projectStepsDetail(inWindow, effectiveRange) else null
        }
        val filteredPoints = stepsSeries?.points ?: filteredReadings.map { it.day to it.value }
        ForgeVitalTrend(detail, key, filteredReadings, stepsSeries, effectiveRange, turned, window, unlockedRanges)
        if (filteredPoints.isEmpty()) return@ScreenScaffold

        val values = filteredPoints.map { it.second }
        val latest = filteredPoints.last()
        // The reading's day as the table below writes it ("Tue 10 Nov"), not the stored "2026-11-10".
        val latestLabel = stepsSeries?.selectionLabels?.lastOrNull() ?: vitalReadingDateLabel(latest.first)

        // Where the week's average sits against the wearer's usual, as iOS's HRV page says it under its chart.
        if (key == "hrv") com.noop.ui.forge.ForgeHrvWeekCard(remember(detail.readings) { detail.readings.map { it.day to it.value } }, detail.color)

        // Per-reading breakdown so the provenance behind the trend is visible — whether each reading came
        // from the WHOOP strap, a Health Connect / Apple Health import, or the on-device pipeline — not
        // just the "N readings" count. Rows derive from the SAME [filteredReadings] the header counts,
        // newest first, and reuse [provenanceDisplayLabel] for the source words (task #8).
        val strapId = vm.activeStrapId
        val readingRows = remember(filteredReadings, detail, strapId) {
            vitalReadingRows(filteredReadings, detail.unit, strapId, detail.format)
        }
        // iOS `MetricDetailView` under its chart: the figures, "Ask coach", what moved with the measure, then the
        // readings. The figures and correlations come from the shared core over the window shown here.
        val revision by com.noop.core.CoreShadow.dataRevision.collectAsState()
        val (catalogKey, catalogSource) = vitalCatalogId(key)
        val insights by produceState<com.noop.core.CoreMetricDetail.Insights?>(null, filteredPoints, effectiveRange, revision) {
            value = withContext(Dispatchers.IO) {
                com.noop.core.CoreRead.open(context)
                com.noop.core.CoreMetricDetail.insights(catalogKey, catalogSource, detail.points, filteredPoints,
                                                        effectiveRange == VitalDetailRange.ALL, revision.toInt())
            }
        }
        // One spelling for the whole page: the figures, the readings table and the scrub read-out
        // state the same night, so they all ask the same rule whether it is a length of time
        // (`metricDurationSpelling`). Without it the tiles said "443 min" over a table reading
        // "7h 23m" (reported 2026-11-17). Swift twin: `MetricDetailView.fmt`.
        val withUnit = { v: Double ->
            metricDurationSpelling(detail.unit, v) ?: "${detail.format(v)} ${detail.unit}".trim()
        }
        val signed = { d: Double ->
            val magnitude = if (key == "skin") String.format(java.util.Locale.getDefault(), "%.1f",
                abs(d) * if (tempUnit == TemperatureUnit.FAHRENHEIT) 1.8 else 1.0) else detail.format(abs(d))
            // A difference in minutes is spelled like every other length of time on the page, so an
            // extra hour and a half of sleep reads "+1h 30m" rather than "+90 min".
            metricDurationSpelling(detail.unit, abs(d))?.let { "${if (d >= 0) "+" else "−"}$it" }
                ?: "${if (d >= 0) "+" else "−"}$magnitude ${detail.unit}".trim()
        }
        insights?.let { ins ->
            VitalStatTiles(ins, values, effectiveRange, withUnit(latest.second), latestLabel, detail.color, withUnit, signed)
            if (onAskCoach != null && ins.n > 0) {
                val summary = buildString {
                    append("${detail.title}: ${withUnit(latest.second)} as of ${latest.first}.")
                    val window = if (effectiveRange == VitalDetailRange.ALL) "all history" else if (turnedTo != null) "the days from ${turnedTo.from} to ${turnedTo.to}"
                                 else "the last ${effectiveRange.name.lowercase()}"
                    append(" Over $window (${ins.n} ${if (ins.n == 1) "reading" else "readings"}): average ${ins.mean?.let(withUnit)}, ")
                    append("lowest ${ins.min?.let(withUnit)}, highest ${ins.max?.let(withUnit)}.")
                    ins.delta?.let { d ->
                        append(" Change vs the previous window: ${signed(d)}")
                        ins.pctChange?.let { append(String.format(java.util.Locale.US, " (%+.1f%%)", it)) }
                        append(".")
                        val better = vitalHigherIsBetter(key)
                        if (ins.direction != 0 && better != null) {
                            append(" For this metric, ${if (better) "higher" else "lower"} is better, so this is ")
                            append(if ((ins.direction > 0) == better) "a move in the good direction." else "a move in the unwanted direction.")
                        }
                    }
                }
                VitalAskCoach(detail.title) { onAskCoach(detail.title, summary) }
            }
        }
        if (!isStepsDetail) VitalCorrelationsCard(detail.title, insights?.correlations)
        VitalReadingsTable(rows = readingRows, tint = detail.color)
        if (isStepsDetail) VitalCorrelationsCard(detail.title, insights?.correlations)
        com.noop.ui.forge.MetricMeaning(vitalMeaningKey(key))
    }
}

/** A reading's source as a dot and a grey word rather than a coloured word: the colour marks the source without tinting
 *  the prose, which kept three different hues of running text in one column. Swift twin: `readingSourceChip`. */
@Composable
private fun ReadingSource(source: DisplayText, modifier: Modifier) {
    val label = when (source) {
        is DisplayText.Resource -> uiString(source.id, *source.args.toTypedArray())
        is DisplayText.Dynamic -> source.value
    }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(5.dp, Alignment.End), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(6.dp).background(provenanceLabelTint(source), CircleShape))
        Text(label, style = NoopType.footnote, color = Palette.textSecondary)
    }
}

/** The readings table below a vital's chart: one row per windowed reading (newest first), each showing
 *  its day, formatted value, and source (tinted by [provenanceLabelTint], so the same source reads the
 *  same colour as the Today rings). Empty [rows] render nothing. */
@Composable
private fun VitalReadingsTable(rows: List<VitalReadingRow>, tint: androidx.compose.ui.graphics.Color = Palette.accent) {
    if (rows.isEmpty()) return
    NoopCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            // One source for every row is said once in the head; the column is there only when the rows differ.
            val single = rows.first().source.takeIf { s -> rows.all { it.source == s } }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Overline(uiString(R.string.steps_readings))
                if (single != null) ReadingSource(single, Modifier.weight(1f))
            }
            // Slim column header naming the three columns — SAME weights as the data rows below so each
            // label sits over its column. Swift twin (MetricExplorerView.readingsTable) mirrors this.
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    uiString(R.string.l10n_health_screen_date_eb9a4bc1),
                    style = NoopType.footnote,
                    color = Palette.textSecondary,
                    modifier = Modifier.weight(1f),
                )
                Text(
                    uiString(R.string.l10n_health_screen_value_8dce170d),
                    style = NoopType.footnote,
                    color = Palette.textSecondary,
                )
                if (single == null) Text(
                    uiString(R.string.l10n_health_screen_source_6da13add),
                    style = NoopType.footnote,
                    color = Palette.textSecondary,
                    textAlign = TextAlign.End,
                    modifier = Modifier.weight(1f),
                )
            }
            rows.forEachIndexed { index, row ->
                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        row.time,
                        style = NoopType.subhead,
                        color = Palette.textSecondary,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        row.value,
                        style = NoopType.bodyNumber,
                        color = Palette.textPrimary,
                    )
                    if (single == null) ReadingSource(row.source, Modifier.weight(1f))
                }
                // Where this reading sits between the window's smallest and largest. A column of numbers
                // hides the pattern the chart above draws; one thin bar per row gives it back without a
                // second chart. The share rides on the row itself, so it belongs to this figure and not
                // to a neighbour. Swift twin: `readingShareBar`.
                Box(modifier = Modifier.fillMaxWidth().height(2.dp)) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(2.dp)
                            .background(Palette.hairline, CircleShape),
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(row.share.toFloat().coerceAtLeast(0.01f))
                            .height(2.dp)
                            .background(tint.copy(alpha = 0.55f), CircleShape),
                    )
                }
                }
                if (index < rows.size - 1) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(Metrics.divider)
                            .background(Palette.hairline),
                    )
                }
            }
        }
    }
}

private fun buildVitalDetail(
    days: List<DailyMetric>,
    key: String,
    tempUnit: TemperatureUnit,
    effortScale: EffortScale = EffortScale.HUNDRED,
    spo2CandidateByDay: Map<String, Double> = emptyMap(),
    // #1846: travels like tempUnit — read from prefs by the caller, never defaulted quietly here, so the
    // setting cannot look wired while doing nothing.
    skinTempPreferred: SkinTempDisplay.Kind = SkinTempDisplay.Kind.ABSOLUTE,
): VitalDetailModel? {
    return when (key) {
    // The Today Key-Metrics Recovery tile's drill-in: the Recovery (Charge) trend timeline, matching the
    // Sleep night-detail pattern. Today's DRIVERS stay on the hero ring's breakdown sheet; this is history.
    "recovery" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_recovery_ea924f72),
        unit = "%",
        color = Palette.chargeColor,
        readings = days.mapNotNull { row -> row.recovery?.let { VitalReading(row.day, it, row.deviceId) } },
        format = { it.roundToInt().toString() },
    )
    // The Today Key-Metrics Effort tile's drill-in: the day-strain trend, rendered per the user's Effort
    // display scale like the tile itself. Readings store the RAW 0-100 composite; only format() scales.
    "strain" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_effort_8c974bc6),
        unit = if (effortScale == EffortScale.HUNDRED) "%" else "",
        color = Palette.effortColor,
        readings = days.mapNotNull { row -> row.strain?.let { VitalReading(row.day, it, row.deviceId) } },
        format = { UnitFormatter.effortDisplay(it, effortScale) },
    )
    "resp" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_respiratory_rate_3fbb532f),
        unit = "rpm",
        color = Palette.metricCyan,
        readings = days.mapNotNull { row -> row.respRateBpm?.let { VitalReading(row.day, it, row.deviceId) } },
        format = { String.format(Locale.US, "%.1f", it) },
    )
    "spo2" -> {
        // #103/queue-11a follow-up: fill in the spo2 candidate fallback for any day with no calibrated
        // spo2Pct — the SAME fallback the Key Metrics tile already shows (found 2026-08-24: an
        // Oura-only or WHOOP-4.0-only install with the toggle ON saw a real number on the tile but an
        // empty/stale screen here, since this branch never got #1568's candidate wiring). Calibrated
        // days always win; this only ADDS days the calibrated column is missing, never overwrites one.
        val calibrated = days.mapNotNull { row -> row.spo2Pct?.let { row.day to VitalReading(row.day, it, row.deviceId) } }.toMap()
        val candidateOnly = spo2CandidateByDay
            .filterKeys { it !in calibrated }
            .map { (day, value) -> day to VitalReading(day, value, SPO2_CANDIDATE_ATTRIBUTION_SOURCE) }
        VitalDetailModel(
            key = key,
            title = uiString(R.string.l10n_health_screen_blood_oxygen_a8ad9ff5),
            unit = "%",
            color = Palette.metricCyan,
            readings = (calibrated.values + candidateOnly.map { it.second }).sortedBy { it.day },
            format = { String.format(Locale.US, "%.0f", it) },
        )
    }
    "rhr" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_resting_heart_rate_9700f4d8),
        unit = "bpm",
        color = Palette.metricRose,
        readings = days.mapNotNull { row -> row.restingHr?.toDouble()?.let { VitalReading(row.day, it, row.deviceId) } },
        format = { it.roundToInt().toString() },
    )
    // Sleep duration, as iOS's single-metric page for `sleep_total_min`: hours and minutes, as on Today's tile.
    "sleep" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.forge_sleep),
        unit = uiString(R.string.forge_goals_u_h),
        color = Palette.restColor,
        readings = days.mapNotNull { row -> row.totalSleepMin?.takeIf { it > 0 }?.let { VitalReading(row.day, it, row.deviceId) } },
        format = { com.noop.ui.forge.TodayTimeline.hoursMinutes(it) },
    )
    "hrv" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_heart_rate_variability_20f0069e),
        unit = "ms",
        color = Palette.metricPurple,
        readings = days.mapNotNull { row -> row.avgHrv?.let { VitalReading(row.day, it, row.deviceId) } },
        format = { it.roundToInt().toString() },
    )
    "skin" -> {
        val fahrenheit = tempUnit == TemperatureUnit.FAHRENHEIT
        // #1850: the preference applies across the WINDOW, not just the newest row. Keying the whole
        // screen off the newest night meant a wearer with twenty stored temperatures and one recent night
        // without saw twenty-three deltas — the setting says Temperature and the app HAS temperatures.
        // `leadReading`'s rule lifted to the window: the chosen kind wins whenever any night carries it,
        // the other is still the fallback, so a choice can never empty the screen.
        //
        // An absolute may live in EITHER column (#622: a WHOOP CSV import writes absolute °C into
        // skinTempDevC), so both count here and in the series below.
        val anyAbsolute = days.any { row ->
            row.skinTempC != null || row.skinTempDevC?.let { VitalBands.isAbsoluteSkinTemp(it) } == true
        }
        val anyDeviation = days.any { row ->
            row.skinTempDevC?.let { !VitalBands.isAbsoluteSkinTemp(it) } == true
        }
        if (!anyAbsolute && !anyDeviation) return null
        val leadsAbsolute = when (skinTempPreferred) {
            SkinTempDisplay.Kind.ABSOLUTE -> anyAbsolute
            SkinTempDisplay.Kind.DEVIATION -> !anyDeviation && anyAbsolute
        }
        val kind = if (leadsAbsolute) SkinTempDisplay.Kind.ABSOLUTE else SkinTempDisplay.Kind.DEVIATION
        val unit = SkinTempDisplay.unitSymbol(kind, fahrenheit)
        val skinReadings = if (leadsAbsolute) {
            // An absolute-led series takes EVERY absolute reading, whichever column holds it. A WHOOP CSV
            // import writes absolute °C straight into skinTempDevC (`skin_temp_celsius`, #622 bimodal), so
            // reading skinTempC alone hid a wearer's imported temperatures from a temperature chart — and
            // made the shortened-series note call them "a baseline difference only", which they are not.
            // Mixing is only unsound ACROSS scales; these are the same scale.
            days.mapNotNull { row ->
                (row.skinTempC ?: row.skinTempDevC?.takeIf { VitalBands.isAbsoluteSkinTemp(it) })
                    ?.let { VitalReading(row.day, it, row.deviceId) }
            }
        } else {
            // Genuine deviations only — an imported absolute sitting in this column belongs to the other
            // scale and is excluded, exactly as before.
            days.mapNotNull { row ->
                row.skinTempDevC
                    ?.takeIf { !VitalBands.isAbsoluteSkinTemp(it) }
                    ?.let { value -> VitalReading(row.day, value, row.deviceId) }
            }
        }
        val title = if (kind == SkinTempDisplay.Kind.ABSOLUTE) {
            uiString(R.string.l10n_health_screen_skin_temperature_f59127f6)
        } else {
            uiString(R.string.skin_temp_delta_title)
        }
        VitalDetailModel(
            key = key,
            title = title,
            unit = unit,
            color = Palette.metricAmber,
            readings = skinReadings,
            format = { c -> SkinTempDisplay.numberString(c, kind, fahrenheit, decimals = 1) },
            // #1847: Settings asked for a temperature and none of these nights has one, so the screen shows
            // the deviation instead. Say so — silently falling back is why the setting reads as broken.
            // Nights scored before skinTempC shipped kept only the deviation; a scoring pass refills them.
            fallbackNote = when {
                shouldExplainSkinTempFallback(
                    skinTempPreferred, leadsAbsolute, anyAbsolute,
                ) ->
                    uiString(R.string.l10n_health_screen_no_measured_temperature_for_these_nights_showing_the_differe_69d4efae)
                // Leading with the absolute drops deviation-only nights from the series — which can now
                // include the most recent one. Say why rather than letting history look like it vanished.
                shouldExplainShortenedSkinTempSeries(
                    leadsAbsolute = leadsAbsolute,
                    shownReadings = skinReadings.size,
                    rowsWithEitherNumber = days.count { it.skinTempC != null || it.skinTempDevC != null },
                ) -> uiString(R.string.l10n_health_screen_only_nights_with_a_measured_temperature_are_shown_the_others_b6f7c45b)
                else -> null
            },
        )
    }
    else -> null
    }
}

/**
 * The source each day of a resolved series is shown under in a readings table (core `read.readingsSources`): a day NOOP
 * computed from a watch's readings names that watch, every other day keeps its own source, which the caller falls back
 * to for a day missing here (and for the whole map when there is no core). Runs off the main thread. `vo2max_est` does
 * not come this way: it keeps its estimator path.
 */
private suspend fun daySources(key: String, points: List<WhoopRepository.ResolvedMetricPoint>): Map<String, String> =
    withContext(Dispatchers.IO) { com.noop.core.CoreResolvedSeries.readingsSources(key, points) }.orEmpty()

/** Build a metric-detail trend for a [SERIES_BACKED_VITAL_KEYS] key by reading its persisted series from
 *  the repo (async): Fitness Age + Vitality off the computed strap the IntelligenceEngine writes, Steps
 *  off the resolved step series (imported ∪ estimated), Active Energy off the Apple-Health import. Colours
 *  match each card's dashboard tint. Returns null for an unknown key. */
internal suspend fun buildSeriesVitalDetail(vm: AppViewModel, key: String): VitalDetailModel? = when (key) {
    // The Today Key-Metrics Rest tile's drill-in: the Rest composite (sleep_performance) trend, read via
    // the SAME imported-wins resolvedSeries merge the tile's score/sparkline use, so the detail can never
    // disagree with the tile (#248 lineage). Each reading names its winning source for the caption.
    "rest" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_rest_b79e5f48),
        unit = "%",
        color = Palette.restColor,
        readings = vm.repo.resolvedSeries("sleep_performance", "my-whoop", "0000-00-00", "9999-99-99",
            strapDeviceId = vm.activeStrapId)
            .let { r -> val named = daySources("sleep_performance", r.points)
                r.points.map { VitalReading(it.day, it.value, named[it.day] ?: it.source) } },
        format = { it.roundToInt().toString() },
    )
    "fitness_age" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_fitness_age_12383b4a),
        unit = "yrs",
        color = Palette.chargeColor,
        // The Today tile's own read (`CoreTile.history`), so the page states the tile's figure.
        readings = com.noop.core.CoreTile.history("fitness_age", from = "0000-01-01")
            .let { h -> h.days.zip(h.values) { day, value -> VitalReading(day, value, vm.activeStrapId) } },
        format = { it.roundToInt().toString() },
    )
    "vitality" -> VitalDetailModel(
        key = key,
        title = uiString(R.string.l10n_health_screen_vitality_be320b06),
        unit = "",
        color = Palette.metricPurple,
        // The Today tile's own read (`CoreTile.history`), so the page states the tile's figure.
        readings = com.noop.core.CoreTile.history("vitality", from = "0000-01-01")
            .let { h -> h.days.zip(h.values) { day, value -> VitalReading(day, value, vm.activeStrapId) } },
        format = { it.roundToInt().toString() },
    )
    // #1391: the VO₂max card (opt-in, #1393) taps through here. Like its sibling computed metrics
    // (fitness_age / vitality above), the weekly estimate is persisted under the "-noop" computed spine
    // (IntelligenceEngine writes "vo2max_est"), so its trend reads the COMPUTED union — not the raw
    // resolvedSeries the imported vitals use, which carries no vo2max_est. Without this case the tap-through
    // fell to the default and the trend chart was empty (the reported bug). Parity with iOS, which handles
    // `.vo2max` alongside `.fitnessAge` / `.vitality` and reads `exploreSeries("vo2max_est")`.
    "vo2max_est" -> {
        // The VO₂max every tile and card shows (`CoreTile.history("vo2max")`, the core's `MeasuredVO2`): an entered
        // test leads, then Health Connect and the strap's field tests. Until 2026-12-17 this page read the older
        // weekly estimate instead, so Today's tile said 46.0 and the page it opened 52.8 (tester report). The
        // estimate's own provenance does not apply to these readings, so they carry no estimator label.
        val context = vm.getApplication<android.app.Application>()
        val history = com.noop.core.CoreTile.history("vo2max", manualVO2 = com.noop.core.CoreTile.manualVO2(context),
                                                     from = "0000-01-01")
        VitalDetailModel(
            key = key,
            title = uiString(R.string.l10n_health_screen_vo2max_21214fb6),
            unit = "ml/kg",
            color = Palette.chargeColor,
            readings = history.days.zip(history.values) { day, value -> VitalReading(day, value, "") },
            // #1662: ONE decimal, matching the iOS catalog's `decimals: 1` for this key. Android rounded
            // to an integer, so a chart plotted at full precision sat under labels that could not move
            // with it: VO2max shifts well under 1 ml/kg between weekly points, so the line visibly sloped
            // while every read-out, the Min/Avg/Max row and the readings table all printed the same
            // number. #1664 made those text surfaces agree with each other; it could not make them agree
            // with the LINE, because the precision was too coarse to express what the line draws.
            format = { String.format(Locale.US, "%.1f", it) },
        )
    }
    "steps_est" -> {
        // #377: the Today Steps tile resolves a REAL step count FIRST — the WHOOP 5/MG on-device @57
        // counter (DailyMetric.steps) ?: imported Health Connect / Apple Health ?: the motion-model
        // estimate (TodayScreen: `day?.steps ?: importedStepsForDay ?: estimatedStepsForDay`). This
        // detail read the estimate ALONE, so a WHOOP 5.0 with a real count saw the estimate history —
        // clamped flat at StepsEstimateEngine.MAX_DAILY_STEPS = 60,000 when the motion fit over-shoots —
        // instead of its real steps. Resolve per day with the SAME precedence so the graph + Readings
        // match the card. iOS already routes this detail through the real "steps" metric (not the
        // estimate); this brings Android to parity. Real strap steps live in DailyMetric.steps; imported
        // steps in AppleDaily; the estimate in the "steps_est" series — three disjoint stores, so the
        // per-day `?:` chain never double-counts.
        val realResolved = vm.repo.resolvedSeries("steps", "my-whoop", "0000-00-00", "9999-99-99",
            strapDeviceId = vm.activeStrapId)
        val realNamed = daySources("steps", realResolved.points)
        val real = realResolved.points.asSequence()
            .filter { it.value.isFinite() && it.value >= 0.0 }
            .associateBy({ it.day }, { VitalReading(it.day, it.value, realNamed[it.day] ?: it.source) })
        val imported = LinkedHashMap<String, VitalReading>()
        for (r in vm.repo.appleDaily("apple-health", "0000-01-01", "9999-12-31") +
            vm.repo.appleDaily("health-connect", "0000-01-01", "9999-12-31")) {
            val s = r.steps
            if (s != null && s >= 0) imported.putIfAbsent(r.day, VitalReading(r.day, s.toDouble(), r.deviceId))
        }
        val estResolved = vm.repo.resolvedSeries("steps_est", "my-whoop", "0000-00-00", "9999-99-99",
            strapDeviceId = vm.activeStrapId)
        val estNamed = daySources("steps_est", estResolved.points)
        val est = estResolved.points.asSequence()
            .filter { it.value.isFinite() && it.value >= 0.0 }
            .associateBy({ it.day }, { VitalReading(it.day, it.value, estNamed[it.day] ?: it.source) })
        VitalDetailModel(
            key = key,
            title = uiString(R.string.l10n_health_screen_steps_cdde4f20),
            unit = uiString(R.string.steps_unit),
            color = Palette.metricCyan,
            // The wearer's steps source, as the core's `MetricResolver.resolvedSteps` layers it: the strap's count then
            // the estimate, the phone's alone, or (automatic) strap, phone, estimate.
            readings = when (com.noop.core.CorePrefs.stepsSource()) {
                "strap" -> mergeStepsReadings(real, emptyMap(), est)
                "phone" -> mergeStepsReadings(emptyMap(), imported, emptyMap())
                else -> mergeStepsReadings(real, imported, est)
            },
            format = { java.text.NumberFormat.getIntegerInstance().format(it.roundToInt()) },
        )
    }
    "active_kcal" -> {
        // #616: calories, like steps (#377), come from TWO disjoint stores — the on-device HR estimate
        // (DailyMetric.activeKcalEst, exposed by resolvedSeries("active_kcal")) and imported Apple/Health-
        // Connect active energy (AppleDaily.activeKcal, where Health Connect writes it — NOT an active_kcal
        // metricSeries row). Reading imports ALONE opened an empty / HealthConnect-only detail for a WHOOP
        // 5.0 user whose calories are on-device, and disagreed with the Key-Metrics tile. Resolve per day
        // IMPORTED-FIRST (the phone's activeKcal, else NOOP's on-device estimate) — matching the tile + card
        // so the chart + Readings agree, while keeping every imported day in the union.
        val realResolved = vm.repo.resolvedSeries("active_kcal", "my-whoop", "0000-00-00", "9999-99-99",
            strapDeviceId = vm.activeStrapId)
        val realNamed = daySources("active_kcal", realResolved.points)
        val real = realResolved.points.associateBy({ it.day }, { VitalReading(it.day, it.value, realNamed[it.day] ?: it.source) })
        val imported = LinkedHashMap<String, VitalReading>()
        for (r in vm.repo.appleDaily("apple-health", "0000-01-01", "9999-12-31") +
            vm.repo.appleDaily("health-connect", "0000-01-01", "9999-12-31")) {
            val k = r.activeKcal
            if (k != null && k > 0) imported.putIfAbsent(r.day, VitalReading(r.day, k, r.deviceId))
        }
        VitalDetailModel(
            key = key,
            title = uiString(R.string.l10n_health_screen_active_energy_2d3288f9),
            unit = "kcal",
            color = Palette.metricAmber,
            readings = mergeReadings(imported, real),   // imported wins its day, else on-device estimate
            format = { it.roundToInt().toString() },
        )
    }
    else -> null
}

// MARK: - Empty state

/** The core's name for the metric of a vital page, where it can say why there is no value (iOS `Metric(catalogKey:)`). */
private fun vitalStateMetric(key: String): String? = when (key) {
    "hrv" -> "hrv"
    "rhr" -> "restingHeartRate"
    "resp" -> "breathing"
    "skin" -> "skinTemperature"
    "spo2" -> "bloodOxygen"
    "sleep", "rest" -> "sleep"
    "strain" -> "effort"
    "recovery" -> "charge"
    else -> null
}
