package com.noop.ui.forge

import com.noop.core.ChartReference
import com.noop.core.ChartFigure
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import com.noop.core.CoreEnergyPlan
import com.noop.core.StudioText
import com.noop.ui.legibleOnWash
import com.noop.ui.solidButtonColors
import kotlinx.coroutines.launch
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.sp
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.draw.clip
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Hotel
import androidx.compose.material.icons.rounded.SwapHoriz
import androidx.compose.material.icons.rounded.Weekend
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.automirrored.rounded.DirectionsWalk
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.background
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreEnergyDetail
import com.noop.core.CoreRead
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.roundToInt

/**
 * Fork (DX23876), Forge parity 2026-11: the Energy page as iOS's `ForgeEnergyView`. One question first, "how much have
 * I burned, against a usual day?", answered by one ring: resting and active energy as two arcs, a usual day as the
 * full circle. Under it what was eaten and the balance, where the energy went, the day's curve against other days,
 * the last 30 days as bars a tap selects, and where the figures come from. The shared core reads and prices every
 * figure (`energy.detail`, a usual day from `EnergyUsualDay`); this page only draws them.
 */
@Composable
internal fun ForgeEnergyDetailPage(onBack: () -> Unit, fromPlan: Boolean = false) {
    // The plan opens over this page and comes back to it; opened from the plan, the row would only lead in a circle.
    var planOpen by remember { mutableStateOf(false) }
    if (planOpen) {
        androidx.activity.compose.BackHandler { planOpen = false }
        ForgeEnergyPlanPage(onBack = { planOpen = false }, onDetail = { planOpen = false })
        return
    }
    val context = LocalContext.current
    var day by remember { mutableStateOf<String?>(null) }
    var comparison by remember { mutableStateOf("sevenDay") }
    // The page opens on today as it last read it in this process (`ForgeTabCache`) and reads again behind it.
    val openingKey = "energy.detail.${com.noop.ui.logicalDayNow()}"
    var detail by remember { mutableStateOf(ForgeTabCache.get<CoreEnergyDetail.Detail>(openingKey)) }
    var loaded by remember { mutableStateOf(detail != null) }
    var series by remember { mutableStateOf("burned") }
    var quality by remember { mutableStateOf(false) }
    var scale by remember { mutableStateOf(ForgeTabCache.get<CoreEnergyPlan.Scale>("energy.scale")) }
    var scaleRevision by remember { mutableStateOf(0) }
    LaunchedEffect(day, comparison, scaleRevision) {
        val opening = day == null && comparison == "sevenDay"
        detail = withContext(Dispatchers.IO) {
            CoreRead.open(context); CoreEnergyDetail.read(context, day, comparison, dismissedTrainingWorkouts(context))
        }.also { if (opening) ForgeTabCache.put(openingKey, it) }
        loaded = true
    }
    LaunchedEffect(scaleRevision) {
        scale = ForgeTabCache.put("energy.scale", withContext(Dispatchers.IO) { CoreEnergyPlan.scale(context, dismissedTrainingWorkouts(context)) })
    }
    val scope = rememberCoroutineScope()
    fun scaleAction(action: String) {
        scope.launch { withContext(Dispatchers.IO) { CoreEnergyPlan.scaleAction(context, action) }; scaleRevision++ }
    }
    if (quality) {
        androidx.activity.compose.BackHandler { quality = false }
        detail?.let { QualityPage(it) { quality = false } }
        return
    }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_en_title), onBack)
        val d = detail
        if (d == null) {
            if (!loaded) ForgePageLoading(3)
            return@SettingsColumn
        }
        val isToday = d.day == d.today
        DayStepper(d, onDay = { day = it })
        val s = d.selected
        val eaten = d.intake[d.day]
        if (s != null && (s.total != null || eaten != null)) {
            Hero(s, d, eaten, isToday)
            Parts(s, d)
            scale?.let { ScaleCard(it, ::scaleAction) }
            RateCard(d, isToday, comparison) { comparison = it }
        } else {
            EmptyCard(isToday)
        }
        if (d.summaries.isNotEmpty()) History(d, series, onSeries = { series = it }, onDay = { day = it })
        // One place explains the page, as on iOS: the words, the picture and where the day's figure comes from.
        MetricMeaning("energy") {
            ExplainerEnergyBars()
            Text(stringResource(R.string.forge_ex_energy_text), style = Forge.type.body, color = Forge.colors.textSecondary)
            if (s != null) ForgeLinkRow(stringResource(R.string.forge_en_quality), s.compactLine ?: s.sourceLabel) { quality = true }
        }
        if (!fromPlan) ForgeTitledCard(title = null, blurb = null) {
            ForgeLinkRow(stringResource(R.string.f_energy_plan), null) { planOpen = true }
        }
    }
}

private fun kcalText(v: Double): String = NumberFormat.getIntegerInstance(Locale.getDefault()).format(v.roundToInt())

/** iOS `ForgeScaleCard`: the scale against the strap, its proposal, the correction in use, or what is still missing. */
@Composable
private fun ScaleCard(s: CoreEnergyPlan.Scale, onAction: (String) -> Unit) {
    val colors = Forge.colors
    // The watch is named where the copy says what measured the days, as iOS `ForgeScaleCard` does for the Apple Watch.
    val watch = com.noop.ui.rememberWatchActive()
    fun pct(f: Double): String {
        val p = ((f - 1) * 100).roundToInt()
        return (if (p > 0) "+" else if (p < 0) "−" else "") + kotlin.math.abs(p) + " %"
    }
    EnergySection(stringResource(R.string.energy_scale_title))
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            when (s.status) {
                "proposed" -> {
                    val scaleKcal = s.scaleKcal; val strapKcal = s.strapKcal
                    if (scaleKcal != null && strapKcal != null) {
                        Text(stringResource(if (watch) R.string.energy_scale_proposal_watch else R.string.energy_scale_proposal, kcalText(scaleKcal), kcalText(strapKcal)),
                             style = Forge.type.body, color = colors.text)
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                        androidx.compose.material3.Button(colors = solidButtonColors(), onClick = { onAction("accept") }) { Text(stringResource(R.string.energy_scale_accept)) }
                        androidx.compose.material3.OutlinedButton(onClick = { onAction("decline") }) { Text(stringResource(R.string.energy_scale_decline)) }
                    }
                }
                "active" -> {
                    val since = s.sinceDay?.let { d -> runCatching { java.time.LocalDate.parse(d).format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM)) }.getOrDefault(d) } ?: ""
                    Text(stringResource(R.string.energy_scale_active, since, pct(s.factor)), style = Forge.type.body, color = colors.text)
                    if (s.holding) Text(stringResource(R.string.energy_scale_holding), style = Forge.type.caption, color = colors.textSecondary)
                    androidx.compose.material3.OutlinedButton(onClick = { onAction("off") }) { Text(stringResource(R.string.energy_scale_off)) }
                }
                "off" -> {
                    Text(stringResource(if (watch) R.string.energy_scale_offstate_watch else R.string.energy_scale_offstate), style = Forge.type.body, color = colors.text)
                    androidx.compose.material3.OutlinedButton(onClick = { onAction("on") }) { Text(stringResource(R.string.energy_scale_on)) }
                }
                else -> {
                    val direction = s.earlyDirection.takeIf { !s.holding && !s.tooUncertain }
                    // Everything is logged and only the six weeks are missing: the first look says that itself. A line before
                    // it told the reader the scale cannot speak yet, right above what it says.
                    val onlyEarly = direction != null && s.scaleKcal == null && s.completeDays >= 21 && s.weighIns >= 10
                    val line = when {
                        onlyEarly -> null
                        s.holding -> stringResource(R.string.energy_scale_holding)
                        s.tooUncertain -> stringResource(R.string.energy_scale_uncertain)
                        s.scaleKcal != null && s.strapKcal != null -> StudioText.t(
                            if (watch) "Your weigh-ins say %@ kcal a day, your Apple Watch %@." else "Your weigh-ins say %@ kcal a day, the strap %@.",
                            kcalText(s.scaleKcal), kcalText(s.strapKcal))
                        s.scaleKcal != null -> StudioText.t(
                            "Your weigh-ins say %@ kcal a day. The strap has no figure for these days yet.", kcalText(s.scaleKcal))
                        s.completeDays >= 21 && s.weighIns >= 10 -> StudioText.t(
                            "Enough logged days and weigh-ins are there. Your scale can speak once they cover six weeks.")
                        // Counters stop at their target, as on iOS: "28 of 21" read as a mistake.
                        else -> stringResource(if (watch) R.string.energy_scale_missing_watch else R.string.energy_scale_missing,
                                               minOf(s.completeDays, 21), minOf(s.weighIns, 10))
                    }
                    if (line != null) Text(line, style = Forge.type.body, color = colors.textSecondary)
                    if (direction != null) {
                        Text(when (direction) {
                                 "more" -> stringResource(if (watch) R.string.energy_scale_early_more_watch else R.string.energy_scale_early_more, s.earlyPercent)
                                 "less" -> stringResource(if (watch) R.string.energy_scale_early_less_watch else R.string.energy_scale_early_less, s.earlyPercent)
                                 else -> stringResource(if (watch) R.string.energy_scale_early_same_watch else R.string.energy_scale_early_same)
                             }, style = if (onlyEarly) Forge.type.body else Forge.type.caption, color = colors.textSecondary)
                    }
                }
            }
        }
    }
}

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun DayStepper(d: CoreEnergyDetail.Detail, onDay: (String) -> Unit) {
    val colors = Forge.colors
    val date = LocalDate.parse(d.day)
    val today = LocalDate.parse(d.today)
    val oldest = today.minusDays(29)
    val label = when (date) {
        today -> stringResource(R.string.forge_en_today)
        today.minusDays(1) -> stringResource(R.string.forge_en_yesterday)
        else -> date.format(DateTimeFormatter.ofPattern(com.noop.ui.displayDatePattern("EEEEdMMM"), Locale.getDefault()))
    }
    var picking by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        IconButton(enabled = date.isAfter(oldest), onClick = { onDay(date.minusDays(1).toString()) }) {
            Icon(Icons.AutoMirrored.Rounded.KeyboardArrowLeft, contentDescription = stringResource(R.string.forge_en_prev),
                 tint = if (date.isAfter(oldest)) colors.text else colors.textTertiary)
        }
        Spacer(Modifier.weight(1f))
        val spoken = stringResource(R.string.forge_join_dot, stringResource(R.string.forge_en_choose_date), label)
        Row(Modifier.clip(CircleShape).background(colors.surface).clickable(role = Role.Button) { picking = true }
                .semantics { contentDescription = spoken }.padding(horizontal = 14.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Icon(Icons.Rounded.CalendarMonth, null, tint = colors.accent, modifier = Modifier.size(16.dp))
        }
        Spacer(Modifier.weight(1f))
        IconButton(enabled = date.isBefore(today), onClick = { onDay(date.plusDays(1).toString()) }) {
            Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, contentDescription = stringResource(R.string.forge_en_next),
                 tint = if (date.isBefore(today)) colors.text else colors.textTertiary)
        }
    }
    if (picking) {
        val zone = java.time.ZoneOffset.UTC
        val state = androidx.compose.material3.rememberDatePickerState(
            initialSelectedDateMillis = date.atStartOfDay(zone).toInstant().toEpochMilli(),
            selectableDates = object : androidx.compose.material3.SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean {
                    val dd = java.time.Instant.ofEpochMilli(utcTimeMillis).atZone(zone).toLocalDate()
                    return !dd.isBefore(oldest) && !dd.isAfter(today)
                }
            })
        androidx.compose.material3.DatePickerDialog(onDismissRequest = { picking = false }, confirmButton = {
            androidx.compose.material3.TextButton(onClick = {
                state.selectedDateMillis?.let { onDay(java.time.Instant.ofEpochMilli(it).atZone(zone).toLocalDate().toString()) }
                picking = false
            }) { Text(stringResource(R.string.forge_g_done)) }
        }) { androidx.compose.material3.DatePicker(state) }
    }
}

/** The ring alone and centred, the line under it, then the day's figures, the balance and the forecast. */
@Composable
private fun Hero(s: CoreEnergyDetail.Summary, d: CoreEnergyDetail.Detail, eaten: Double?, isToday: Boolean) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
            EnergyRing(s.basal, s.everyday, s.active, s.total, d.usualTotal, Modifier.padding(top = 4.dp).size(200.dp))
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                if (s.total != null) Text(stringResource(if (isToday) R.string.forge_en_burned_so_far else R.string.forge_en_burned),
                                          style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                usualLine(s.total, d.usualTotal)?.let {
                    Text(it, style = Forge.type.caption, color = colors.textSecondary, textAlign = TextAlign.Center)
                }
            }
            if (s.total != null || eaten != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Figure(ForgeTokens.StrandPalette.forgeEnergyResting.resolve(), stringResource(R.string.forge_en_resting), s.basal, Modifier.weight(1f))
                    if ((s.everyday ?: 0.0) > 0) {
                        Figure(ForgeTokens.StrandPalette.forgeEnergyEveryday.resolve(), stringResource(R.string.forge_en_everyday), s.everyday, Modifier.weight(1f))
                    }
                    Figure(ForgeTokens.StrandPalette.forgeEnergyActive.resolve(), stringResource(R.string.forge_en_active), s.active, Modifier.weight(1f))
                    if (eaten != null) Figure(colors.charge, stringResource(R.string.forge_en_eaten), eaten, Modifier.weight(1f))
                }
            }
            if (eaten != null && s.total != null) Balance(eaten, s.total, isToday)
            if (isToday && s.projectedLow != null && s.projectedHigh != null) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.Bedtime, null, tint = colors.textSecondary, modifier = Modifier.size(14.dp))
                    Text(stringResource(R.string.forge_en_tonight, kcalText(s.projectedLow), kcalText(s.projectedHigh)),
                         style = Forge.type.caption, color = colors.textSecondary)
                }
            }
            if (!isToday && s.likelyLow != null && s.likelyHigh != null) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.SwapHoriz, null, tint = colors.textSecondary, modifier = Modifier.size(14.dp))
                    Text(stringResource(if (s.likelyByScale) R.string.forge_en_likely_scale else R.string.forge_en_likely,
                                        kcalText(s.likelyLow), kcalText(s.likelyHigh)),
                         style = Forge.type.caption, color = colors.textSecondary)
                }
            }
            d.note?.let {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.Rounded.Info, null, tint = colors.textSecondary, modifier = Modifier.size(14.dp).padding(top = 1.dp))
                    Text(it, style = Forge.type.caption, color = colors.textSecondary)
                }
            }
        }
    }
}

/** The day against a usual one, in words, as iOS's `usualLine`. */
@Composable
private fun usualLine(total: Double?, usual: Double?): String? {
    if (usual == null || total == null || total <= 0) return null
    val gap = total - usual
    return when {
        kotlin.math.abs(gap) < 50 -> stringResource(R.string.forge_en_usual)
        gap < 0 -> stringResource(R.string.forge_en_short, kcalText(-gap))
        else -> stringResource(R.string.forge_en_past, kcalText(gap))
    }
}

@Composable
private fun Figure(color: Color, title: String, value: Double?, modifier: Modifier) {
    val colors = Forge.colors
    Column(modifier.clip(RoundedCornerShape(ForgeMetrics.innerRadius)).background(colors.canvas).padding(vertical = 12.dp),
           horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(value?.let(::kcalText) ?: "–", style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = colors.text, maxLines = 1)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(color))
            Text(title, style = Forge.type.caption, color = colors.textSecondary, maxLines = 2)
        }
    }
}

/** iOS's `ForgeEnergyRing`: resting, everyday, then active on a circle a usual day fills, the total in the middle. */
@Composable
private fun EnergyRing(resting: Double?, everyday: Double?, active: Double?, total: Double?, usual: Double?, modifier: Modifier) {
    val colors = Forge.colors
    val rest = ForgeTokens.StrandPalette.forgeEnergyResting.resolve()
    val daily = ForgeTokens.StrandPalette.forgeEnergyEveryday.resolve()
    val act = ForgeTokens.StrandPalette.forgeEnergyActive.resolve()
    val track = act.copy(alpha = 0.16f)
    val scale = maxOf(usual ?: 0.0, total ?: 0.0, 1.0)
    val split = resting != null && active != null && resting + active > 0
    val restFraction = if (total == null || total <= 0) 0.0 else if (split) resting!! / scale else total / scale
    val everydayFraction = if (split && (everyday ?: 0.0) > 0) everyday!! / scale else 0.0
    val activeFraction = if (split) active!! / scale else 0.0
    val drawn = remember { androidx.compose.animation.core.Animatable(0f) }
    LaunchedEffect(restFraction, activeFraction) { drawn.snapTo(0f); drawn.animateTo(1f, androidx.compose.animation.core.tween(900)) }
    val noData = stringResource(R.string.forge_no_data)
    Box(modifier.semantics(mergeDescendants = true) {}, contentAlignment = Alignment.Center) {
        Canvas(Modifier.matchParentSize()) {
            val w = 16.dp.toPx()
            val inset = w / 2
            val arcSize = Size(size.width - w, size.height - w)
            drawArc(track, 0f, 360f, false, Offset(inset, inset), arcSize, style = Stroke(w))
            fun arc(from: Double, to: Double, c: Color) {
                val f = (minOf(from, 1.0) * drawn.value).toFloat(); val t = (minOf(to, 1.0) * drawn.value).toFloat()
                if (t > f) drawArc(c, -90f + 360f * f, 360f * (t - f), false, Offset(inset, inset), arcSize, style = Stroke(w, cap = StrokeCap.Round))
            }
            arc(0.0, restFraction, rest)
            arc(restFraction, restFraction + everydayFraction, daily)
            arc(restFraction + everydayFraction, restFraction + everydayFraction + activeFraction, act)
        }
        if (total == null) {
            Text(noData, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary,
                 textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 22.dp))
        } else {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(kcalText(total), style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.display, fontWeight = FontWeight.Bold), color = colors.text, maxLines = 1)
                Text("kcal", style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary)
            }
        }
    }
}

/** iOS's `ForgeEnergyBalance`: eaten against burned as one bar either side of zero. */
@Composable
private fun Balance(eaten: Double, burned: Double, isToday: Boolean) {
    val colors = Forge.colors
    val balance = eaten - burned
    val magnitude = (kotlin.math.abs(balance) / maxOf(burned, 1.0)).coerceAtMost(1.0).toFloat()
    val tint = if (balance > 0) colors.effort else colors.charge
    val mid = colors.text.copy(alpha = 0.6f)
    val ground = colors.canvas
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text(stringResource(if (isToday) R.string.forge_en_balance_so_far else R.string.forge_en_balance), style = Forge.type.caption,
                 color = colors.textSecondary, modifier = Modifier.weight(1f))
            Text((if (balance > 0) "+" else if (balance < 0) "−" else "") + kcalText(kotlin.math.abs(balance)) + " kcal",
                 style = Forge.type.headline, color = colors.text)
        }
        Canvas(Modifier.fillMaxWidth().height(10.dp).clip(CircleShape)) {
            val half = size.width / 2
            drawRect(ground)
            val len = half * magnitude
            drawRect(tint, Offset(if (balance > 0) half else half - len, 0f), Size(len, size.height))
            drawRect(mid, Offset(half - 1.dp.toPx(), 0f), Size(2.dp.toPx(), size.height))
        }
        Row {
            Text(stringResource(R.string.forge_en_deficit), style = Forge.type.caption.copy(fontSize = ForgeDisplaySize.caption2), color = colors.textTertiary,
                 modifier = Modifier.weight(1f))
            Text(stringResource(R.string.forge_en_surplus), style = Forge.type.caption.copy(fontSize = ForgeDisplaySize.caption2), color = colors.textTertiary)
        }
    }
}

/** "Where it comes from": basal burn, daily movement and training with their share, on a day with a minute grid. */
@Composable
private fun Parts(s: CoreEnergyDetail.Summary, d: CoreEnergyDetail.Detail) {
    val total = s.total ?: return
    val movement = d.movementKcal ?: return
    val training = d.trainingKcal ?: return
    if (total <= 0) return
    EnergySection(stringResource(R.string.forge_en_where))
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        PartRow(Icons.Rounded.Hotel, ForgeTokens.StrandPalette.forgeEnergyResting.resolve(), stringResource(R.string.forge_en_basal),
                s.basal ?: s.bmr24h, s.basal?.let { it / total })
        HubDivider()
        val everyday = s.everyday
        if (everyday != null && everyday > 0) {
            val digestion = s.digestion?.takeIf { it > 0 }?.let { kcal ->
                "\n\n" + stringResource(if (s.digestionFromLog) R.string.forge_en_digest_logged else R.string.forge_en_digest_standard,
                                          kotlin.math.round(kcal).toInt())
            } ?: ""
            PartRow(Icons.Rounded.Weekend, ForgeTokens.StrandPalette.forgeEnergyEveryday.resolve(),
                    stringResource(R.string.forge_en_everyday), everyday, everyday / total,
                    info = { ExplainerInfoButton(R.string.forge_en_everyday,
                                                 stringResource(R.string.forge_en_everyday_explain) + digestion) { ExplainerEverydayBars() } })
            HubDivider()
        }
        PartRow(Icons.AutoMirrored.Rounded.DirectionsWalk, ForgeTokens.StrandPalette.forgeEnergyMovement.resolve(),
                stringResource(R.string.forge_en_movement), movement, movement / total)
        HubDivider()
        PartRow(Icons.Rounded.FitnessCenter, ForgeTokens.StrandPalette.forgeEnergyTraining.resolve(),
                stringResource(R.string.forge_en_training), training, training / total)
    }
}

@Composable
private fun EnergySection(title: String) {
    ForgeSectionLabel(title, Forge.type.title2.copy(fontWeight = FontWeight.Bold), Forge.sceneInk.text,
                      Modifier.padding(top = ForgeMetrics.space3))
}

@Composable
private fun PartRow(icon: androidx.compose.ui.graphics.vector.ImageVector, tint: Color, title: String, value: Double?, share: Double?,
                    info: (@Composable () -> Unit)? = null) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space4, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(Modifier.size(32.dp).clip(CircleShape).background(tint.copy(alpha = 0.14f)), contentAlignment = Alignment.Center) {
            Icon(icon, null, tint = tint.legibleOnWash(0.14f), modifier = Modifier.size(16.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.Bottom) {
                Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text,
                     modifier = if (info == null) Modifier.weight(1f) else Modifier)
                if (info != null) { info(); Spacer(Modifier.weight(1f)) }
                Text(value?.let(::kcalText) ?: "–", style = Forge.type.headline, color = colors.text)
                Text(stringResource(R.string.forge_join_space, "", "kcal"), style = Forge.type.caption, color = colors.textSecondary)
            }
            if (share != null) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    val track = colors.inset
                    Canvas(Modifier.weight(1f).height(6.dp).clip(CircleShape)) {
                        drawRect(track)
                        drawRect(tint, size = Size(size.width * share.coerceIn(0.0, 1.0).toFloat(), size.height))
                    }
                    Text(NumberFormat.getPercentInstance(Locale.getDefault()).format(share.coerceIn(0.0, 1.0)),
                         style = Forge.type.caption.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary,
                         textAlign = TextAlign.End, modifier = Modifier.width(36.dp))
                }
            }
        }
    }
}

@Composable
private fun EmptyCard(isToday: Boolean) {
    val colors = Forge.colors
    val tint = ForgeArea.ENERGY.accent(or = ForgeTokens.StrandPalette.forgeEnergyActive.resolve())
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Box(Modifier.size(48.dp).clip(CircleShape).background(tint.copy(alpha = 0.14f)), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.LocalFireDepartment, null, tint = tint.legibleOnWash(0.14f))
            }
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(stringResource(if (isToday) R.string.forge_en_nothing_today else R.string.forge_en_nothing_day),
                     style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
                Text(stringResource(R.string.forge_en_appears), style = Forge.type.caption, color = colors.textSecondary)
            }
        }
    }
}

/** The last 30 days as bars of the chosen series; a tap on a bar opens that day. Today stays out. */
@Composable
private fun History(d: CoreEnergyDetail.Detail, series: String, onSeries: (String) -> Unit, onDay: (String) -> Unit) {
    val colors = Forge.colors
    val rest = ForgeTokens.StrandPalette.forgeEnergyResting.resolve()
    val daily = ForgeTokens.StrandPalette.forgeEnergyEveryday.resolve()
    val act = ForgeTokens.StrandPalette.forgeEnergyActive.resolve()
    // Finished days only: d.today is the logical day (04:00 roll), so the calendar row after midnight is younger still.
    val days = d.summaries.filter { it.day < d.today }.sortedBy { it.day }
    data class Bar(val day: String, val parts: List<Pair<Double, Color>>)
    val bars = days.mapNotNull { s ->
        when (series) {
            "eaten" -> d.intake[s.day]?.let { Bar(s.day, listOf(it to colors.charge)) }
            "balance" -> { val e = d.intake[s.day]; val t = s.total
                if (e == null || t == null) null else (e - t).let { b -> Bar(s.day, listOf(b to if (b > 0) colors.effort else colors.charge)) } }
            else -> { val t = s.total
                if (t == null || t <= 0) null
                else if (s.basal != null && s.active != null && s.basal + s.active > 0)
                    Bar(s.day, listOfNotNull(s.basal to rest, s.everyday?.takeIf { it > 0 }?.let { it to daily }, s.active to act))
                else Bar(s.day, listOf(t to rest)) }
        }
    }
    EnergySection(stringResource(R.string.forge_en_last30))
    if (d.intake.isNotEmpty()) {
        Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(colors.inset).padding(2.dp)) {
            listOf("burned" to R.string.forge_en_burned, "eaten" to R.string.forge_en_eaten, "balance" to R.string.forge_en_balance).forEach { (key, label) ->
                val on = series == key
                Text(stringResource(label), style = Forge.type.footnote.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                     color = colors.text, textAlign = TextAlign.Center,
                     modifier = Modifier.weight(1f).clip(RoundedCornerShape(7.dp)).background(if (on) colors.surface else Color.Transparent)
                         .clickable(role = Role.Tab) { onSeries(key) }.padding(vertical = 6.dp))
            }
        }
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
        if (bars.isEmpty()) {
            Text(stringResource(R.string.forge_en_nothing_logged), style = Forge.type.caption, color = colors.textSecondary,
                 modifier = Modifier.fillMaxWidth().height(120.dp))
            return@ForgeCard
        }
        val usual = d.usualTotal.takeIf { series == "burned" }
        val balance = series == "balance"
        val values = bars.map { b -> b.parts.sumOf { it.first } }
        val low = if (balance) minOf(values.min(), 0.0) else 0.0
        val high = if (balance) maxOf(values.max(), 0.0) else maxOf(values.max(), usual ?: 0.0)
        val pad = if (balance) maxOf(100.0, (high - low) * 0.12) else 0.0
        val lo = low - pad
        val hi = if (balance) high + pad else maxOf(high * 1.12, 100.0)
        val first = LocalDate.parse(d.today).minusDays(29)
        val ruler = colors.textSecondary
        val zero = colors.textTertiary
        // The shown day in full colour, the others quieter; today has no bar yet, so the newest finished day stands for it.
        val lit = bars.firstOrNull { it.day == d.day }?.day ?: bars.maxOf { it.day }
        val measurer = androidx.compose.ui.text.rememberTextMeasurer()
        val axisStyle = Forge.type.caption.copy(color = colors.textTertiary)
        // The scale on the right, as on the iPhone.
        val marks = ForgeChart.ticks(lo, hi).map { it to measurer.measure(kcalText(it), axisStyle, maxLines = 1) }
        val axisRoom = marks.maxOf { it.second.size.width } + with(androidx.compose.ui.platform.LocalDensity.current) { 6.dp.toPx() }
        val label = stringResource(when (series) {
            "eaten" -> R.string.forge_en_eaten
            "balance" -> R.string.forge_en_balance
            else -> R.string.forge_en_burned
        })
        // Thirty places, one per day: held, a day is read; a tap still opens it.
        val byDay = bars.associateBy { it.day }
        val axisDp = with(androidx.compose.ui.platform.LocalDensity.current) { axisRoom.toDp() }
        ReadableChart(30, { i ->
            val day = first.plusDays(i.toLong()).toString()
            val b = byDay[day]
            ChartReading(b?.let { "${kcalText(it.parts.sumOf { p -> p.first })} kcal" }.orEmpty(), shortDay(day),
                         if (b == null) StudioText.t("No data") else null)
        }, bars.first().parts.first().second, bars, rest = java.time.temporal.ChronoUnit.DAYS.between(first, LocalDate.parse(lit)).toInt().takeIf { it in 0..29 },
            end = axisDp, y = { i -> byDay[first.plusDays(i.toLong()).toString()]?.let { b ->
                ((hi - b.parts.sumOf { it.first }) / (hi - lo)).toFloat() * size.height
            } }) { reading ->
        Canvas(Modifier.fillMaxWidth().height(190.dp).then(reading)
                .spokenChart(label, values, ChartFigure.Number(unit = "kcal"), usual?.let { ChartReference.USUAL to it })
                .pointerInput(bars) {
                    detectTapGestures { pos ->
                        val idx = (pos.x / (size.width - axisRoom) * 30).toInt().coerceIn(0, 29)
                        val dayKey = first.plusDays(idx.toLong()).toString()
                        if (d.summaries.any { it.day == dayKey }) onDay(dayKey)
                    }
                }) {
            val plot = size.width - axisRoom
            val slot = plot / 30
            val corner = CornerRadius(minOf(ForgeChart.barRadius(3.dp).toPx(), slot * 0.35f))
            fun y(v: Double) = ((hi - v) / (hi - lo)).toFloat() * size.height
            marks.forEach { (v, text) ->
                forgeGridLine(colors.divider, y(v), right = plot)
                drawText(text, topLeft = Offset(size.width - text.size.width, (y(v) - text.size.height / 2f).coerceIn(0f, size.height - text.size.height)))
            }
            bars.forEach { b ->
                val idx = java.time.temporal.ChronoUnit.DAYS.between(first, LocalDate.parse(b.day)).toInt()
                if (idx !in 0..29) return@forEach
                val x = slot * idx + slot * 0.15f
                val alpha = if (b.day == lit) 1f else ForgeChart.PAST
                if (balance) {
                    val (v, c) = b.parts.first()
                    val top = y(maxOf(v, 0.0)); val bottom = y(minOf(v, 0.0))
                    drawRoundRect(c.copy(alpha = alpha), Offset(x, top), Size(slot * 0.7f, bottom - top), corner)
                } else {
                    var base = 0.0
                    b.parts.forEach { (v, c) ->
                        val top = y(base + v); val bottom = y(base)
                        drawRoundRect(c.copy(alpha = alpha), Offset(x, top), Size(slot * 0.7f, bottom - top), corner)
                        base += v
                    }
                }
            }
            usual?.let { drawLine(ruler, Offset(0f, y(it)), Offset(plot, y(it)), 1.dp.toPx(),
                                  pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx()))) }
            if (balance) drawLine(zero, Offset(0f, y(0.0)), Offset(plot, y(0.0)), 1.dp.toPx())
        }
        }
        Row {
            Text(shortDay(first.toString()), style = Forge.type.caption, color = colors.textTertiary)
            Spacer(Modifier.weight(1f))
            Text(shortDay(LocalDate.parse(d.today).minusDays(1).toString()), style = Forge.type.caption, color = colors.textTertiary)
        }
        // What the bars' colours stand for, only the ones that are drawn.
        val drawn = bars.flatMap { it.parts }.map { it.second }.toSet()
        val keys = when (series) {
            "burned" -> listOf(rest to R.string.forge_en_resting, daily to R.string.forge_en_everyday, act to R.string.forge_en_active)
            "balance" -> listOf(colors.charge to R.string.forge_en_deficit, colors.effort to R.string.forge_en_surplus)
            else -> emptyList()
        }.filter { it.first in drawn }
        if (keys.isNotEmpty()) Row(Modifier.clearAndSetSemantics { }, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            keys.forEach { (color, name) ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Box(Modifier.size(7.dp).clip(CircleShape).background(color))
                    Text(stringResource(name), style = Forge.type.caption, color = colors.textSecondary)
                }
            }
        }
        if (usual != null) Text(stringResource(R.string.forge_en_usual_day, kcalText(usual)), style = Forge.type.caption,
                                color = colors.textSecondary)
        Text(StudioText.t("Tap a day to open it. Hold to read."), style = Forge.type.caption, color = colors.textTertiary)
    }
}

/** iOS `EnergyCalculationView`: the day's figure taken apart row by row, and the long-horizon estimate beside it. */
@Composable
private fun QualityPage(d: CoreEnergyDetail.Detail, onBack: () -> Unit) {
    val s = d.selected
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_en_quality), onBack)
        if (s != null && d.calculation.isNotEmpty()) {
            EnergySection(StudioText.t("How this was calculated"))
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
                Text(s.confidenceLabel, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = confidenceColor(s.confidence))
                CalculationRows(d.calculation)
            }
        }
        if (d.adaptive.isNotEmpty()) {
            EnergySection(StudioText.t("Adaptive expenditure"))
            ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
                d.adaptiveConfidence?.let {
                    Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.textSecondary)
                }
                CalculationRows(d.adaptive)
            }
        }
    }
}

@Composable
private fun CalculationRows(items: List<CoreEnergyDetail.Item>) {
    items.forEach { item ->
        item.label?.let { label ->
            Row(Modifier.fillMaxWidth().padding(vertical = 5.dp).semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(label, style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
                Text(item.value.orEmpty(), style = Forge.type.subhead, color = Forge.colors.text, textAlign = TextAlign.End,
                     modifier = Modifier.weight(1f))
            }
        }
        item.note?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textTertiary, modifier = Modifier.padding(bottom = 4.dp)) }
    }
}

@Composable
private fun RateCard(d: CoreEnergyDetail.Detail, isToday: Boolean, comparison: String, onComparison: (String) -> Unit) {
    if (d.points.isEmpty()) {
        val s = d.selected ?: return
        if (s.total == null) return
        ForgeCard(Modifier.fillMaxWidth(), contentPadding = ForgeMetrics.space4) {
            Text(stringResource(R.string.forge_en_no_curve), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = Forge.colors.text)
            Text(stringResource(R.string.forge_en_no_curve_detail, s.sourceLabel), style = Forge.type.caption,
                 color = Forge.colors.textSecondary)
        }
        return
    }
    ForgeTitledCard(title = stringResource(if (isToday) R.string.forge_ed_rate_today else R.string.forge_ed_rate), blurb = null) {
        Text("kcal/min", style = Forge.type.caption, color = Forge.colors.textTertiary)
        RateChart(d.points, d.bands, d.comparisonPoints)
        // Which line is which, and the reference only while there is one.
        val reference = when (comparison) {
            "previousDay" -> if (isToday) R.string.forge_ed_yesterday else R.string.forge_ed_day_before
            "thirtyDay" -> R.string.forge_ed_30d
            else -> R.string.forge_ed_7d
        }
        Row(Modifier.clearAndSetSemantics { }, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            LineKey(ForgeTokens.StrandPalette.forgeEnergyActive.resolve(), StudioText.t(if (isToday) "Today" else "This day"))
            if (d.comparisonPoints.isNotEmpty()) LineKey(Forge.colors.textTertiary, stringResource(reference))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            listOf("previousDay" to (if (isToday) R.string.forge_ed_yesterday else R.string.forge_ed_day_before),
                   "sevenDay" to R.string.forge_ed_7d, "thirtyDay" to R.string.forge_ed_30d).forEach { (mode, label) ->
                FilterChip(selected = comparison == mode, onClick = { onComparison(mode) }, label = { Text(stringResource(label)) })
            }
        }
        (d.comparisonUnavailable ?: d.comparisonCaption)?.let {
            Text(it, style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
    }
}

@Composable
private fun LineKey(color: Color, name: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(width = 14.dp, height = 3.dp).clip(CircleShape).background(color))
        Text(name, style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

/**
 * The day's rate as a filled line over 24 hours, sessions as shaded bands under their sport's icon, the comparison as a
 * thin line. Both lines break where nothing was measured (`EnergyBurnRate.runs`).
 */
@Composable
private fun RateChart(points: List<CoreEnergyDetail.Point>, bands: List<CoreEnergyDetail.Band>,
                      comparison: List<CoreEnergyDetail.Point>) {
    val energy = ForgeTokens.StrandPalette.forgeEnergyActive.resolve()
    val reference = Forge.colors.textTertiary
    val training = ForgeTokens.StrandPalette.forgeEnergyTraining.resolve()
    val bandColor = training.copy(alpha = 0.16f)
    val badge = Forge.colors.inset
    val icons = bands.map { androidx.compose.ui.graphics.vector.rememberVectorPainter(com.noop.ui.sportIcon(it.sport)) }
    // The sessions shaded over the line are named with it: the chart is one element.
    val clock = rememberClockFormatter()
    fun time(seconds: Double): String = java.time.LocalTime.ofSecondOfDay(seconds.toLong().coerceIn(0, 86_399)).format(clock)
    val title = (listOf(StudioText.t("Burn rate through the day, in kilocalories per minute")) +
        bands.map { "${com.noop.ui.WorkoutEditing.shownSport(it.sport)}, ${time(it.start)} – ${time(it.end)}" }).joinToString(". ")
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val axisStyle = Forge.type.caption.copy(color = Forge.colors.textTertiary)
    val grid = Forge.colors.divider
    val surface = Forge.colors.surface
    val top = ((points + comparison).maxOfOrNull { it.kcalPerMinute }?.coerceAtLeast(1.0) ?: 1.0) * if (bands.isEmpty()) 1.1 else 1.3
    val figures = java.text.NumberFormat.getNumberInstance(Locale.getDefault()).apply { maximumFractionDigits = 1 }
    val marks = ForgeChart.ticks(0.0, top).map { it to measurer.measure(figures.format(it), axisStyle, maxLines = 1) }
    val hours = listOf(0, 6, 12, 18).map { it to measurer.measure(time(it * 3_600.0), axisStyle, maxLines = 1) }
    val reader = rememberChartReader(points)
    val spots = remember(points) { ForgeChartReadingMath.spots(points.map { it.start + it.duration / 2 to it.kcalPerMinute }) }
    val read = { i: Int -> points.getOrNull(i)?.let { p ->
        val middle = p.start + p.duration / 2
        ChartReading("${figures.format(p.kcalPerMinute)} kcal/min", time(middle),
                     bands.firstOrNull { middle in it.start..it.end }?.let { com.noop.ui.WorkoutEditing.shownSport(it.sport) })
    } }
    val room = marks.maxOf { it.second.size.width }
    val under = hours.maxOf { it.second.size.height }
    ForgeChartReadout(reader, points.lastIndex.takeIf { it >= 0 }, reading = read)
    Canvas(Modifier.fillMaxWidth().height(180.dp)
               .forgeChartReading(reader, spots.size) { at, size -> ForgeChartReadingMath.spot(((at.x - room) / (size.width - room)).toDouble() * 86_400, spots) }
               .forgeChartMark(reader) { i -> points.getOrNull(i)?.let { p ->
                   val left = room + 6.dp.toPx()
                   val bottom = size.height - under - 4.dp.toPx()
                   ChartMark((left + (p.start + p.duration / 2) / 86_400 * (size.width - left)).toFloat(), (bottom - p.kcalPerMinute / top * bottom).toFloat(), energy)
               } }
               .forgeChartSteps(reader, spots.size, read)
               .spokenChart(title, points.map { it.kcalPerMinute }, ChartFigure.Number(1))) {
        val day = 86_400.0
        // Numbers on both axes: the rate on the left beside its unit, the hours below.
        val left = marks.maxOf { it.second.size.width } + 6.dp.toPx()
        val bottom = size.height - hours.maxOf { it.second.size.height } - 4.dp.toPx()
        fun x(seconds: Double) = (left + seconds / day * (size.width - left)).toFloat()
        fun y(rate: Double) = (bottom - rate / top * bottom).toFloat()
        marks.forEach { (v, text) ->
            forgeGridLine(grid, y(v), left)
            drawText(text, topLeft = Offset(0f, (y(v) - text.size.height / 2f).coerceAtLeast(0f)))
        }
        var used = Float.NEGATIVE_INFINITY
        hours.forEach { (hour, text) ->
            val at = (x(hour * 3_600.0) - text.size.width / 2f).coerceIn(left, maxOf(left, size.width - text.size.width))
            // With large type a label that would touch the one before it stays out.
            if (at < used + 6.dp.toPx()) return@forEach
            drawText(text, topLeft = Offset(at, bottom + 4.dp.toPx()))
            used = at + text.size.width
        }
        bands.forEach { b -> drawRect(bandColor, Offset(x(b.start), 0f), Size(x(b.end) - x(b.start), bottom)) }
        fun runs(p: List<CoreEnergyDetail.Point>) = p.groupBy { it.run }.values
            .map { run -> run.map { Offset(x(it.start + it.duration / 2), y(it.kcalPerMinute)) } }
        runs(comparison).filter { it.size >= 2 }.forEach {
            drawPath(monotonePath(it), reference, style = Stroke(1.5.dp.toPx(), cap = StrokeCap.Round))
        }
        val lines = runs(points)
        // A stretch of a single reading is a dot, so it is not lost between two gaps.
        lines.filter { it.size == 1 }.forEach { drawCircle(energy, 1.5.dp.toPx(), it.first()) }
        lines.filter { it.size >= 2 }.forEach { forgeTrendLine(it, energy, surface, floor = bottom, end = it === lines.last()) }
        // Each session under its sport's icon, one step lower where it would touch the one before.
        val mark = 22.dp.toPx()
        var lastHigh = Float.NEGATIVE_INFINITY
        bands.withIndex().sortedBy { it.value.start }.forEach { (i, b) ->
            val centre = ((x(b.start) + x(b.end)) / 2).coerceIn(left + mark / 2, size.width - mark / 2)
            val lowered = centre - lastHigh < mark
            if (!lowered) lastHigh = centre
            val middle = Offset(centre, mark / 2 + if (lowered) mark else 0f)
            drawCircle(badge, mark / 2, middle)
            drawCircle(training.copy(alpha = 0.55f), mark / 2, middle, style = Stroke(1.dp.toPx()))
            val glyph = 13.dp.toPx()
            translate(middle.x - glyph / 2, middle.y - glyph / 2) {
                with(icons[i]) { draw(Size(glyph, glyph), colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(training)) }
            }
        }
    }
}

/** The completed days' totals, fitted to their range rather than anchored at zero, as on iOS. */
@Composable
private fun confidenceColor(confidence: String) = when (confidence) {
    "solid" -> ForgeTokens.Color.systemGreen.resolve()
    "building" -> ForgeTokens.Color.systemOrange.resolve()
    else -> Forge.colors.textTertiary
}

private fun shortDay(day: String): String =
    runCatching { LocalDate.parse(day).format(DateTimeFormatter.ofPattern(com.noop.ui.displayDatePattern("dMMM"), Locale.getDefault())) }.getOrDefault(day)
