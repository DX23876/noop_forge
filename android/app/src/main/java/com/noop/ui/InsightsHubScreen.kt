package com.noop.ui

import com.noop.R
import androidx.compose.ui.res.stringResource
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Coffee
import androidx.compose.material.icons.filled.LocalBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.noop.analytics.DoseCurvePoint
import com.noop.analytics.DoseResponse
import com.noop.analytics.DosedBehavior
import com.noop.core.CoreJournal
import com.noop.analytics.ScoreConfidence
import com.noop.data.DailyMetric
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

// MARK: - Insights Hub (v5)
//
// The headline n-of-1 "what actually moves YOUR recovery" surface — the Compose twin of
// Strand/Screens/InsightsHubView.swift. Two halves, both pure association on the user's
// own logged days, never advice / cause / diagnosis:
//
//  1. WHAT MOVES YOUR CHARGE — the stored journal comparisons from the core. Each row keeps the
//     strongest honest lag ({0,+1,+2}) so it reads "shows up the next morning"; carries the
//     sign-aware sentence, with/without means, a lead/lag chip, the effect-size word, and a
//     Solid / Building / Calibrating confidence pill (not a bare "significant" stamp).
//
//  2. ALCOHOL / CAFFEINE DOSE-RESPONSE — the core's personal dose curve that SHRINKS
//     toward a documented population prior until enough nights accrue. Plots the shrunk curve,
//     states "each extra drink ≈ −N for you" (honest when prior-dominated, or when YOUR data
//     contradicts the prior), and an evening "damage forecast" — "a 2nd drink tonight ≈ −X
//     Charge tomorrow" — driven by a small dose stepper on the latest Charge. Never a nudge
//     to drink or abstain.
//
// SELF-CONTAINED: owns its own InsightsHubViewModel, which reads what the daily analysis pass stored
// in the shared core (journal.effects, journal.dose). No maths here.

@Composable
fun InsightsHubScreen(vm: AppViewModel) {
    val days by vm.recentDays.collectAsState()
    val hub = remember { InsightsHubViewModel() }
    val state by hub.state.collectAsState()

    // Re-derive whenever the cached days change underneath (journal + dose are read via repo).
    val context = androidx.compose.ui.platform.LocalContext.current
    androidx.compose.runtime.LaunchedEffect(days) { hub.load(context.applicationContext, vm, days) }

    var outcome by remember { mutableStateOf(InsightsOutcome.Recovery) }
    val ranked = remember(state, outcome) { hub.rankFor(state, outcome) }

    // PERF (#707): lazy scaffold — each section (and its standalone Spacer, a real child of the eager
    // `spacedBy(20.dp)` Column) becomes one `item { }`, so the LazyColumn's matching `spacedBy(20.dp)`
    // reproduces identical spacing and only on-screen sections compose + are semantics-walked.
    LazyScreenScaffold(title = uiString(R.string.l10n_insights_hub_screen_insights_b4510362), subtitle = "Patterns in your own data: association, not cause.") {
        if (!state.loaded) {
            item {
            NoopCard {
                Text(uiString(R.string.l10n_insights_hub_screen_reading_your_journal_and_outcomes_4a59af69), style = NoopType.subhead, color = Palette.textTertiary)
            }
            }
            return@LazyScreenScaffold
        }

        // --- What moves your Charge -------------------------------------------
        item { MoversSection(outcome = outcome, onOutcome = { outcome = it }, ranked = ranked) }

        item { Spacer(Modifier.height(Metrics.sectionGap - 20.dp)) }

        // --- Dose-response (alcohol / caffeine) -------------------------------
        item { DoseSection(state.doseCards) }

        item { Spacer(Modifier.height(Metrics.sectionGap - 20.dp)) }

        // --- Method / honesty note --------------------------------------------
        item {
        NoopCard {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Overline("How to read this", color = Palette.textTertiary)
                Text(
                    uiString(R.string.l10n_insights_hub_screen_everything_here_is_a_pattern_in_ed2162a6),
                    style = NoopType.footnote,
                    color = Palette.textTertiary,
                )
            }
        }
        }
    }
}

// MARK: - What moves your Charge

@Composable
private fun MoversSection(
    outcome: InsightsOutcome,
    onOutcome: (InsightsOutcome) -> Unit,
    ranked: List<InsightsHubViewModel.Mover>,
) {
    Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
        // Header then the outcome selector on its own row below it — on a ~360dp phone the pill
        // control can't share a row with the weighted header without compressing (matches macOS).
        SectionHeader(
            stringResource(R.string.forge_ih_what_moves, outcome.outcomeName),
            overline = stringResource(R.string.forge_ih_ranked),
        )
        SegmentedPillControl(
            items = InsightsOutcome.entries.toList(),
            selection = outcome,
            label = { it.label },
            onSelect = onOutcome,
        )

        if (ranked.isEmpty()) {
            NoopCard {
                Text(
                    uiString(R.string.l10n_insights_hub_screen_not_enough_overlap_between_your_journal_0ebdd7a2, outcome.outcomeName),
                    style = NoopType.subhead,
                    color = Palette.textTertiary,
                )
            }
        } else {
            // Fade + rise the ranked mover cards in sequence (mirrors iOS .staggeredAppear(index:)).
            ranked.forEachIndexed { i, r ->
                Box(modifier = Modifier.staggeredAppear(i)) { MoverCard(r, outcome) }
            }
        }
    }
}

@Composable
private fun MoverCard(r: InsightsHubViewModel.Mover, outcome: InsightsOutcome) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val e = r.row
    val delta = e.shownDelta ?: 0.0
    val clear = e.stage == "clear"
    val movedGood: Boolean? = when {
        delta == 0.0 -> null
        else -> (delta > 0) == outcome.higherIsBetter
    }
    val tone: StrandTone = when (movedGood) {
        null -> StrandTone.Neutral
        true -> StrandTone.Positive
        false -> if (clear) StrandTone.Critical else StrandTone.Warning
    }
    val tintColor = tone.color
    val arrow = if (delta > 0) "↑" else if (delta < 0) "↓" else "→"
    val deltaText = "$arrow ${String.format(Locale.US, "%.1f", abs(delta))}"
    val confidence = when (e.stage) {
        "clear" -> ScoreConfidence.SOLID
        "tendency" -> ScoreConfidence.BUILDING
        else -> ScoreConfidence.CALIBRATING
    }
    val cohensD = e.cohensD ?: 0.0

    NoopCard(tint = outcome.domain.color) {
        Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            // Header: behaviour name + lead/lag chip + confidence pill.
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Row(
                    modifier = Modifier.weight(1f),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .clip(CircleShape)
                            .drawBehind { drawCircle(tintColor) },
                    )
                    Text(
                        r.name,
                        style = NoopType.headline,
                        color = Palette.textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                StatePill(JournalEffectText.lag(context, e.lag), tone = StrandTone.Accent, showsDot = false)
                Spacer(Modifier.width(6.dp))
                ConfidencePill(confidence)
            }

            Text(JournalEffectText.line(context, e) { r.name }, style = NoopType.body, color = Palette.textSecondary)

            // With / without means as uniform StatTiles.
            Row(horizontalArrangement = Arrangement.spacedBy(Metrics.gap)) {
                StatTile(
                    modifier = Modifier.weight(1f),
                    label = uiString(R.string.l10n_insights_hub_screen_with_564f8c6e),
                    value = e.meanWith?.let { outcome.format(it) } ?: "—",
                    caption = "n = ${e.nWith}",
                    accent = tintColor,
                    delta = deltaText,
                    deltaColor = tintColor,
                )
                StatTile(
                    modifier = Modifier.weight(1f),
                    label = uiString(R.string.l10n_insights_hub_screen_without_cb735356),
                    value = e.meanWithout?.let { outcome.format(it) } ?: "—",
                    caption = "n = ${e.nWithout}",
                    accent = Palette.textPrimary,
                )
            }

            HorizontalDivider(color = Palette.hairline)

            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Overline("Effect size", modifier = Modifier.weight(1f))
                Text(
                    String.format(Locale.US, "d = %.2f", cohensD),
                    style = NoopType.captionNumber,
                    color = tintColor,
                )
                Spacer(Modifier.width(6.dp))
                Text(effectMagnitudeWord(cohensD), style = NoopType.caption, color = Palette.textTertiary)
            }
        }
    }
}

// MARK: - Dose-response

@Composable
private fun DoseSection(cards: List<DoseCardData>) {
    Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
        SectionHeader(stringResource(R.string.forge_ih_dose_response), overline = stringResource(R.string.forge_ih_curve))
        if (cards.isEmpty()) {
            NoopCard {
                Text(
                    uiString(R.string.l10n_insights_hub_screen_log_alcohol_or_late_caffeine_with_dec9dadf),
                    style = NoopType.subhead,
                    color = Palette.textSecondary,
                )
            }
        } else {
            // Fade + rise the dose-response cards in sequence (mirrors iOS .staggeredAppear(index:)).
            cards.forEachIndexed { i, card ->
                Box(modifier = Modifier.staggeredAppear(i)) { DoseResponseCard(card) }
            }
        }
    }
}

@Composable
private fun DoseResponseCard(card: DoseCardData) {
    val r = card.response
    val domain = if (card.outcomeName == "HRV") DomainTheme.Rest else DomainTheme.Charge
    // The evening preview dose, defaulting to a 2nd drink so the headline reads as a 2nd-drink forecast.
    var previewDose by remember(card.id) { mutableStateOf(2) }

    NoopCard(tint = domain.color) {
        Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            // Header.
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Icon(card.icon, contentDescription = null, tint = domain.color, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text(card.title, style = NoopType.headline, color = Palette.textPrimary, modifier = Modifier.weight(1f))
                ConfidencePill(r.confidence)
            }

            Text(r.sentence(), style = NoopType.body, color = Palette.textSecondary)

            // The prior-shrunk curve.
            DoseCurveChart(
                points = r.curve,
                accent = domain.color,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(132.dp)
                    .clearAndSetSemantics { contentDescription = curveDescription(card, r) },
            )

            if (r.priorDominated) {
                HonestyBanner(
                    "Based mostly on typical patterns, not yet yours. Log a few more " +
                        "${card.unitLabel.lowercase(Locale.US)} days and this becomes yours.",
                    accent = Palette.textTertiary,
                )
            } else if (r.contradictsPrior) {
                HonestyBanner(
                    "In your data so far, this doesn’t move your ${card.outcomeName} the way it typically does.",
                    accent = Palette.statusPositive,
                )
            }

            HorizontalDivider(color = Palette.hairline)

            DamageForecast(card, previewDose = previewDose, onPreviewDose = { previewDose = it }, domain = domain)
        }
    }
}

@Composable
private fun DamageForecast(
    card: DoseCardData,
    previewDose: Int,
    onPreviewDose: (Int) -> Unit,
    domain: DomainTheme,
) {
    val r = card.response
    val fromDose = 1
    val delta = r.delta(fromDose, previewDose)
    val projected = card.latestOutcome?.let { max(0.0, min(card.outcomeCeiling, it + delta)) }
    val stepLabel = if (previewDose <= 1) "no extra" else card.stepLabel(previewDose)

    Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
        // Overline then the dose stepper on its own row — the choices (0…max+) overflow a ~360dp
        // phone if they share a row with the overline (matches the macOS fix).
        Overline(card.forecastOverline, modifier = Modifier.fillMaxWidth())
        SegmentedPillControl(
            items = card.doseChoices,
            selection = previewDose,
            label = { card.doseChoiceLabel(it) },
            onSelect = onPreviewDose,
        )

        Text(
            forecastSentence(card, previewDose, delta, stepLabel),
            style = NoopType.subhead,
            color = Palette.textSecondary,
        )

        Row(horizontalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            StatTile(
                modifier = Modifier.weight(1f),
                label = uiString(R.string.l10n_insights_hub_screen_per_extra_card_unitnoun_a92a5e91, card.unitNoun),
                value = signed(r.perUnit, card.outcomeSuffix),
                caption = if (r.priorDominated) "typical" else "your data",
                accent = if (r.perUnit < 0) Palette.statusCritical else Palette.statusPositive,
            )
            StatTile(
                modifier = Modifier.weight(1f),
                label = uiString(R.string.l10n_insights_hub_screen_tomorrow_s_card_outcomename_ad70b7f9, card.outcomeName),
                value = projected?.let { "${it.roundToInt()}${card.outcomeSuffix}" } ?: "—",
                caption = if (projected != null) "projected · $stepLabel" else "needs a recent day",
                accent = domain.color,
            )
        }
    }
}

@Composable
private fun HonestyBanner(text: String, accent: Color) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .background(Palette.surfaceInset)
            .padding(10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Box(modifier = Modifier.size(8.dp).clip(CircleShape).drawBehind { drawCircle(accent) })
        Text(text, style = NoopType.footnote, color = Palette.textSecondary)
    }
}

/** The confidence-lifecycle pill: Solid (positive/gold) / Building (accent) / Calibrating (neutral). */
@Composable
private fun ConfidencePill(c: ScoreConfidence) {
    val (label, tone) = when (c) {
        ScoreConfidence.SOLID -> "Solid" to StrandTone.Positive
        ScoreConfidence.BUILDING -> "Building" to StrandTone.Accent
        ScoreConfidence.CALIBRATING -> "Calibrating" to StrandTone.Neutral
    }
    StatePill(label, tone = tone, showsDot = false)
}

// MARK: - Dose curve chart
//
// A compact line+area chart of the prior-shrunk curve: dose on x (0…max), modelled outcome
// DELTA on y, symmetric around a dashed zero line so the sign reads honestly. Drawn with the
// Compose Canvas idiom so it sits in the design system with no extra dependency.

@Composable
private fun DoseCurveChart(points: List<DoseCurvePoint>, accent: Color, modifier: Modifier = Modifier) {
    val zeroColor = Palette.hairlineStrong
    Canvas(modifier = modifier) {
        if (points.isEmpty()) return@Canvas
        val w = size.width
        val h = size.height
        val maxAbs = max(1.0, points.maxOf { abs(it.outcomeDelta) })
        fun yFor(d: Double): Float {
            val t = (d / maxAbs + 1) / 2          // 0 (most negative) … 1 (most positive)
            return (h - t * h).toFloat()
        }
        val n = max(1, points.size - 1)
        fun xFor(i: Int): Float = i.toFloat() / n * w
        val zeroY = yFor(0.0)

        // Zero baseline (dashed).
        drawLine(
            color = zeroColor,
            start = Offset(0f, zeroY),
            end = Offset(w, zeroY),
            strokeWidth = 1f,
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(6f, 6f)),
        )

        // Filled area between the curve and the zero line.
        val area = Path().apply {
            moveTo(xFor(0), zeroY)
            points.forEachIndexed { i, pt -> lineTo(xFor(i), yFor(pt.outcomeDelta)) }
            lineTo(xFor(points.size - 1), zeroY)
            close()
        }
        drawPath(
            area,
            brush = Brush.verticalGradient(listOf(accent.copy(alpha = 0.22f), accent.copy(alpha = 0.03f))),
        )

        // The curve line.
        val line = Path().apply {
            points.forEachIndexed { i, pt ->
                val x = xFor(i)
                val y = yFor(pt.outcomeDelta)
                if (i == 0) moveTo(x, y) else lineTo(x, y)
            }
        }
        drawPath(line, color = accent, style = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round))

        // Dose markers.
        points.forEachIndexed { i, pt ->
            drawCircle(accent, radius = 2.5.dp.toPx(), center = Offset(xFor(i), yFor(pt.outcomeDelta)))
        }
    }
}

// MARK: - Outcome

internal enum class InsightsOutcome(
    val label: String,
    val outcomeName: String,
    val key: String,
    val higherIsBetter: Boolean,
    val domain: DomainTheme,
    val pick: (DailyMetric, com.noop.analytics.RestTraitLookup) -> Double?,
    val format: (Double) -> String,
) {
    Recovery("Charge", "Charge", "recovery", true, DomainTheme.Charge, { d, _ -> d.recovery }, { "${it.roundToInt()}%" }),
    Hrv("HRV", "HRV", "hrv", true, DomainTheme.Rest, { d, _ -> d.avgHrv }, { "${it.roundToInt()} ms" }),
    Sleep("Rest", "Rest", "sleep_performance", true, DomainTheme.Rest, { d, traits -> com.noop.analytics.RestScorer.restFromDaily(d, traits) }, { "${it.roundToInt()}%" }),
    Rhr("RHR", "Resting HR", "rhr", false, DomainTheme.Stress, { d, _ -> d.restingHr?.toDouble() }, { "${it.roundToInt()} bpm" }),
}

// MARK: - Dose card view-data

internal data class DoseCardData(
    val behavior: DosedBehavior,
    val response: DoseResponse,
    val latestOutcome: Double?,
) {
    val id: String get() = behavior.raw
    val outcomeName: String get() = response.outcome
    val title: String get() = if (behavior == DosedBehavior.ALCOHOL) "Alcohol" else "Caffeine"
    val icon get() = if (behavior == DosedBehavior.ALCOHOL) Icons.Filled.LocalBar else Icons.Filled.Coffee
    val unitNoun: String get() = if (behavior == DosedBehavior.ALCOHOL) "drink" else "100 mg"
    val unitLabel: String get() = if (behavior == DosedBehavior.ALCOHOL) "drink" else "caffeine"
    val outcomeSuffix: String get() = if (outcomeName == "HRV") " ms" else "%"
    val outcomeCeiling: Double get() = if (outcomeName == "HRV") 400.0 else 100.0
    val forecastOverline: String
        get() = if (behavior == DosedBehavior.ALCOHOL) "Tonight’s forecast" else "Caffeine forecast"

    /** The steps the evening stepper offers (0 to MAX_DOSE drinks or hundreds of mg). */
    val doseChoices: List<Int> get() = (0..DoseResponse.MAX_DOSE).toList()

    fun doseChoiceLabel(d: Int): String {
        val top = d >= DoseResponse.MAX_DOSE
        return when (behavior) {
            DosedBehavior.ALCOHOL -> if (top) "$d+" else "$d"
            DosedBehavior.CAFFEINE -> if (top) "${d * 100}+" else "${d * 100}"
        }
    }

    /** The whole step phrase for forecast copy. */
    fun stepLabel(d: Int): String {
        val top = d >= DoseResponse.MAX_DOSE
        return when (behavior) {
            DosedBehavior.ALCOHOL -> if (top) "$d+ drinks" else "$d drinks"
            DosedBehavior.CAFFEINE -> if (top) "${d * 100}+ mg caffeine" else "${d * 100} mg caffeine"
        }
    }
}

// MARK: - View-model
//
// Reads what the daily analysis pass stored (journal plan 2026-12-07): the comparisons for the feed and the per-unit
// fits for the dose cards, through the shared core as the iPhone does. Nothing is computed here.

internal class InsightsHubViewModel {

    /** One stored comparison as a card: the entry's name and the row. */
    data class Mover(val name: String, val row: CoreJournal.Effect)

    data class Snapshot(
        val loaded: Boolean = false,
        val movers: List<Mover> = emptyList(),
        val doseCards: List<DoseCardData> = emptyList(),
    )

    private val _state = MutableStateFlow(Snapshot())
    val state: StateFlow<Snapshot> = _state.asStateFlow()

    suspend fun load(context: android.content.Context, vm: AppViewModel, days: List<DailyMetric>) {
        val (effects, names, doses) = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            Triple(CoreJournal.effects(context), CoreJournal.entries(context).associate { it.id to it.name }, CoreJournal.dose(context))
        }
        fun name(key: String): String = names[key] ?: names[key.substringBefore('.')] ?: key
        val movers = effects.filter { it.shown && it.kind == "occurrence" }.map { Mover(name(it.behaviourId), it) }

        // The wearer's latest Charge and HRV, the anchor of the evening what-if.
        val restTraits = vm.restTraits.value
        fun latest(outcome: InsightsOutcome): Double? =
            days.mapNotNull { d -> outcome.pick(d, restTraits)?.let { d.day to it } }.maxByOrNull { it.first }?.second
        val cards = doses.mapNotNull { d ->
            val behavior = DosedBehavior.entries.firstOrNull { it.raw == d.behavior } ?: return@mapNotNull null
            val confidence = ScoreConfidence.entries.firstOrNull { it.raw == d.confidence } ?: ScoreConfidence.CALIBRATING
            val response = DoseResponse(behavior, d.outcome, d.perUnit, d.userSlope, d.priorSlope, d.weight, d.nUser,
                d.priorDominated, d.contradictsPrior, confidence, d.curve.map { DoseCurvePoint(it.first, it.second) })
            DoseCardData(behavior, response, latest(if (d.outcome == "HRV") InsightsOutcome.Hrv else InsightsOutcome.Recovery))
        }
        _state.value = Snapshot(loaded = true, movers = movers, doseCards = cards)
    }

    /** The movers for an outcome, clear ones first, then by size. */
    fun rankFor(snapshot: Snapshot, outcome: InsightsOutcome): List<Mover> =
        snapshot.movers.filter { it.row.outcome == outcome.key }
            .sortedWith(compareByDescending<Mover> { it.row.stage == "clear" }.thenByDescending { abs(it.row.cohensD ?: 0.0) })
}

// MARK: - Copy helpers

private fun forecastSentence(card: DoseCardData, previewDose: Int, delta: Double, stepLabel: String): String {
    if (previewDose <= 1) {
        return "No extra tonight. Your ${card.outcomeName} forecast stays where it is."
    }
    val mag = abs(delta).roundToInt()
    val dir = if (delta <= 0) "lower" else "higher"
    val basis = if (card.response.priorDominated) {
        "based on typical patterns"
    } else {
        "based on ${card.response.nUser} of your ${card.unitLabel.lowercase(Locale.US)} days"
    }
    return "A $stepLabel tonight tends to line up with about $mag${card.outcomeSuffix} $dir on " +
        "tomorrow’s ${card.outcomeName} for you, $basis."
}

private fun curveDescription(card: DoseCardData, r: DoseResponse): String =
    "Dose-response curve. Each extra ${card.unitNoun} lines up with about " +
        "${signed(r.perUnit, card.outcomeSuffix)} on ${card.outcomeName}, " +
        if (r.priorDominated) "typical patterns." else "your own data."

private fun signed(v: Double, suffix: String): String {
    val mag = abs(v)
    val rounded = (mag * 10).roundToInt() / 10.0
    val sign = if (v < 0) "−" else if (v > 0) "+" else ""
    val body = if (rounded == rounded.toLong().toDouble()) "${rounded.toLong()}" else String.format(Locale.US, "%.1f", rounded)
    return "$sign$body$suffix"
}

private fun effectMagnitudeWord(d: Double): String = when {
    abs(d) < 0.2 -> "negligible"
    abs(d) < 0.5 -> "small"
    abs(d) < 0.8 -> "moderate"
    else -> "large"
}
