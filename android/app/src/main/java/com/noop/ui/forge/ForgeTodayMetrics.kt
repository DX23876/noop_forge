package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.analytics.SkinTempDisplay
import com.noop.core.CoreCoach
import com.noop.core.CoreEnergyDetail
import com.noop.core.CoreRead
import com.noop.core.CoreTile
import com.noop.ui.KeyMetric
import com.noop.ui.KeyMetricPrefs
import com.noop.ui.TemperatureUnit
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import com.noop.ui.UnitFormatter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.util.Locale
import kotlin.math.roundToInt

/** Text at or above this scale draws one tile per row, as iOS does at the accessibility sizes. */
private const val LARGE_TEXT_SCALE = 1.5f

/**
 * The detailed tile's line (`LiquidTodayView.windowedSpark`): the points inside the window, or, when that cannot
 * draw a line, the last [maxPoints] measurements of the whole series, so a sparse series such as weight never
 * leaves a tile empty while its number shows.
 */
internal fun windowedSpark(points: List<Pair<String, Double>>, cutoff: String, maxPoints: Int): List<Double> {
    val windowed = points.filter { it.first >= cutoff }
    if (windowed.size >= 2) return windowed.map { it.second }
    return points.takeLast(maxPoints).map { it.second }
}

/** One tile's figures: the value, its unit, and the change against the week before. */
internal class KeyTile(val value: String?, val unit: String?, val delta: String? = null,
                      /** The date under an older figure, or why there is none (`CoreTile.Reading.line`). */
                      val note: String? = null)

/**
 * Fork (DX23876), Android parity: Key Metrics after the Liquid `keyMetricsSection`. The tiles are the editor's
 * selection in its order (`today.keyMetrics`); an untouched selection drops a tile without a value, a chosen one
 * keeps it as "—" after the others. Two tiles per row unless chosen otherwise, one at the largest text sizes; a
 * lone last tile in two columns takes the full row. Detailed tiles draw the metric's trend over the chosen window.
 */
@Composable
internal fun ForgeKeyMetrics(model: TodayModel?, revision: Int, onOpenTarget: (TileTarget) -> Unit, onEdit: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    val selection = remember(revision) { TodayLayoutDefaults.keyMetricSelection(KeyMetricPrefs.enabledRaw(context)) }
    val detailed = remember(revision) { KeyMetricPrefs.detailed(context) }
    val windowDays = remember(revision) { KeyMetricPrefs.detailWindowDays(context) }
    val columns = TodayLayoutDefaults.keyMetricsColumns(
        remember(revision) { KeyMetricPrefs.storedColumns(context) },
        largeText = LocalDensity.current.fontScale >= LARGE_TEXT_SCALE,
    )
    val keyTiles = rememberKeyTiles(model, selection.metrics, detailed, windowDays)
    val tiles = keyTiles.tiles
    val sparks = keyTiles.sparks
    val ordered = TodayLayoutDefaults.arrangedKeyMetrics(selection) { tiles.getValue(it).value != null }

    val noData = stringResource(R.string.forge_no_data)
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
        val editLabel = stringResource(R.string.forge_lay_edit_key_metrics)
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.forge_key_metrics), style = Forge.type.overline, color = colors.textSecondary,
                 modifier = Modifier.weight(1f))
            // The window label only while detailed tiles draw a trend; otherwise nothing here shows one.
            if (detailed) {
                Text(stringResource(when (windowDays) {
                    7 -> R.string.forge_lay_7_day_trend
                    30 -> R.string.forge_lay_30_day_trend
                    else -> R.string.forge_lay_14_day_trend
                }), style = Forge.type.caption, color = colors.textTertiary, modifier = Modifier.padding(end = ForgeMetrics.space3))
            }
            Text(stringResource(R.string.forge_lay_edit), style = Forge.type.overline, color = colors.accent,
                 modifier = Modifier.clickable(role = Role.Button, onClick = onEdit).padding(ForgeMetrics.space2)
                     .semantics { contentDescription = editLabel })
        }
        val spansLast = columns == 2 && ordered.size % 2 == 1
        val gridded = if (spansLast) ordered.dropLast(1) else ordered
        @Composable
        fun Tile(metric: KeyMetric, modifier: Modifier) {
            val t = tiles.getValue(metric)
            val tint = metric.tileTint()
            val tap = Modifier.clickable(role = Role.Button) { onOpenTarget(TileTargets.measure(TileTargets.shownMeasure(metric.raw))) }
            MetricTile(metric.icon, tint, metric.tileLabel(), t.value, t.unit, t.note ?: noData, modifier.then(tap), t.delta, dated = t.note,
                       below = sparks[metric]?.let { values -> @Composable {
                           KeyTileSpark(values, forgeLineTint(ForgeTab.Today, tint), lineWidth = 1.5.dp) } })
        }
        gridded.chunked(columns).forEach { row ->
            Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                row.forEach { Tile(it, Modifier.weight(1f).fillMaxHeight()) }
                repeat(columns - row.size) { Box(Modifier.weight(1f)) }
            }
        }
        if (spansLast) Tile(ordered.last(), Modifier.fillMaxWidth())
    }
}

/**
 * The tiles' figures and, for detailed tiles, their trend lines: one reading for Key Metrics and Today's widgets.
 * [read] is false until the day and its latest values have come back once (W2-7): an empty tile is loading until then.
 */
internal class KeyTiles(val tiles: Map<KeyMetric, KeyTile>, val sparks: Map<KeyMetric, List<Double>>,
                        val read: Boolean = true,
                        /** What each tile stands on, a mass already in the wearer's unit. */
                        val histories: Map<KeyMetric, CoreTile.History> = emptyMap())

/**
 * Reads every [KeyMetric]'s tile for [model]'s day: the value, unit, change against the week before and where a tap
 * goes, plus the trend over [windowDays] for the [metrics] chosen while [detailed].
 *
 * A figure and its day come from the core's one reading of the measure (`CoreTile.history`, `TileReading`), which the
 * page behind the tile reads too. Until 2026-12-27 a tile filled a missing day by itself with the newest value of the
 * last sixty days and wrote no date under it, and the strap's own blood oxygen, which stands in no daily row, never
 * reached it at all.
 */
@Composable
internal fun rememberKeyTiles(model: TodayModel?, metrics: Collection<KeyMetric>, detailed: Boolean,
                              windowDays: Int): KeyTiles {
    val context = LocalContext.current
    // The logical day, as Today's own date (#144): past midnight the evening's row is still today's.
    val date = model?.date ?: com.noop.ui.logicalDayNow()
    val units = remember { UnitPrefs.system(context) }
    val skinTempPreferred = remember { UnitPrefs.skinTempPreferred(context) }   // #1846
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    // Every figure below opens on what it was when the tab was last shown (`produceCachedState`).
    val tilesKey = "tiles.$date.${metrics.joinToString(",")}.$units.${skinTempPreferred.raw}"
    val histories by produceCachedState<Map<KeyMetric, CoreTile.History>>("$tilesKey.read", emptyMap(),
                                                                          date, metrics, coreRevision) {
        withContext(Dispatchers.IO) {
            metrics.associateWith { m -> keyMetricHistory(context, m, date.toString(), skinTempPreferred.raw, units) }
        }
    }
    val sparks by produceCachedState<Map<KeyMetric, List<Double>>>("$tilesKey.sparks.$detailed.$windowDays", emptyMap(),
                                                                    date, metrics, detailed, windowDays, histories, coreRevision) {
        if (!detailed) emptyMap() else withContext(Dispatchers.IO) {
            val cutoff = date.minusDays(windowDays - 1L).toString()
            histories.mapNotNull { (m, h) ->
                val points = h.days.zip(h.values)
                // Two points in the window draw a line. Only a sparser series is read back to its first day, so that
                // it can fall back to its latest measurements.
                val source = if (points.count { it.first >= cutoff } >= 2 || m == KeyMetric.CALORIES) points else
                    keyMetricHistory(context, m, date.toString(), skinTempPreferred.raw, units, from = "1970-01-01")
                        .let { it.days.zip(it.values) }
                windowedSpark(source, cutoff, windowDays).takeIf { it.size >= 2 }?.let { m to it }
            }.toMap()
        }
    }
    // Until the readings are here the day's own row says what it can; it is the same day the readings will name.
    val day = model?.day
    val base = model?.baselines.orEmpty()
    val effortFormat = rememberEffortFormat()
    val fahrenheit = remember { UnitPrefs.temperature(context) == TemperatureUnit.FAHRENHEIT }
    val whole = remember { java.text.NumberFormat.getIntegerInstance(Locale.getDefault()) }
    fun value(metric: KeyMetric, fromRow: Double?): Double? = histories[metric].let { if (it?.reading == null) fromRow else it.reading.value }
    fun note(metric: KeyMetric): String? = histories[metric]?.reading?.line
    val tiles: Map<KeyMetric, KeyTile> = KeyMetric.entries.associateWith { metric ->
        val note = note(metric)
        when (metric) {
            KeyMetric.CHARGE -> value(metric, day?.charge).let { v ->
                KeyTile(v?.roundToInt()?.toString(), "%", deltaText(v, base[CoreRead.Metric.Charge], 0), note = note) }
            KeyMetric.EFFORT -> KeyTile(value(metric, day?.effort)?.let(effortFormat), null, note = note)
            KeyMetric.REST -> value(metric, day?.rest).let { v ->
                KeyTile(v?.roundToInt()?.toString(), "%", deltaText(v, base[CoreRead.Metric.Rest], 0), note = note) }
            KeyMetric.HRV -> value(metric, day?.hrv).let { v ->
                KeyTile(v?.roundToInt()?.toString(), stringResource(R.string.forge_unit_ms), deltaText(v, base[CoreRead.Metric.Hrv], 0), note = note) }
            KeyMetric.RESTING_HR -> value(metric, day?.restingHr?.toDouble()).let { v ->
                KeyTile(v?.roundToInt()?.toString(), stringResource(R.string.forge_unit_bpm),
                        deltaText(v, base[CoreRead.Metric.RestingHr], 0), note = note) }
            KeyMetric.BLOOD_OXYGEN -> KeyTile(value(metric, day?.spo2)?.roundToInt()?.toString(), "%", note = note)
            KeyMetric.RESPIRATORY -> value(metric, day?.respRate).let { v ->
                KeyTile(v?.let(com.noop.ui.VitalNumber::breathing), stringResource(R.string.forge_sl_per_min),
                        deltaText(v, base[CoreRead.Metric.RespRate], 1), note = note) }
            KeyMetric.STEPS -> KeyTile(value(metric, day?.steps?.toDouble())?.let { whole.format(kotlin.math.round(it).toLong()) }, null, note = note)
            KeyMetric.WEIGHT -> KeyTile(value(metric, null)?.let { "%.1f".format(it) }, UnitFormatter.massUnit(units), note = note)
            KeyMetric.CALORIES -> KeyTile(value(metric, null)?.let { whole.format(kotlin.math.round(it).toLong()) }, "kcal", note = note)
            // The wrist temperature where the night measured one, the ±baseline move where it did not, and the wearer's
            // own choice of which to try first (`SkinTempDisplay.leadReading`, #1844/#1846), decided by the newest night.
            KeyMetric.SKIN_TEMP -> {
                val lead = histories[metric]?.let { h ->
                    SkinTempDisplay.Kind.fromRaw(h.skinKind)?.let { kind -> h.reading?.value?.let { SkinTempDisplay.Reading(it, kind) } }
                } ?: if (histories[metric]?.reading != null) null
                     else SkinTempDisplay.leadReading(absC = day?.skinTempAbs, devC = day?.skinTempDev, prefer = skinTempPreferred)
                // The figure and its unit apart, as every other tile has them (iOS's `leadFigure` and `leadUnit`): a card
                // that prints "usually ..." beside the tile needs the scale's unit as a unit, not baked into the value.
                KeyTile(lead?.let { SkinTempDisplay.numberString(it.value, it.kind, fahrenheit) },
                        lead?.let { SkinTempDisplay.unitSymbol(it.kind, fahrenheit) }, note = note)
            }
        }
    }
    // Read once the day and its readings are here (`ForgeLoadPhase`).
    return KeyTiles(tiles, sparks, read = model != null && ForgeTabCache.isRead("$tilesKey.read"), histories = histories)
}

/**
 * What a measure's tile and its page stand on, by catalogue key. Active energy comes with the days no health store
 * counted filled from the energy model, as the iPhone's does; everything else is the core's plain route. Blocking.
 */
internal suspend fun measureHistory(context: android.content.Context, key: String, today: String? = null, from: String? = null): CoreTile.History =
    if (key == "active_kcal") CoreEnergyDetail.activeHistory(context, dismissedTrainingWorkouts(context), today, from)
    else CoreTile.history(key, manualVO2 = CoreTile.manualVO2(context), from = from, today = today)

/** What a Key Metric's tile stands on for [today], by the core's route for the measure. Blocking. */
internal suspend fun keyMetricHistory(context: android.content.Context, metric: KeyMetric, today: String, skinTempPrefer: String,
                             units: UnitSystem, from: String? = null): CoreTile.History = runCatching {
    // The day's whole burn, as the Energy page behind the tile has it; that page knows today's alone.
    if (metric == KeyMetric.CALORIES) {
        if (today != com.noop.ui.logicalDayNow().toString()) return@runCatching CoreTile.History.none
        return@runCatching CoreEnergyDetail.read(context, today, "sevenDay", dismissedTrainingWorkouts(context))?.tile ?: CoreTile.History.none
    }
    val history = CoreTile.history(metric.catalogKey(), skinTempPrefer, from = from, today = today)
    if (metric == KeyMetric.WEIGHT) history.inMass(units) else history
}.getOrDefault(CoreTile.History.none)

/**
 * A metric's trend page over the screen, from a Key Metric tile or a hero ring ([metric] null while closed), with
 * "Ask coach" handing the page to the chat, which then opens in its place.
 */
@Composable
internal fun ForgeMetricDetail(metric: CoreRead.Metric?, viewModel: com.noop.ui.AppViewModel,
                               /** The single-metric page's own key, for a measure without a [CoreRead.Metric]. */
                               vital: String? = null, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val colors = Forge.colors
    var coachOpen by remember { mutableStateOf(false) }
    if (metric != null || vital != null) {
        // "Ask coach" while the coach is on: the metric goes to the chat, which opens in place of the trend page.
        // Hidden without data access or its purposes, as iOS hides its card buttons: a card read sends the card's
        // figures, and the shared coach would drop a read its purposes do not cover without a word.
        val coachOn = com.noop.ui.NoopPrefs.coachEnabled(context) && com.noop.ai.AiKeyStore.readConsent(context)
        var purposesOn by remember { mutableStateOf(false) }
        LaunchedEffect(coachOn) { purposesOn = coachOn && withContext(Dispatchers.IO) { CoreCoach.cardAllowed() } }
        val ask: ((String, String) -> Unit)? = if (!coachOn || !purposesOn) null
            else { title, summary -> com.noop.ui.CoachHandoff.pendingCard = title to summary; onDismiss(); coachOpen = true }
        // As iOS's measure tiles open `TabRoute.metricSourced`: a measure the single-metric page knows opens that page,
        // the one Health's vital tiles open; the three scores keep their trend page.
        val vitalKey = vital ?: when (metric) {
            CoreRead.Metric.Hrv -> "hrv"
            CoreRead.Metric.RestingHr -> "rhr"
            CoreRead.Metric.RespRate -> "resp"
            CoreRead.Metric.Spo2 -> "spo2"
            CoreRead.Metric.Steps -> "steps_est"
            CoreRead.Metric.SleepMinutes -> "sleep"
            CoreRead.Metric.SkinTemp, CoreRead.Metric.SkinTempAbs -> "skin"
            CoreRead.Metric.Charge, CoreRead.Metric.Effort, CoreRead.Metric.Rest, null -> null
        }
        if (vitalKey != null) {
            ForgeOverlayPage(onDismiss = onDismiss) {
                ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                    Hosted(null, onBack = onDismiss) { com.noop.ui.VitalDetailScreen(viewModel, vitalKey, ask) }
                }
            }
        } else ForgeOverlayPage(onDismiss = onDismiss) {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                when (metric) {
                    CoreRead.Metric.Charge -> ForgeMetricTrendPage(metric, R.string.forge_charge, "%", colors.charge, true, ask, onDismiss)
                    CoreRead.Metric.Effort -> ForgeMetricTrendPage(metric, R.string.forge_effort, "", colors.effort, true, ask, onDismiss)
                    CoreRead.Metric.Rest -> ForgeMetricTrendPage(metric, R.string.forge_rest, "%", colors.rest, true, ask, onDismiss)
                    else -> Unit
                }
            }
        }
    }
    if (coachOpen) {
        ForgeOverlayPage(onDismiss = { coachOpen = false }) {
            ForgeSceneBackdrop(ForgeBackdrop.Sky) {
                ForgeCoachDestination(stringResource(R.string.nav_coach), onBack = { coachOpen = false }, onOpen = {})
            }
        }
    }
}

/** The tile's own short label, as iOS's `ktileFor` writes it ("Rest HR", "SpO₂"); the editor keeps the long names. */
@Composable
internal fun KeyMetric.tileLabel(): String = when (this) {
    KeyMetric.RESTING_HR -> stringResource(R.string.forge_tile_rest_hr)
    KeyMetric.RESPIRATORY -> stringResource(R.string.forge_breathing)
    KeyMetric.BLOOD_OXYGEN -> "SpO₂"
    else -> stringResource(titleRes)
}

/** The tile's tint as iOS's `ktileFor` gives it: colour on the icon and the bar only. */
@Composable
internal fun KeyMetric.tileTint(): Color = when (this) {
    KeyMetric.HRV, KeyMetric.BLOOD_OXYGEN -> ForgeTokens.StrandPalette.metricCyan.resolve()
    KeyMetric.RESTING_HR -> ForgeTokens.StrandPalette.metricRose.resolve()
    KeyMetric.STEPS -> Forge.colors.charge
    KeyMetric.WEIGHT -> ForgeTokens.StrandPalette.metricAmber.resolve()
    KeyMetric.CALORIES -> ForgeTokens.StrandPalette.energyHighlight.resolve()
    else -> tint()
}

/**
 * The trend line of a glance tile (iOS `TileTrendLine.eased`): each day leans on its neighbours and the days are joined
 * by a curve, so thirty values in a narrow tile show a direction instead of a saw blade. The ends stay exact.
 */
internal fun easedTrend(values: List<Double>): List<Double> {
    if (values.size < 5) return values
    var days = values
    repeat(2) {
        val last = days
        days = last.mapIndexed { i, v -> if (i == 0 || i == last.lastIndex) v else (last[i - 1] + 2 * v + last[i + 1]) / 4 }
    }
    val steps = 4
    val line = ArrayList<Double>(days.size * steps).apply { add(days[0]) }
    for (i in 0 until days.lastIndex) {
        val before = days[maxOf(i - 1, 0)]; val from = days[i]; val to = days[i + 1]
        val after = days[minOf(i + 2, days.lastIndex)]
        for (step in 1..steps) {
            val t = step.toDouble() / steps
            val bend = (2 * before - 5 * from + 4 * to - after) * t * t + (3 * from - before - 3 * to + after) * t * t * t
            line.add(if (step == steps) to else 0.5 * (2 * from + (to - before) * t + bend))
        }
    }
    return line
}

/**
 * A detailed tile's trend: the window's values as one line, scaled to their own range, with the latest point marked
 * as iOS's tile sparkline marks it. Inset by the stroke and the dot, so peaks and the last point are drawn whole
 * instead of cut by the canvas edge. [height] is 22 dp in three columns, 28 dp otherwise, as on iOS.
 */
@Composable
internal fun KeyTileSpark(raw: List<Double>, tint: Color, height: androidx.compose.ui.unit.Dp = 28.dp,
                          lineWidth: androidx.compose.ui.unit.Dp = 2.5.dp) {
    val values = remember(raw) { easedTrend(raw) }
    Canvas(Modifier.fillMaxWidth().height(height)) {
        val lo = values.min(); val hi = values.max()
        val span = (hi - lo).takeIf { it > 0 } ?: 1.0
        val pad = 3.dp.toPx()
        val w = size.width - 2 * pad; val h = size.height - 2 * pad
        val step = w / (values.size - 1)
        fun at(i: Int, v: Double) = androidx.compose.ui.geometry.Offset(pad + i * step, pad + h - ((v - lo) / span).toFloat() * h)
        drawPath(monotonePath(values.mapIndexed { i, v -> at(i, v) }), androidx.compose.ui.graphics.Brush.horizontalGradient(listOf(tint.copy(alpha = 0.3f), tint)), style = Stroke(width = lineWidth.toPx(), cap = StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
        drawCircle(tint, radius = 2.5.dp.toPx(), center = at(values.lastIndex, values.last()))
    }
}
