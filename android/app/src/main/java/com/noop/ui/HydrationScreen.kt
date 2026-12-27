package com.noop.ui

import com.noop.core.StudioText
import com.noop.R
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.vectorResource
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.LocalCafe
import androidx.compose.material.icons.filled.LocalDrink
import androidx.compose.material.icons.filled.WaterDrop
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.analytics.HydrationGoal
import com.noop.analytics.HydrationStore
import com.noop.core.CoreWater
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.roundToInt

// MARK: - Hydration detail (MVP, opt-in, local-only) — LIQUID restyle
//
// Liquid finish (matching the liquid Today pilot — TodayScreen.kt / LiquidScreenSky.kt / LiquidPrimitives.kt):
// the day-of-sky settles behind the header (LiquidScreenSky, gated on the same showDayCycleBackground pref),
// the headline fill becomes a LiquidVessel (water in a vessel — the literal fit) with the litre figure
// counting up over it, the daily goal reads as a LiquidTube, and the quick-log controls are liquid-press
// tiles. Everything below stays crisp: the 7-day mini bars are a multi-bar chart (not a single value, so no
// tube), the flat cards keep the frosted surface. All data bindings, the pure HydrationGoal engine, and the
// local-only HydrationStore reads/writes are UNCHANGED — this is a restyle only. Mirrors the iOS HydrationView.

/** The reset accent blue (matches NoopButton's pinned iOS `StrandPalette.accent`: #234F9E / #60A0E0). */
private val hydrationAccent: Color
    @Composable get() = if (Palette.isLight) Color(0xFF234F9E) else Color(0xFF60A0E0)

// MARK: - Liquid hero tokens (shared with the liquid Today hero card)
//
// The frosted translucent near-black the hydration vessel floats on (mock rgba(13,14,20,.80)), so the vessel
// + the white count-up litre figure read crisp over the day-of-sky. Radius 26 + a white@0.11 hairline give
// the frosted-glass edge. Same numbers as the liquid Today heroCard (TodayScreen.kt LIQUID_HERO_*).
private val LIQUID_HERO_RADIUS = 26.dp

/**
 * The Hydration detail screen. The goal's effort bump uses today's Effort/strain (0..100) read from the
 * view-model's `today` row (null leaves the bump at 0). The screen reads/writes via [viewModel].repo;
 * the SharedPreferences-backed profile sex is read once. A log tap appends to the local-only day total
 * and refreshes the vessel + history.
 */
@Composable
fun HydrationScreen(viewModel: AppViewModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    val today by viewModel.today.collectAsStateWithLifecycle()
    val strain = today?.strain

    val sex = remember { ProfileStore.from(context).sex }
    val goalMl = remember(sex, strain) { HydrationGoal.dailyGoalMl(sex, strain) }
    // Every amount on this page, shown or entered, is in the wearer's unit; what is stored stays in millilitres.
    val units = remember { UnitPrefs.system(context) }
    val quick = remember(units) { CoreWater.quick(units) }
    fun drink(ml: Double): String = CoreWater.drink(ml, units).text

    // The liquid sky backdrop honours the SAME opt-out pref as the liquid Today (a user who turned the
    // day-cycle sky off gets the flat canvas here too). Mirrors iOS `showDayCycleBackground ? ... : nil`.
    val showDayCycleBackground = remember { NoopPrefs.showDayCycleBackground(context) }
    val skyBehindCards = remember { NoopPrefs.skyBehindCards(context) }

    // Today's running total + the per-day history, loaded off the gesture path and refreshed after a log.
    var totalMl by remember { mutableStateOf(0.0) }
    var history by remember { mutableStateOf<List<Pair<String, Double>>>(emptyList()) }
    // A simple reload key the log taps bump so the LaunchedEffect re-reads the store.
    var reloadTick by remember { mutableStateOf(0) }
    // #949: water imported from Health Connect. Already part of [totalMl]; read separately so the screen
    // can name where it came from rather than leaving an unexplained jump in the day figure.
    var importedMl by remember { mutableStateOf(0.0) }
    // Today's single drinks (#798), oldest first: tap one to correct it, the trash takes it back.
    var drinks by remember { mutableStateOf<List<HydrationStore.Drink>>(emptyList()) }
    LaunchedEffect(reloadTick) {
        totalMl = runCatching { HydrationStore.total(viewModel.repo) }.getOrDefault(0.0)
        history = runCatching { HydrationStore.history(viewModel.repo, days = 7) }.getOrDefault(emptyList())
        importedMl = runCatching { HydrationStore.importedTotal(viewModel.repo) }.getOrDefault(0.0)
        drinks = runCatching { HydrationStore.drinks(context, viewModel.repo) }.getOrDefault(emptyList())
    }

    // The wearer's own amount, a cup until they set one (iOS `customSizeML`), and the two uses of the amount field.
    var customMl by remember { mutableStateOf(HydrationStore.customSizeMl(context, quick.cupMl)) }
    var settingCustom by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<HydrationStore.Drink?>(null) }
    var confirmClear by remember { mutableStateOf(false) }

    fun change(block: suspend () -> Unit) {
        scope.launch {
            runCatching { block() }
            reloadTick += 1
        }
    }
    val log: (Int) -> Unit = { amount -> change { HydrationStore.log(context, viewModel.repo, amount) } }

    val fraction = if (goalMl > 0) (totalMl / goalMl).toFloat() else 0f
    val accent = hydrationAccent
    // The day beside its goal, figure and share from the core, as on Nutrition and the iPhone.
    val shown = remember(totalMl, goalMl) { CoreWater.total(totalMl, units, goalMl.toDouble()) }

    if (settingCustom) {
        AmountDialog(StudioText.t("Custom size"), accent, units, quick, customMl, onDismiss = { settingCustom = false }) { ml ->
            settingCustom = false
            customMl = ml
            HydrationStore.setCustomSizeMl(context, ml)
        }
    }
    editing?.let { drink ->
        AmountDialog(StudioText.t("Edit drink"), accent, units, quick, drink.ml, onDismiss = { editing = null }) { ml ->
            editing = null
            change { HydrationStore.update(context, viewModel.repo, drink.id, ml) }
        }
    }

    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text(StudioText.t("Clear today's water?")) },
            text = { Text(StudioText.t("Everything you logged by hand today is removed. Water from other apps stays.")) },
            confirmButton = {
                TextButton(onClick = { confirmClear = false; change { HydrationStore.clear(context, viewModel.repo) } }) {
                    Text(StudioText.t("Clear today"), color = Palette.statusCritical)
                }
            },
            dismissButton = { TextButton(onClick = { confirmClear = false }) { Text(StudioText.t("Cancel")) } },
        )
    }

    // PERF (#707): lazy scaffold — each top-level section is one `item { }`. Order + spacing unchanged
    // (LazyColumn reproduces the eager `spacedBy(20.dp)`); only on-screen cards compose + are
    // accessibility-walked. All children are unconditional, so every wrap is a bare `item { }`.
    //
    // LIQUID: the day-of-sky sits behind the header via the scaffold's topBackground slot (the pilot
    // pattern — LiquidScreenSky.kt), replacing the classic flat canvas. Gated on the day-cycle pref, so an
    // opted-out user still gets the plain surface. Mirrors the liquid Today scaffold.
    LazyScreenScaffold(
        title = uiString(R.string.l10n_hydration_screen_hydration_bdfb040f),
        subtitle = uiString(R.string.hydration_subtitle),
        topBackground = screenBackdropSlot(showDayCycleBackground, skyBehindCards),
        // Sky-behind-cards fills the viewport so the transparent cards reveal the sky the whole way
        // down (Today / Trends / Sleep / metric-detail parity - same two prefs, same two behaviours).
        fullBleedBackground = screenBackdropFullBleed(showDayCycleBackground, skyBehindCards),
    ) {
        // HERO — the day's intake as a LiquidVessel (water in a vessel: the literal fit), with the litre
        // figure counting up over it, floating on the frosted translucent-black liquid hero card so it reads
        // crisp on the day-of-sky. The daily goal is a LiquidTube beneath. Same fraction math + accent +
        // litre values as the GlowRing this replaced. Mirrors the iOS liquid hero idiom (HeroScoreVessel).
        item {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(LIQUID_HERO_RADIUS))
                    .background(Palette.heroFill.copy(alpha = Palette.heroFill.alpha * CardAppearance.opacity))
                    .border(1.dp, Palette.heroBorder.copy(alpha = Palette.heroBorder.alpha * CardAppearance.opacity), RoundedCornerShape(LIQUID_HERO_RADIUS))
                    .padding(20.dp),
            ) {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        // The vessel fills to the goal fraction in the hydration accent. It runs LIVE (per-frame
                        // slosh + tilt) once anything is logged today; a fresh empty day poses it static so the
                        // launch isn't fighting a live canvas. Honours Reduce Motion internally.
                        LiquidVessel(
                            value = fraction.toDouble().coerceIn(0.0, 1.0),
                            tint = accent,
                            animated = totalMl > 0.0,
                            modifier = Modifier.size(184.dp),
                        )
                        // The litre count-up over the vessel — white, tabular, a soft shadow for legibility,
                        // hit-transparent (clearAndSetSemantics + no clickable) so a tap falls THROUGH to the
                        // vessel (LiquidVessel owns its own tap→splash+haptic). Mirrors the iOS HeroScoreCell.
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier.clearAndSetSemantics {},
                        ) {
                            CountUpText(
                                value = shown.number,
                                format = { shown.counting(it) },
                                style = NoopType.number(40f, weight = FontWeight.Bold).copy(
                                    shadow = Shadow(
                                        color = Color.Black.copy(alpha = 0.5f),
                                        offset = Offset(0f, 1f),
                                        blurRadius = 6f,
                                    ),
                                ),
                                color = Color.White,
                            )
                            Text(
                                StudioText.t("of %@", CoreWater.total(goalMl.toDouble(), units).text),
                                style = NoopType.subhead,
                                color = Color.White.copy(alpha = 0.72f),
                            )
                        }
                    }
                    // DAILY GOAL — a genuine single-value progress bar, so it reads as a LiquidTube (static:
                    // it sits in a detail hero, not a live surface). Same goal fraction as the vessel.
                    LiquidTube(
                        frac = fraction.toDouble().coerceIn(0.0, 1.0),
                        tint = accent,
                        height = Metrics.progressHeight,
                        animated = false,
                        modifier = Modifier
                            .fillMaxWidth()
                            .semantics {
                                contentDescription =
                                    uiString(R.string.l10n_hydration_screen_kotlin_math_min_100_fraction_100_416d2889, shown.percent ?: 0)
                            },
                    )
                    Text(
                        uiString(R.string.l10n_hydration_screen_kotlin_math_min_100_fraction_100_72f2dfde, shown.percent ?: 0),
                        style = NoopType.footnote,
                        // On the card, not over the vessel: white vanished on the light hero fill.
                        color = Palette.textSecondary,
                    )
                }
            }
        }

        // Sip / Cup / Bottle, and under them the wearer's own amount (iOS `forgeAddCard`).
        item {
            SectionHeader(StudioText.t("Add a drink"))
        }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    quick.amounts.forEach { amount ->
                        LiquidLogTile(
                            label = amount.name,
                            spoken = amount.name + ", " + CoreWater.drink(amount.ml.toDouble(), units).spoken,
                            icon = vesselIcon(amount.vessel),
                            accent = accent,
                            modifier = Modifier.weight(1f),
                        ) { log(amount.ml) }
                    }
                }
                // The own size only when it is one: equal to Sip, Cup or Bottle it would be the same button twice.
                if (quick.amounts.any { it.ml == customMl }) {
                    NoopButton(StudioText.t("Set your own amount"), leadingIcon = Icons.Filled.WaterDrop,
                               kind = NoopButtonKind.Secondary, modifier = Modifier.fillMaxWidth()) { settingCustom = true }
                } else {
                    val spoken = StudioText.t("Log your own amount, %@", CoreWater.drink(customMl.toDouble(), units).spoken)
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        NoopButton(StudioText.t("Custom %@", drink(customMl.toDouble())), leadingIcon = Icons.Filled.WaterDrop,
                                   kind = NoopButtonKind.Secondary,
                                   modifier = Modifier.weight(1f).semantics { contentDescription = spoken }) { log(customMl) }
                        IconButton(onClick = { settingCustom = true }) {
                            Icon(Icons.Filled.Edit, contentDescription = StudioText.t("Set custom container size"), tint = Palette.textPrimary)
                        }
                    }
                }
                Text(quick.line, style = NoopType.footnote, color = Palette.textTertiary)
            }
        }

        // The drinks of the day, or what to do when there are none yet (iOS `forgeDrinks`).
        item {
            SectionHeader(StudioText.t("Today's drinks"))
        }
        item {
            NoopCard(padding = 18.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (drinks.isEmpty() && importedMl <= 0.0) {
                        // A day's total can stand without its single drinks (logged before the list, or restored).
                        Text(
                            if (totalMl > 0.0) StudioText.t("Today's total came without its single drinks. New ones are listed here.")
                            else uiString(R.string.l10n_hydration_screen_no_drinks_logged_yet_tap_sip_cc0d2f72),
                            style = NoopType.subhead,
                            color = Palette.textSecondary,
                        )
                    }
                    // #949: imported water on its own line, without a trash: it belongs to the app that logged it.
                    if (importedMl > 0.0) {
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(uiString(R.string.l10n_hydration_screen_from_health_connect_4ad037a3), style = NoopType.subhead,
                                 color = Palette.textSecondary, modifier = Modifier.weight(1f))
                            Text(drink(importedMl), style = NoopType.subhead.copy(fontWeight = FontWeight.SemiBold), color = Palette.textPrimary)
                        }
                    }
                    drinks.forEach { entry ->
                        DrinkRow(entry, units, accent, onEdit = { editing = entry }) {
                            change { HydrationStore.delete(context, viewModel.repo, entry.id) }
                        }
                    }
                    if (drinks.isNotEmpty()) {
                        Text(StudioText.t("Tap a drink to edit it, or use the trash to delete."), style = NoopType.footnote, color = Palette.textTertiary)
                    }
                    // Only what was logged by hand can be cleared; a single listed drink has its own trash.
                    if (totalMl - importedMl >= 1 && drinks.size != 1) {
                        TextButton(onClick = { confirmClear = true }, modifier = Modifier.fillMaxWidth()) {
                            Icon(Icons.Filled.Delete, contentDescription = null, tint = Palette.statusCritical, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(8.dp))
                            Text(StudioText.t("Clear today"), color = Palette.statusCritical)
                        }
                    }
                }
            }
        }

        // 7-DAY HISTORY — flat mini bars, today on the right. Kept CRISP: this is a multi-bar mini chart
        // (one bar per day), not a single-value progress bar, so a tube would flatten it — leave it as-is.
        item {
            NoopCard(padding = 18.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Overline(uiString(R.string.hydration_last_7_days))
                    HydrationHistoryBars(history = history, goalMl = goalMl, accent = accent, units = units)
                }
            }
        }

        item {
            Text(
                uiString(R.string.l10n_hydration_screen_a_simple_goal_that_adjusts_to_723dc08a),
                style = NoopType.footnote,
                color = Palette.textTertiary,
                textAlign = TextAlign.Start,
            )
        }
    }
}

@Composable
private fun vesselIcon(vessel: String): ImageVector = when (vessel) {
    "sip" -> Icons.Filled.WaterDrop
    "cup" -> Icons.Filled.LocalCafe
    "glass" -> Icons.Filled.LocalDrink
    else -> ImageVector.vectorResource(R.drawable.ic_water_bottle)
}

/**
 * One quick-log tile (Sip / Cup / Bottle) as a liquid-press control. The tile owns a single
 * [MutableInteractionSource] wired to BOTH its `clickable` and `Modifier.liquidPress`, so the whole tile
 * settles inward (0.975 scale / 0.86 alpha) on press — the iOS LiquidPressStyle feel — then fires [onLog].
 * A frosted card surface + an accent-tinted icon tile keep it on the liquid palette. Mirrors the iOS
 * hydration quick-add button.
 */
@Composable
private fun LiquidLogTile(
    label: String,
    spoken: String,
    icon: ImageVector,
    accent: Color,
    modifier: Modifier = Modifier,
    onLog: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    Column(
        modifier = modifier
            .liquidPress(interaction)
            .clip(RoundedCornerShape(Metrics.cardRadius))
            .frostedCardSurface(cornerRadius = Metrics.cardRadius)
            .clickable(
                interactionSource = interaction,
                indication = null,
                onClickLabel = StudioText.t("Log %@", spoken),
                onClick = onLog,
            )
            .padding(vertical = 14.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(RoundedCornerShape(9.dp))
                .background(accent.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = accent.legibleOnWash(0.14f), modifier = Modifier.size(17.dp))
        }
        Text(
            label,
            style = NoopType.headline.copy(fontWeight = FontWeight.SemiBold),
            color = Palette.textPrimary,
        )
    }
}

/**
 * The 7-day mini bar history: one flat rounded bar per day, height = day total ÷ goal (clamped to 1), with
 * the weekday initial beneath. Today's bar is the accent blue; prior days a muted accent. Empty days render
 * a faint track. Pure Compose Canvas + a row of labels (design-reset flat style, no gridlines/axes).
 */
@Composable
private fun HydrationHistoryBars(
    history: List<Pair<String, Double>>,
    goalMl: Int,
    accent: Color,
    units: UnitSystem,
) {
    if (history.isEmpty()) {
        com.noop.core.CoreCharts.missing(com.noop.core.CoreCharts.Need.ENTRIES, 0, 1)?.let { com.noop.ui.forge.MetricMissing(it) }
        return
    }
    val goal = goalMl.coerceAtLeast(1).toDouble()
    val track = Palette.textPrimary.copy(alpha = 0.10f)
    val priorBar = accent.copy(alpha = 0.45f)
    val lastIndex = history.lastIndex
    val maxMl = history.maxOf { it.second }
    // Scale the bars to the LARGER of the goal and the biggest day, so an over-goal day doesn't clip.
    val ceiling = kotlin.math.max(goal, maxMl).coerceAtLeast(1.0)

    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        com.noop.ui.forge.ReadableChart(history.size, { i -> history.getOrNull(i)?.let { (day, ml) ->
            com.noop.ui.forge.ChartReading(CoreWater.total(ml, units).text, vitalReadingDateLabel(day))
        } }, accent, history, inset = (-5).dp, end = (-5).dp) { held ->
        Canvas(modifier = held.fillMaxWidth().height(96.dp)) {
            val n = history.size
            val gap = 10.dp.toPx()
            val barW = (size.width - gap * (n - 1)) / n
            val corner = com.noop.ui.forge.ForgeChart.barRadius(6.dp).toPx()
            history.forEachIndexed { i, (_, ml) ->
                val x = i * (barW + gap)
                // Track (full-height faint bar).
                drawRoundRectBar(x, 0f, barW, size.height, corner, track)
                val frac = (ml / ceiling).toFloat().coerceIn(0f, 1f)
                if (frac > 0f) {
                    val h = size.height * frac
                    val color = if (i == lastIndex) accent else priorBar
                    drawRoundRectBar(x, size.height - h, barW, h, corner, color)
                }
            }
        }
        }
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            history.forEach { (dayKey, _) ->
                Text(
                    weekdayInitial(dayKey),
                    style = NoopType.overline.copy(letterSpacing = 0.2.sp),
                    color = Palette.textTertiary,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

/** Draw one rounded-rect bar via the Canvas draw scope (small helper so the bar loop stays readable). */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawRoundRectBar(
    x: Float,
    y: Float,
    w: Float,
    h: Float,
    corner: Float,
    color: Color,
) {
    drawRoundRect(
        color = color,
        topLeft = Offset(x, y),
        size = Size(w, h),
        cornerRadius = androidx.compose.ui.geometry.CornerRadius(corner, corner),
    )
}

/** The single-letter weekday for a yyyy-MM-dd key in the app's language, or "·" when unparseable. */
private fun weekdayInitial(dayKey: String): String =
    runCatching {
        LocalDate.parse(dayKey).dayOfWeek.getDisplayName(java.time.format.TextStyle.NARROW, Locale.getDefault())
    }.getOrDefault("·")

/** One logged drink: when and how much, tap to correct it, the trash to take it back (iOS `entryRow`). */
@Composable
private fun DrinkRow(entry: HydrationStore.Drink, units: UnitSystem, accent: Color, onEdit: () -> Unit, onDelete: () -> Unit) {
    val clock = com.noop.ui.forge.rememberClockFormatter()
    val time = remember(entry.at, clock) {
        java.time.Instant.ofEpochSecond(entry.at).atZone(java.time.ZoneId.systemDefault()).format(clock)
    }
    val amount = remember(entry.ml, units) { CoreWater.drink(entry.ml.toDouble(), units) }
    val spoken = StudioText.t("Logged %@ at %@", amount.spoken, time)
    val deleting = StudioText.t("Delete the drink of %@ logged at %@", amount.spoken, time)
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier.weight(1f).heightIn(min = 44.dp)
                .clickable(onClickLabel = StudioText.t("Tap to edit the amount"), onClick = onEdit)
                .semantics { contentDescription = spoken },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(Icons.Filled.WaterDrop, contentDescription = null, tint = accent, modifier = Modifier.size(16.dp))
            Text(time, style = NoopType.subhead, color = Palette.textSecondary, modifier = Modifier.weight(1f).clearAndSetSemantics { })
            Text(amount.text, style = NoopType.subhead.copy(fontWeight = FontWeight.SemiBold), color = Palette.textPrimary,
                 modifier = Modifier.clearAndSetSemantics { })
        }
        IconButton(onClick = onDelete) {
            Icon(Icons.Filled.Delete, contentDescription = deleting, tint = Palette.textTertiary, modifier = Modifier.size(18.dp))
        }
    }
}

/**
 * One amount in the wearer's unit, for a drink that is corrected and for the own size (iOS `HydrationAmountSheet`). Save
 * is disabled until the core reads the number as an amount ([CoreWater.typed]); [onSave] gets millilitres.
 */
@Composable
private fun AmountDialog(
    title: String,
    accent: Color,
    units: UnitSystem,
    quick: CoreWater.Quick,
    initialMl: Int,
    onDismiss: () -> Unit,
    onSave: (Int) -> Unit,
) {
    // The amount as it stands; left alone it is saved as it was, so an ounce rounding never moves it.
    val initial = remember { CoreWater.drink(initialMl.toDouble(), units).number.roundToInt().toString() }
    var text by remember { mutableStateOf(initial) }
    val parsed = remember(text) { if (text == initial) initialMl else CoreWater.typed(text, units) }
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Palette.surfaceOverlay,
        title = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Filled.WaterDrop,
                    contentDescription = null,
                    tint = accent,
                    modifier = Modifier.size(20.dp),
                )
                Spacer(Modifier.width(10.dp))
                Text(title, style = NoopType.title2, color = Palette.textPrimary)
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = text,
                    onValueChange = { new -> text = new.filter { it.isDigit() }.take(5) },
                    label = { Text(StudioText.t("Amount (%@)", quick.unit), style = NoopType.footnote) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = Palette.textPrimary,
                        unfocusedTextColor = Palette.textPrimary,
                        cursorColor = accent,
                        focusedBorderColor = accent,
                        unfocusedBorderColor = androidx.compose.ui.graphics.Color.Transparent,
                        focusedLabelColor = accent,
                        unfocusedLabelColor = Palette.textSecondary,
                        focusedContainerColor = Palette.surfaceInset,
                        unfocusedContainerColor = Palette.surfaceInset,
                    ),
                    modifier = Modifier.fillMaxWidth(),
                )
                Text(
                    StudioText.t("Enter any amount from 1 to %@.", quick.largest),
                    style = NoopType.footnote,
                    color = if (text.isNotEmpty() && parsed == null) Palette.statusWarningForeground else Palette.textTertiary,
                )
            }
        },
        confirmButton = {
            TextButton(onClick = { parsed?.let(onSave) }, enabled = parsed != null) {
                Text(StudioText.t("Save"), color = if (parsed != null) accent else Palette.textTertiary)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(uiString(R.string.l10n_hydration_screen_cancel_77dfd213), color = Palette.textSecondary)
            }
        },
    )
}
