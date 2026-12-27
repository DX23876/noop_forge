package com.noop.ui

/*
 * Fork (DX23876): the workout, hero-metric and "Your cards" rows the Forge Today hosts. They were part of
 * the classic Today, which was removed on 2026-12-08 (docs/fork/decisions.md); these pieces stayed because
 * the Forge Today's optional sections draw them.
 */

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.noop.R
import com.noop.analytics.StrainScorer
import com.noop.data.DailyMetric
import com.noop.widget.StressPoint
import com.noop.widget.StressWidgetProducer
import com.noop.widget.WidgetSnapshotStore
import com.noop.data.WorkoutRow
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
internal fun TodayWorkoutsSection(workouts: List<WorkoutRow>, onSelect: (WorkoutRow) -> Unit) {
    // Single column, newest first: the 2x2 grid truncated durations on narrow phones and read as
    // unrelated stat tiles rather than a chronological feed. Full-width tiles have room for the
    // kcal chip, so the #332 compactDelta workaround is no longer needed here.
    val feed = lastWorkoutsFeed(workouts)
    if (feed.isEmpty()) return

    // "Latest Workouts", not "Last": "Last" read as "final". Mirrored on iOS (TodayView). Lives in
    // strings.xml (values + values-de) so the header is localizable like the nav labels.
    SectionHeader(stringResource(R.string.today_latest_workouts), overline = uiString(R.string.today_workouts_activity), trailing = uiString(R.string.today_workouts_14_days))
    // #1694: the feed was read-only, so the only way to a session's detail was More > Workouts. The
    // tap opens the SAME read-only WorkoutDetailSheet the Workouts list uses — nothing there can edit
    // or delete, so a tap from Today carries no risk that list does not already carry.
    Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
        feed.forEach { workout ->
            val interaction = remember(workout.startTs, workout.source) { MutableInteractionSource() }
            StatTile(
                modifier = Modifier
                    .fillMaxWidth()
                    .liquidPress(interaction)
                    .clickable(
                        interactionSource = interaction,
                        indication = null,
                        onClickLabel = uiString(R.string.today_action_show_workout),
                        onClick = { onSelect(workout) },
                    ),
                label = WorkoutEditing.displaySport(workout.sport),
                value = localizedMetricValue(workoutDuration(workout)),
                caption = workoutCaption(workout),
                accent = workout.strain?.let { Palette.effortTint(it / StrainScorer.maxStrain) } ?: Palette.textPrimary,
                delta = workout.energyKcal?.let { "${it.roundToInt()} kcal" },
                deltaColor = Palette.metricAmber,
            )
        }
    }
}

/** The three hero vitals as README metric rows, HRV (teal) · Resting HR (rose) · Respiratory (blue).
 *  Reads PER-FIELD today-first with a recovery-INDEPENDENT vitals carry ([vitalsDay]) as the fallback
 *  (#543 follow-up), so a night whose recovery was nulled post-update still shows its OWN preserved HRV /
 *  RHR / respiratory rather than an older recovery-scored day's numbers (or "No Data"). This aligns the
 *  card to the Key-Metrics tiles, which already read per-field. Each row still falls through to "No Data"
 *  for a vital neither today nor the carry supplies. */
@Composable
@Suppress("UNUSED_PARAMETER")
internal fun HeroMetricRows(
    day: DailyMetric?,
    carriedDay: DailyMetric? = null,
    vitalsDay: DailyMetric? = null,
    // #706/#684: the same `vital_detail/<key>` trends the HRV / Resting HR / Respiratory dashboard cards
    // open. These three rows show the SAME metrics and had no way through, so the summary card was the one
    // place on Today where a metric was a dead end. Both open by `TileTargets`, so the two
    // surfaces cannot drift onto different destinations for the same vital.
    onOpen: (DashboardCard) -> Unit = {},
) {
    // Per-field, today-first: today's own value wins; the vitals carry only fills a field today lacks.
    val hrv = day?.avgHrv ?: vitalsDay?.avgHrv
    val rhr = day?.restingHr ?: vitalsDay?.restingHr
    val resp = day?.respRateBpm ?: vitalsDay?.respRateBpm
    // The caption reflects the row the shown vitals actually came from: if today supplied ANY of them the
    // values are today's own, so don't stamp them as a prior "Last night · <date>"; only when EVERY shown
    // vital is carried do we stamp the carry's date (relabelled "Latest sleep · <date>" when weeks-old).
    val carriedFromVitals = day?.avgHrv == null && day?.restingHr == null && day?.respRateBpm == null &&
        (hrv != null || rhr != null || resp != null) && vitalsDay != null
    // #1801: why the two blanks below are blank. Read from the SAME row the shown vitals came from —
    // `carriedFromVitals` already decides that for the date caption, so reusing it keeps the note and the
    // values describing one night. `day?.sleepHrOnly ?: vitalsDay?.sleepHrOnly` would instead fall through
    // on a pre-v36 row whose flag is merely unknown, and explain a different night's numbers.
    // Gated on something actually being blank, so a night that recovered its vitals stays quiet.
    val hrOnlyNight = showsHrOnlyNote(day, vitalsDay, carriedFromVitals, hrv, rhr)
    // iOS `recoveryVitalsSection`: a frosted card with a "RECOVERY VITALS" header + a "last night · <date>"
    // on the right, then three `vitalRow`s (26dp mini LIQUID RING + label + value). NoopCard supplies the
    // same neutral surfaceRaised + hairline as iOS's frosted card. Inner spacing 12, matching iOS.
    NoopCard(padding = Metrics.space16) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(Metrics.space12),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Overline(uiString(R.string.today_section_recovery_vitals), modifier = Modifier.weight(1f))
                // iOS `lastNightLine` — today's own "Last night · <date>" unless the shown vitals are a carry.
                Text(
                    if (carriedFromVitals) carriedCaption(vitalsDay!!.day).localized() else heroVitalsLastNightLine(),
                    style = NoopType.caption,
                    color = Palette.textTertiary,
                )
            }
            HeroVitalRow(
                label = uiString(R.string.l10n_today_screen_heart_rate_variability_a137586d),
                value = hrv?.let { "${it.roundToInt()} ms" } ?: NO_DATA,
                tint = Palette.metricCyan,
                fraction = hrv?.let { (it / 120.0).coerceIn(0.0, 1.0) },
                onOpen = { onOpen(DashboardCard.HRV) },
            )
            HeroVitalRow(
                label = uiString(R.string.l10n_today_screen_resting_heart_rate_348928d6),
                value = rhr?.let { "$it bpm" } ?: NO_DATA,
                tint = Palette.metricRose,
                fraction = rhr?.let { (it / 100.0).coerceIn(0.0, 1.0) },
                onOpen = { onOpen(DashboardCard.RESTING_HR) },
            )
            HeroVitalRow(
                label = uiString(R.string.l10n_today_screen_breaths_per_minute_2b197c54),
                value = resp?.let { "${VitalNumber.breathing(it)} rpm" } ?: NO_DATA,
                tint = Palette.accent,
                fraction = resp?.let { (it / 24.0).coerceIn(0.0, 1.0) },
                onOpen = { onOpen(DashboardCard.RESPIRATORY) },
            )
            if (hrOnlyNight) {
                Text(
                    uiString(R.string.l10n_today_screen_this_night_was_staged_from_heart_rate_4d0f1f9b),
                    style = NoopType.caption,
                    color = Palette.textTertiary,
                )
            }
        }
    }
}

/** "Your cards": each card stands on its measure's reading in [histories] and opens what [onOpen] says it leads to. */
@Composable
internal fun YourCardsSection(
    cards: List<DashboardCard>,
    histories: Map<DashboardCard, com.noop.core.CoreTile.History>,
    hydrationTotalMl: Double,
    hydrationGoalMl: Int,
    onOpen: (DashboardCard) -> Unit,
    onCustomise: () -> Unit,
) {
    // #1331 parity: the °C/°F preference on the Skin Temp card, as Health / Compare (and the Swift twin) have it.
    val fahrenheit = UnitPrefs.temperature(LocalContext.current) == TemperatureUnit.FAHRENHEIT
    val bodyUnits = UnitPrefs.system(LocalContext.current)
    Box(modifier = Modifier.fillMaxWidth().staggeredAppear(2)) {
        Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            // Header: "YOUR CARDS" overline + a right-aligned blue EDIT action (the WHOOP ✎ affordance).
            Row(verticalAlignment = Alignment.CenterVertically) {
                Overline(uiString(R.string.today_section_your_cards), modifier = Modifier.weight(1f))
                TodayEditAction(
                    onClick = onCustomise,
                    contentDescription = uiString(R.string.l10n_today_screen_customise_your_cards_2428d761),
                )
            }
            cards.forEach { card ->
                val history = histories[card]
                val stepDays = history?.values.orEmpty().takeLast(30)
                val figure = if (card == DashboardCard.STEPS_AVERAGE_30) stepDays.takeIf { it.isNotEmpty() }?.average()
                             else history?.reading?.value
                DashboardCardRow(
                    card = card,
                    value = dashboardCardValue(card, figure, history?.skinKind, hydrationTotalMl, hydrationGoalMl, fahrenheit, bodyUnits),
                    // The mini ring's fill — the SAME per-card fraction iOS `liquidCard` uses.
                    fraction = dashboardCardFraction(card, figure),
                    tint = dashboardCardTint(card),
                    // The day an older figure was measured, or why there is none, before the card's own line.
                    subtitleOverride = if (card == DashboardCard.STEPS_AVERAGE_30) uiString(R.string.steps_average_coverage, stepDays.size)
                                       else history?.reading?.line,
                    onClick = { onOpen(card) },
                )
            }
        }
    }
}

/**
 * #today-hosted-cards render: the Trends/Sleep cards hosted in Today, in arranged order. Each case renders
 * the SAME card its home tab uses (a mirror, not a copy) so the two never diverge. P0 hosts only Sleep
 * marks; its logging callback mirrors the Sleep tab's exactly (external log + metric-series upsert +
 * confirmation toast). Renders nothing when [cards] is empty. Twin of the iOS `hostedCardsSection`.
 */
@Composable
internal fun HostedCardsSection(
    cards: List<HostedCard>,
    days: List<DailyMetric>,
    viewModel: AppViewModel,
    // Passed in rather than read here: Today already resolved it once for its own tiles, and reading
    // SharedPreferences per hosted card per recomposition would put a synchronous file read on the
    // composition path of a screen that recomposes often.
    effortScale: EffortScale,
    onOpenStress: () -> Unit,
    onOpenSleep: () -> Unit,
    onOpenMetric: (String) -> Unit,
) {
    if (cards.isEmpty()) return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // #today-hosted-cards: the SleepModel-backed hosted sleep cards (Stages vs typical today; more to
    // follow). Build the shared model ONCE, and only when at least one such card is actually hosted, so a
    // Today hosting none pays no cost. Same inputs + builder as the Sleep tab (buildHostedSleepModel), so
    // hosted numbers match the Sleep tab. Reused by every model-backed card. Twin of the iOS hostedSleepModel.
    val modelBackedHosted = setOf(HostedCard.STAGES_VS_TYPICAL, HostedCard.NIGHT_DETAIL, HostedCard.SLEEP_DEBT, HostedCard.STAGES, HostedCard.HOURS_VS_NEEDED, HostedCard.CONSISTENCY)
    val needsSleepModel = cards.any { it in modelBackedHosted }
    var hostedSleepModel by remember { mutableStateOf<SleepModel?>(null) }
    LaunchedEffect(needsSleepModel, days, viewModel.activeStrapId) {
        // OFF the main thread: a LaunchedEffect body runs on it, and this walks the night's stages.
        hostedSleepModel = if (needsSleepModel) {
            withContext(Dispatchers.Default) {
                buildHostedSleepModel(viewModel.repo, viewModel.activeStrapId, days)
            }
        } else {
            null
        }
    }
    // Today's stress curve, loaded only when the card is actually hosted — the same "hosting none pays
    // nothing" rule the sleep model above follows. Routed through the SAME gated producer the stress
    // widget publishes from, so an unchanged day costs one indexed COUNT. The foreground card passes
    // the user's selected lens; background widget callers deliberately keep the cheaper default lens.
    val needsStressCurve = cards.contains(HostedCard.STRESS_TODAY)
    var stressCurve by remember { mutableStateOf<List<StressPoint>>(emptyList()) }
    var stressActivityMaskedHours by remember { mutableStateOf(0) }
    // SEEDED from the curve already on disk, so an app update does not show "Calibrating" for a day it
    // has already scored. `stressCurve` starts empty on a cold process, and the card reads an empty
    // curve as an unscored day, which is honest for a genuinely unscored one and wrong the moment the
    // app is merely restarted. The first compute usually fills it, but not always in time: the strap id
    // it needs comes from the source coordinator and is blank for a moment after launch, and a blank id
    // makes the producer answer null, which by contract means "say nothing" and leaves the card empty
    // until the next pass.
    //
    // The widget snapshot is today's default-lens curve. It is a valid cold-start seed only while the
    // personal lens is OFF; using it while opted in recreates #2430 until the foreground pass finishes,
    // or indefinitely if no active strap id arrives. Read once, off the main thread, and only while
    // nothing better has arrived, so a compute that already landed is never overwritten by a stale copy.
    LaunchedEffect(Unit) {
        if (stressCurve.isNotEmpty()) return@LaunchedEffect
        if (NoopPrefs.stressPersonalBaseline(context)) return@LaunchedEffect
        val banked = withContext(Dispatchers.IO) {
            runCatching { WidgetSnapshotStore.load(context).stressSeries }.getOrDefault(emptyList())
        }
        if (banked.isNotEmpty() && stressCurve.isEmpty()) stressCurve = banked
    }
    // #2144: this used to score ONCE, when these keys last moved, and none of them tracks incoming
    // heart rate — `days` is the daily rows, not the intraday samples the curve is built from. So a
    // card left open held whatever it scored then, while the Stress screen scores when you open it,
    // and the two drifted apart by however long sat between the two triggers. A reporter saw 1pm here
    // against 2pm there at twenty past four. This asks again on the producer's shared cadence; the
    // foreground lens is passed below so Today's curve also matches Stress detail when personal mode is on.
    val stressLifecycleOwner = LocalLifecycleOwner.current
    LaunchedEffect(needsStressCurve, days, viewModel.activeStrapId, stressLifecycleOwner) {
        if (!needsStressCurve) {
            stressCurve = emptyList()
            stressActivityMaskedHours = 0
            return@LaunchedEffect
        }
        // Gated on STARTED, the same reason HealthScreen's live-HR tick is: a LaunchedEffect is tied to
        // the composition and not to the lifecycle, so an ungated loop here would go on scoring a day of
        // heart-rate rows every fifteen minutes for as long as the composition survived in the
        // background. The service is already doing that work on this exact cadence while backgrounded,
        // which is the point of it, so the card doing it too would be a second pass that nothing is on
        // screen to read. Resuming re-enters the block and scores immediately, so coming back to the app
        // shows a current curve rather than waiting out an interval.
        stressLifecycleOwner.lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                // A null is "nothing to say about stress right now" (no device to read), which the
                // producer documents as keep-what-you-had rather than "today scored nothing". Holding
                // the last curve matters more here than for a single pass: blanking the card on one bad
                // tick would be a visible flicker on a screen that is sitting open.
                StressWidgetProducer.todayCurve(
                    viewModel.repo,
                    viewModel.activeStrapId,
                    personalBaseline = NoopPrefs.stressPersonalBaseline(context),
                )
                    ?.let {
                        stressCurve = it.points
                        stressActivityMaskedHours = it.activityMaskedHours
                    }
                delay(StressWidgetProducer.RESCORE_INTERVAL_MS)
            }
        }
    }
    // Turning the card's own destination into the callback that reaches it. The mapping itself lives
    // on `HostedCard` so a test can assert it; this is only the wiring, which cannot be tested and does
    // not need to be.
    fun opener(card: HostedCard): (() -> Unit)? = when (val d = card.destination) {
        HostedDestination.None -> null
        HostedDestination.Sleep -> onOpenSleep
        HostedDestination.Stress -> onOpenStress
        is HostedDestination.Metric -> ({ onOpenMetric(d.key) })
    }

    Column(verticalArrangement = Arrangement.spacedBy(Metrics.sectionGap)) {
        cards.forEach { card ->
            val open = opener(card)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    // Clipped BEFORE the click. `NoopCard` clips itself, but the ripple draws on this
                    // wrapper, so without matching the shape here it would wash square corners over a
                    // rounded card. `Metrics.cardRadius` is the right figure: the 26dp liquid-hero surface
                    // `ChartCard` can wear is hero-only, and none of these opt into it.
                    //
                    // This used to read "because every hosted card renders through NoopCard", and that was
                    // the bug (#2109). Six of them open with a bare section header instead, and the clip
                    // was cutting its first glyph. The shape is asked for per card now.
                    .clip(
                        // #2109: shaped from the card's own opening, not assumed. A card that FILLS this
                        // slot wants the full radius. A card that opens with a bare section header does
                        // not: its first pixel is heading text at the top-left, where an 18dp corner cuts
                        // hardest at y=0, and the radius clipped the overline's first glyph ("LAST NIGHT"
                        // read as "AST NIGHT"). Square the TOP corners for those and keep the bottom
                        // rounded, because the slot's bottom edge IS the inner card's bottom edge and a
                        // square ripple there would wash its corners, which is the defect the clip was
                        // added for in the first place.
                        if (card.leadsWithSectionHeader) {
                            RoundedCornerShape(
                                topStart = 0.dp, topEnd = 0.dp,
                                bottomStart = Metrics.cardRadius, bottomEnd = Metrics.cardRadius,
                            )
                        } else {
                            RoundedCornerShape(Metrics.cardRadius)
                        }
                    )
                    .then(if (open != null) Modifier.clickable(onClick = open) else Modifier),
            ) {
            when (card) {
                HostedCard.STRESS_TODAY -> StressTodayCard(stressCurve, stressActivityMaskedHours)
                // The Trends-origin trends. `resolveMetric` walks the `days` already in hand, so these
                // need no model build and no gate, unlike the sleep and stress cards above.
                HostedCard.TREND_HRV, HostedCard.TREND_RESTING_HR, HostedCard.TREND_EFFORT ->
                    TrendHostCard(card, days, effortScale)
                HostedCard.SLEEP_MARKS -> com.noop.ui.forge.ForgeSleepMarkCard(viewModel)
                // #today-hosted-cards P1: the hours-asleep trend, built pure from `days` (no nap/debt) so
                // it matches the Sleep tab's hours chart. The card composable lives in SleepScreen.kt
                // (internal) where its ChartCard/BarChart siblings are in-file.
                HostedCard.ASLEEP_DURATION -> {
                    val (hours, dates) = sleepDurationTrend(days)
                    AsleepDurationHostCard(hours = hours, dates = dates)
                }
                // #today-hosted-cards: last night's stages vs the wearer's personal per-stage means, rendered
                // from the SAME shared SleepModel the Sleep tab uses (mirror, not copy). Until the async build
                // lands — or on a device with no stage data — the model is null and the slot renders nothing
                // this frame, matching how the Sleep tab guards the section on a null model.
                HostedCard.STAGES_VS_TYPICAL -> hostedSleepModel?.let { StagesVsTypicalHostCard(it) }
                // #today-hosted-cards: the Night-detail metric grid, rendered from the SAME shared SleepModel
                // the Sleep tab uses (mirror, not copy). Null until the async build lands / no stage data —
                // the slot renders nothing this frame, matching the Sleep tab's null-model guard.
                HostedCard.NIGHT_DETAIL -> hostedSleepModel?.let { NightDetailHostCard(it) }
                // #today-hosted-cards: the Sleep-debt ledger, rendered from the SAME shared SleepModel the
                // Sleep tab uses (mirror, not copy). Null until the async build lands / no stage data — the
                // slot renders nothing this frame, matching the Sleep tab's null-model guard.
                HostedCard.SLEEP_DEBT -> hostedSleepModel?.let { SleepDebtLedgerHostCard(it) }
                // #today-hosted-cards: the READ-ONLY latest-night stage chart + breakdown, rendered from the
                // SAME shared SleepModel the Sleep tab uses (mirror, not copy) — none of the hero's nav/edit/
                // nap interaction. Null until the async build lands / no stage data — the slot renders nothing
                // this frame, matching the Sleep tab's null-model guard.
                // Fork: the stage chart lives in the Forge Sleep breakdown, which reads the core's night; the
                // classic hosted copy needed the hypnogram renderers E-3f removed, so it draws nothing here.
                HostedCard.STAGES -> Unit
                // #today-hosted-cards: the single hours-vs-need % metric, rendered from the SAME shared
                // SleepModel the Sleep tab uses (mirror, not copy) via the existing standalone
                // HoursVsNeededCard. Null until the async build lands / no stage data — the slot renders
                // nothing this frame, matching the Sleep tab's null-model guard.
                HostedCard.HOURS_VS_NEEDED -> hostedSleepModel?.let { HoursVsNeededCard(it) }
                // #today-hosted-cards: the single sleep-consistency % metric, rendered from the SAME shared
                // SleepModel the Sleep tab uses (mirror, not copy) via the simple standalone
                // ConsistencyHostCard. Null until the async build lands / no stage data — the slot renders
                // nothing this frame, matching the Sleep tab's null-model guard.
                HostedCard.CONSISTENCY -> hostedSleepModel?.let { ConsistencyHostCard(it) }
            }
            }
        }
    }
}

/**
 * One WHOOP "My Dashboard" metric row: a thin-line tinted icon tile, an UPPERCASE tracked label over a grey
 * baseline caption, the big white value + small unit, and a chevron, on the flat frosted card surface (no
 * glow), tokens only. Mirrors iOS pinnedCardRow. The whole row is the tap target: when [onClick] is set it
 * pushes that card's detail (the chevron is the hint), matching iOS (#706/#684).
 */
@Composable
private fun DashboardCardRow(
    card: DashboardCard,
    value: String,
    fraction: Double?,
    tint: Color,
    // #110: a per-card dynamic subtitle (currently the sleep row's source + night); null keeps the
    // card's static description.
    subtitleOverride: String? = null,
    onClick: (() -> Unit)? = null,
) {
    // A real number renders white; a placeholder (No Data, or the Stress calibrating state) renders dimmed.
    val hasValue = value != NO_DATA && value != STRESS_CALIBRATING
    val displayValue = localizedMetricValue(value)
    // iOS `cardLink` corner is 20 (a touch rounder than the app-wide 18dp card), with the SAME neutral
    // surfaceRaised fill + plain hairline the frosted neutral surface already draws.
    val rowShape = RoundedCornerShape(20.dp)
    // liquidPress: the tappable card settles inward on press (the iOS LiquidPressStyle feel). The SAME
    // interactionSource feeds the clickable and the press modifier, so it responds to the actual touch.
    // It is applied OUTSIDE the frosted surface so the whole card (surface + content) scales/dims as one.
    val interaction = remember { MutableInteractionSource() }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .let { if (onClick != null) it.liquidPress(interaction) else it }
            .clip(rowShape)
            .frostedCardSurface(cornerRadius = 20.dp)
            .let {
                if (onClick != null) {
                    it.clickable(interactionSource = interaction, indication = null, onClick = onClick)
                } else it
            }
            // iOS row padding: 14h / 11v (tighter than the old 13/11 icon-box row).
            .padding(horizontal = 14.dp, vertical = 11.dp)
            .semantics { contentDescription = uiString(R.string.l10n_today_screen_card_title_value_e4bb76b3, uiString(card.titleRes), displayValue) },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // A ring per card, as iOS draws it. The liquid vessels and their switch left with the old settings (2026-12-08).
        GlowRing(
            fraction = (fraction ?: 0.0).coerceIn(0.0, 1.0).toFloat(),
            value = 0.0,
            color = tint,
            diameter = 30.dp,
            lineWidth = 3.dp,
            showsLabel = false,
        )
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(1.dp),
        ) {
            // iOS: overline 11 / +1.0 tracking, textPrimary.
            Text(
                uiString(card.titleRes).uppercase(),
                style = NoopType.overline.copy(fontSize = 11.sp, letterSpacing = 1.0.sp),
                color = Palette.textPrimary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                subtitleOverride ?: uiString(card.subtitleRes),
                style = NoopType.caption,
                color = Palette.textTertiary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        // iOS value = number(17), textPrimary.
        Text(
            displayValue,
            style = NoopType.number(17f),
            color = if (hasValue) Palette.textPrimary else Palette.textTertiary,
            maxLines = 1,
        )
        // iOS chevron = 12.
        Icon(
            Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = Palette.textTertiary,
            modifier = Modifier.size(12.dp),
        )
    }
}

/** One iOS `vitalRow`: a 26dp mini liquid RING filled to [fraction] in [tint], the label (subhead,
 *  secondary), a spacer, and the value (number 15, primary). Replaces the old flat-Material-icon row. */
@Composable
private fun HeroVitalRow(
    label: String,
    value: String,
    tint: Color,
    fraction: Double?,
    onOpen: () -> Unit,
) {
    val hasValue = value != NO_DATA
    val displayValue = localizedMetricValue(value)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onOpen)
            .semantics { contentDescription = uiString(R.string.l10n_today_screen_label_value_b781d590, label, displayValue) },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Metrics.space12),
    ) {
        // A ring per card, as iOS draws it. The liquid vessels and their switch left with the old settings (2026-12-08).
        GlowRing(
            fraction = (fraction ?: 0.0).coerceIn(0.0, 1.0).toFloat(),
            value = 0.0,
            color = tint,
            diameter = 26.dp,
            lineWidth = 2.6.dp,
            showsLabel = false,
        )
        Text(label, style = NoopType.subhead, color = Palette.textSecondary, modifier = Modifier.weight(1f))
        Text(
            displayValue,
            style = NoopType.number(15f),
            color = if (hasValue) Palette.textPrimary else Palette.textTertiary,
        )
        Icon(
            Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = Palette.textTertiary,
            modifier = Modifier.size(Metrics.iconSmall),
        )
    }
}

/** Shared Today section edit affordance. The 48dp box keeps the whole control easy to tap while its
 *  visible content stays pinned to the overline instead of centring against a two-line header. */
@Composable
private fun TodayEditAction(
    contentDescription: String,
    onClick: () -> Unit,
    contentAlignment: Alignment = Alignment.Center,
) {
    Box(
        modifier = Modifier
            .height(48.dp)
            .clickable(onClick = onClick)
            .semantics { this.contentDescription = contentDescription }
            .padding(horizontal = Metrics.space12),
    ) {
        Row(
            modifier = Modifier.align(contentAlignment),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                Icons.Filled.Tune,
                contentDescription = null,
                tint = Palette.accent,
                modifier = Modifier.size(14.dp),
            )
            Spacer(Modifier.width(Metrics.space4))
            Text(
                uiString(R.string.l10n_today_screen_edit_5301648d).uppercase(Locale.getDefault()),
                style = NoopType.overline.copy(letterSpacing = 0.4.sp),
                color = Palette.accent,
            )
        }
    }
}

/**
 * A dashboard card's mini-ring fill fraction (0..1), or null for an empty (no-reading) ring. Mirrors the
 * iOS `liquidCard` `frac:` argument exactly, per card, from the figure the card shows.
 */
internal fun dashboardCardFraction(card: DashboardCard, figure: Double?): Double? {
    fun over(ceiling: Double): Double? = figure?.let { (it / ceiling).coerceIn(0.0, 1.0) }
    return when (card) {
        DashboardCard.STRESS -> over(3.0)
        DashboardCard.FITNESS_AGE, DashboardCard.VO2MAX -> if (figure != null) 0.5 else null
        DashboardCard.VITALITY, DashboardCard.RESTING_HR -> over(100.0)
        DashboardCard.HRV -> over(120.0)
        DashboardCard.RESPIRATORY -> over(24.0)
        DashboardCard.STEPS, DashboardCard.STEPS_AVERAGE_30 -> over(10000.0)
        DashboardCard.SLEEP -> over(480.0)
        DashboardCard.COUPLED -> 0.6
        DashboardCard.COACH -> 0.5
        // No ceiling to draw against: an EMPTY ring (not half-full) so it doesn't imply one.
        DashboardCard.BLOOD_OXYGEN, DashboardCard.SKIN_TEMP, DashboardCard.CALORIES,
        DashboardCard.HYDRATION, DashboardCard.WEIGHT -> null
    }
}

/** A dashboard card's WHOOP-token tint (icon + accent). Score cards take their domain colour; vitals take
 *  their biometric hue; everything else the blue accent. No gold (WHOOP), tokens only. Mirrors iOS
 *  dashboardTint. This drives the mini liquid ring's tint on each row, so it follows the iOS `liquidCard`
 *  per-card tints exactly: Stress=accent, Fitness age=charge-green, Vitality=liquid-purple, HRV=cyan,
 *  Resting HR=rose, Respiratory=accent, Steps=cyan, Sleep=rest, Coupled=charge. */
private fun dashboardCardTint(card: DashboardCard): Color = when (card) {
    // iOS `liquidCard`: stress → StrandPalette.accent (blue), not the Effort orange.
    DashboardCard.STRESS -> Palette.accent
    DashboardCard.FITNESS_AGE -> Palette.chargeColor
    DashboardCard.VO2MAX -> Palette.chargeColor
    // iOS vitality → liquidPurple (#9b7bff).
    DashboardCard.VITALITY -> LIQUID_PURPLE
    // iOS hrv → metricCyan (this theme's metricPurple is a blue, cyan reads as the iOS HRV teal).
    DashboardCard.HRV -> Palette.metricCyan
    DashboardCard.RESTING_HR -> Palette.metricRose
    DashboardCard.RESPIRATORY -> Palette.accent
    DashboardCard.BLOOD_OXYGEN -> Palette.metricCyan
    DashboardCard.SKIN_TEMP -> Palette.metricAmber
    DashboardCard.SLEEP -> Palette.restColor
    DashboardCard.STEPS, DashboardCard.STEPS_AVERAGE_30 -> Palette.metricCyan
    DashboardCard.CALORIES -> Palette.metricAmber
    DashboardCard.HYDRATION -> Palette.metricCyan
    DashboardCard.COUPLED -> Palette.chargeColor
    DashboardCard.WEIGHT -> Palette.metricRose
    DashboardCard.COACH -> Palette.accent
}

/** A card's value as text: [figure] is the measure's reading, [skinKind] the scale a skin temperature is on. */
internal fun dashboardCardValue(
    card: DashboardCard,
    figure: Double?,
    skinKind: String?,
    hydrationTotalMl: Double,
    hydrationGoalMl: Int,
    fahrenheit: Boolean,
    bodyUnits: UnitSystem,
): String {
    fun withUnit(s: String): String = if (card.unit.isEmpty()) s else "$s ${card.unit}"
    return when (card) {
        // A fresh day reads "0.0 / 3.2 L", since the goal is always derivable from the profile.
        DashboardCard.HYDRATION -> com.noop.core.CoreWater.card(hydrationTotalMl, hydrationGoalMl, bodyUnits)
        // Tap-through rows without a measure: an empty string renders no number and leaves the row un-dimmed.
        DashboardCard.COUPLED, DashboardCard.COACH -> ""
        // #706/#684: Stress needs enough worn nights for its baseline; until then the card says it is still measuring.
        DashboardCard.STRESS -> figure?.roundToInt()?.toString() ?: STRESS_CALIBRATING
        else -> {
            val v = figure ?: return NO_DATA
            when (card) {
                DashboardCard.RESPIRATORY -> withUnit(VitalNumber.breathing(v))
                DashboardCard.BLOOD_OXYGEN -> String.format(Locale.getDefault(), "%.0f%%", v)
                DashboardCard.SKIN_TEMP -> com.noop.analytics.SkinTempDisplay.formatReading(
                    com.noop.analytics.SkinTempDisplay.Reading(v, com.noop.analytics.SkinTempDisplay.Kind.fromRaw(skinKind)
                        ?: com.noop.analytics.SkinTempDisplay.Kind.DEVIATION), fahrenheit = fahrenheit)
                DashboardCard.SLEEP -> v.roundToInt().let { "${it / 60}h ${it % 60}m" }
                DashboardCard.STEPS, DashboardCard.STEPS_AVERAGE_30, DashboardCard.CALORIES -> withUnit(intStringGrouped(v))
                // Carries the bound symbol the Health hero uses (#2173), so a floored reading does not read as an exact one.
                DashboardCard.FITNESS_AGE -> withUnit("${fitnessAgeBoundSymbol(v)}${v.roundToInt()}")
                // The reading arrives in the wearer's own unit (`keyMetricHistory`).
                DashboardCard.WEIGHT -> "${String.format(Locale.getDefault(), "%.1f", v)} ${UnitFormatter.massUnit(bodyUnits)}"
                else -> withUnit(v.roundToInt().toString())
            }
        }
    }
}

/** iOS `lastNightLine` — "Last night · <date>" where <date> is yesterday in "d MMM" form. */
@Composable
private fun heroVitalsLastNightLine(): String {
    val d = LocalDate.now().minusDays(1)
    return uiString(R.string.today_last_night_date, d.format(DateTimeFormatter.ofPattern("d MMM", Locale.getDefault())))
}

@Composable
private fun DisplayText.localized(): String = when (this) {
    is DisplayText.Resource -> uiString(id, *args.toTypedArray())
    is DisplayText.Dynamic -> value
}

@Composable
private fun localizedMetricValue(value: String): String = when (value) {
    NO_DATA -> uiString(R.string.today_no_data)
    STRESS_CALIBRATING -> com.noop.core.StudioText.t("Still measuring")
    else -> value
}

/**
 * Whether the Recovery Vitals card should explain its blanks with the HR-only note (#1801).
 *
 * Reads the flag from the SAME row the shown vitals came from. [carriedFromVitals] already decides that
 * for the date caption, so reusing it keeps the note and the numbers describing ONE night;
 * `day?.sleepHrOnly ?: vitalsDay?.sleepHrOnly` would instead fall through whenever today's flag is merely
 * unknown — every row scored before v36 — and caption today's blanks with a different night's staging.
 *
 * Gated on something actually being blank so a night that kept its vitals stays quiet, and on `== true`
 * so the tri-state reads correctly: null means "not known", which earns no claim either way.
 */
internal fun showsHrOnlyNote(
    day: DailyMetric?,
    vitalsDay: DailyMetric?,
    carriedFromVitals: Boolean,
    hrv: Double?,
    rhr: Int?,
): Boolean {
    val source = if (carriedFromVitals) vitalsDay else day
    return source?.sleepHrOnly == true && (hrv == null || rhr == null)
}

/** "d MMM · HH:mm–HH:mm" (#157); start-only when the end isn't after the start (zero/unknown span). */
private fun workoutCaption(row: WorkoutRow): String {
    val date = workoutDateFmt.format(Instant.ofEpochSecond(row.startTs))
    val start = workoutTimeFmt.format(Instant.ofEpochSecond(row.startTs))
    return if (row.endTs > row.startTs) {
        "$date · $start - ${workoutTimeFmt.format(Instant.ofEpochSecond(row.endTs))}"
    } else {
        "$date · $start"
    }
}

private fun workoutDuration(row: WorkoutRow): String {
    val seconds = row.durationS ?: (row.endTs - row.startTs).coerceAtLeast(0L).toDouble()
    if (seconds <= 0.0) return NO_DATA
    val totalMinutes = (seconds / 60.0).roundToInt()
    return if (totalMinutes >= 60) {
        "${totalMinutes / 60}h ${totalMinutes % 60}m"
    } else {
        "${totalMinutes}m"
    }
}

// The Vitality ring purple (#9b7bff) — no exact Palette token in this theme, so a fixed brand literal
// matching the iOS liquid Today's `liquidPurple` (Color(.sRGB, red:0x9b, green:0x7b, blue:0xff)). Used by
// the mini "Your cards" ring so Vitality reads the same purple as iOS.
private val LIQUID_PURPLE: Color = Color(red = 0x9b / 255f, green = 0x7b / 255f, blue = 0xff / 255f, alpha = 1f)

/** Group-separated integer display from a Double (e.g. 12 345 steps), matching the Apple Health tiles. A
 *  file-internal twin of the private [intString] so the dashboard rows format steps/calories identically. */
private fun intStringGrouped(v: Double): String {
    val n = v.roundToInt()
    return if (kotlin.math.abs(n) >= 1000) String.format(Locale.getDefault(), "%,d", n) else "$n"
}

private val workoutDateFmt: DateTimeFormatter =
    DateTimeFormatter.ofPattern("d MMM", Locale.getDefault()).withZone(ZoneId.systemDefault())

private val workoutTimeFmt: DateTimeFormatter =
    // Respect the device's 12-/24-hour locale (#337): "7:10 AM" where 12-hour is preferred, "19:10"
    // where 24-hour is, instead of forcing 24-hour on everyone.
    DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
        .withLocale(Locale.getDefault()).withZone(ZoneId.systemDefault())

private const val NO_DATA = "noop:no-data"
private const val STRESS_CALIBRATING = "noop:calibrating"

/** Fork: the Trends-origin hosted cards, drawn by Forge Trends' card from the shared core. */
@Composable
internal fun TrendHostCard(card: HostedCard, days: List<DailyMetric>, effortScale: EffortScale) {
    when (card) {
        HostedCard.TREND_HRV -> com.noop.ui.forge.ForgeHostedTrend(com.noop.core.CoreRead.Metric.Hrv)
        HostedCard.TREND_RESTING_HR -> com.noop.ui.forge.ForgeHostedTrend(com.noop.core.CoreRead.Metric.RestingHr)
        HostedCard.TREND_EFFORT -> com.noop.ui.forge.ForgeHostedTrend(com.noop.core.CoreRead.Metric.Effort)
        else -> Unit
    }
}
