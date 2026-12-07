package com.noop.ui.forge

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Devices
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import com.noop.analytics.BatteryEstimator
import com.noop.ui.AppViewModel
import com.noop.ui.rememberPoseStill
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale

/**
 * Fork (DX23876), 2026-11-30: the strap's battery page, as iOS `BatteryDetailView` in the new design: the battery
 * drawn as one and filled to the charge in its level colour, the state and the runtime left, the charge over the
 * last fourteen days, the connection, voltage and last reading, and Refresh battery and Manage devices. The Strap
 * tile on Today opens it, as on iOS.
 *
 * One truth table for the state, as iOS's `StrapBatteryDisplayState.resolve`: a percentage that outlived its link is
 * offline, never a current reading, and an active ring is not the strap.
 *
 * Analysis migration required: no. A screen over values the app already reads.
 */
private sealed interface StrapBatteryState {
    data object Offline : StrapBatteryState
    data class Pending(val charging: Boolean) : StrapBatteryState
    data class Charge(val pct: Double, val charging: Boolean) : StrapBatteryState
    data object NotActiveDevice : StrapBatteryState
}

private fun resolveBattery(activeIsWhoop: Boolean, connected: Boolean, pct: Double?, charging: Boolean?): StrapBatteryState = when {
    !activeIsWhoop -> StrapBatteryState.NotActiveDevice
    !connected -> StrapBatteryState.Offline
    pct == null -> StrapBatteryState.Pending(charging == true)
    else -> StrapBatteryState.Charge(pct.coerceIn(0.0, 100.0), charging == true)
}

@Composable
internal fun ForgeStrapBatteryPage(viewModel: AppViewModel, onBack: () -> Unit, onDevices: () -> Unit) {
    val live by viewModel.live.collectAsState()
    val activeIsWhoop by viewModel.activeIsWhoop.collectAsState()
    val state = resolveBattery(activeIsWhoop, live.connected, live.batteryPct, live.charging)
    // As iOS: a fresh reading is asked for when the page opens on a connected strap.
    LaunchedEffect(Unit) { if (live.connected) viewModel.getBattery() }
    val samples = rememberBatterySamples(viewModel)
    val hours = rememberStrapHoursLeft(viewModel, samples)
    val tint = when (state) {
        is StrapBatteryState.Charge -> when {
            state.pct <= 15 -> ForgeTokens.StrandPalette.statusCritical.resolve()
            state.pct <= 30 -> ForgeTokens.StrandPalette.statusWarning.resolve()
            else -> ForgeTokens.StrandPalette.statusPositive.resolve()
        }
        else -> Forge.colors.textTertiary
    }

    SettingsColumn {
        PageTitle(stringResource(R.string.forge_bat_title), onBack)
        Text(stringResource(R.string.forge_bat_subtitle), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally,
                   verticalArrangement = Arrangement.spacedBy(18.dp)) {
                BatteryGlyph(state, tint)
                Text(statusText(state), style = Forge.type.headline, color = Forge.colors.text, textAlign = TextAlign.Center)
                detailText(state, live.charging == true, hours)?.let {
                    Text(it, style = Forge.type.subhead, color = Forge.colors.textSecondary, textAlign = TextAlign.Center)
                }
            }
        }
        if (live.connected && samples.size > 1) BatteryHistory(samples, tint)
        ForgeCard(Modifier.fillMaxWidth()) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                DetailRow(stringResource(R.string.forge_bat_connection),
                          stringResource(if (live.connected) R.string.forge_bat_connected else R.string.forge_bat_not_connected))
                val mv = live.batteryMv
                if (live.connected && mv != null) {
                    HorizontalDivider(color = Forge.colors.divider)
                    DetailRow(stringResource(R.string.forge_bat_voltage), String.format(Locale.getDefault(), "%.2f V", mv / 1000.0))
                }
                val last = samples.lastOrNull()
                if (live.connected && last != null) {
                    HorizontalDivider(color = Forge.colors.divider)
                    DetailRow(stringResource(R.string.forge_bat_last_reading),
                              android.text.format.DateUtils.getRelativeTimeSpanString(last.first * 1000, System.currentTimeMillis(),
                                  android.text.format.DateUtils.MINUTE_IN_MILLIS).toString())
                }
            }
        }
        BatteryButton(stringResource(R.string.forge_bat_refresh), Icons.Rounded.Refresh, primary = true,
                      enabled = live.connected) { viewModel.getBattery() }
        BatteryButton(stringResource(R.string.forge_bat_devices), Icons.Rounded.Devices, primary = false,
                      enabled = true, onClick = onDevices)
    }
}

@Composable
private fun statusText(state: StrapBatteryState): String = stringResource(when (state) {
    StrapBatteryState.NotActiveDevice -> R.string.forge_bat_not_active
    StrapBatteryState.Offline -> R.string.forge_bat_offline
    is StrapBatteryState.Pending -> if (state.charging) R.string.forge_bat_pending_charging else R.string.forge_bat_pending
    is StrapBatteryState.Charge -> if (state.charging) R.string.forge_bat_charging else R.string.forge_bat_on_battery
})

@Composable
private fun detailText(state: StrapBatteryState, charging: Boolean, hours: Double?): String? = when (state) {
    StrapBatteryState.NotActiveDevice -> null
    StrapBatteryState.Offline -> stringResource(R.string.forge_bat_offline_detail)
    is StrapBatteryState.Pending -> stringResource(R.string.forge_bat_pending_detail)
    is StrapBatteryState.Charge -> runtimeLeftText(charging, hours)
}

/** The persisted charge of the last fourteen days, which the runtime estimate rests on (iOS seeds its live buffer
 *  with the same window, `seedBatteryHistory`). */
@Composable
internal fun rememberBatterySamples(viewModel: AppViewModel): List<Pair<Long, Double>> {
    val live by viewModel.live.collectAsState()
    val samples by produceState<List<Pair<Long, Double>>>(emptyList(), live.connected, live.batteryPct) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                val now = System.currentTimeMillis() / 1000
                viewModel.repo.batterySamples(viewModel.activeStrapId, now - 14L * 86_400, now, limit = 2_000)
                    .mapNotNull { s -> s.soc?.let { s.ts to it } }.sortedBy { it.first }
            }.getOrDefault(emptyList())
        }
    }
    return samples
}

/** Hours of charge left from [samples], or null before an estimate can be trusted (#713). */
@Composable
internal fun rememberStrapHoursLeft(viewModel: AppViewModel, samples: List<Pair<Long, Double>>): Double? {
    val live by viewModel.live.collectAsState()
    val rated = if (live.whoop5Detected) BatteryEstimator.ratedLifeHoursWhoop5 else BatteryEstimator.ratedLifeHoursWhoop4
    return remember(samples, rated) { BatteryEstimator.estimate(samples, rated)?.hoursRemaining }
}

/** "~9 days left" or "~20 h left"; null while charging or without an estimate. The battery page and the You page
 *  head both say it with this one rule, so the two cannot disagree. */
@Composable
internal fun runtimeLeftText(charging: Boolean, hours: Double?): String? = when {
    charging || hours == null || !hours.isFinite() || hours <= 0 -> null
    hours < 48 -> Math.round(hours).toInt().let { pluralStringResource(R.plurals.forge_bat_hours_left, it, it) }
    else -> Math.round(hours / 24).toInt().let { pluralStringResource(R.plurals.forge_bat_days_left, it, it) }
}

/** A battery drawn as one, filled to the charge in its level colour; offline an empty dashed outline (iOS
 *  `StrapBatteryGlyph`). */
@Composable
private fun BatteryGlyph(state: StrapBatteryState, tint: Color) {
    val isCharge = state is StrapBatteryState.Charge
    val fraction = (state as? StrapBatteryState.Charge)?.pct?.div(100.0)?.toFloat() ?: 0f
    val charging = (state as? StrapBatteryState.Charge)?.charging ?: (state as? StrapBatteryState.Pending)?.charging ?: false
    val still = rememberPoseStill()
    val shown = remember { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(Unit) { if (!still) shown.animateTo(1f, spring(dampingRatio = 0.85f, stiffness = Spring.StiffnessVeryLow)) }
    val rim = if (isCharge) tint.copy(alpha = 0.55f) else Forge.colors.textTertiary.copy(alpha = 0.6f)
    Column(Modifier.padding(top = 8.dp).clearAndSetSemantics { }, horizontalAlignment = Alignment.CenterHorizontally,
           verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Box(Modifier.width(168.dp).height(76.dp), contentAlignment = Alignment.CenterStart) {
                Canvas(Modifier.fillMaxSize()) {
                    val stroke = 3.dp.toPx()
                    drawRoundRect(rim, topLeft = Offset(stroke / 2, stroke / 2),
                                  size = androidx.compose.ui.geometry.Size(size.width - stroke, size.height - stroke),
                                  cornerRadius = androidx.compose.ui.geometry.CornerRadius(18.dp.toPx()),
                                  style = Stroke(stroke, pathEffect = if (isCharge) null
                                                 else PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))))
                }
                Box(Modifier.fillMaxSize().padding(7.dp), contentAlignment = Alignment.CenterStart) {
                    Box(Modifier.fillMaxHeight().fillMaxWidth((fraction * shown.value).coerceIn(0f, 1f))
                        .clip(RoundedCornerShape(12.dp))
                        .background(Brush.horizontalGradient(listOf(tint.copy(alpha = 0.75f), tint))))
                }
                if (charging) Icon(Icons.Rounded.Bolt, null, tint = Color.White,
                                   modifier = Modifier.align(Alignment.Center).size(32.dp))
            }
            Box(Modifier.width(7.dp).height(26.dp).background(rim, CircleShape))
        }
        if (state is StrapBatteryState.Charge) {
            Text(stringResource(R.string.forge_ed_pct, Math.round(state.pct).toInt()), style = Forge.type.title1.copy(fontSize = 40.sp, fontWeight = FontWeight.Bold),
                 color = Forge.colors.text)
        }
    }
}

/** The charge over the stored readings as an area in the level colour (iOS `BatteryHistoryCard`). */
@Composable
private fun BatteryHistory(samples: List<Pair<Long, Double>>, tint: Color) {
    val grid = Forge.colors.divider
    val label = Forge.colors.textTertiary
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.forge_bat_history), style = Forge.type.headline, color = Forge.colors.text)
            Row(Modifier.fillMaxWidth().height(140.dp)) {
                Canvas(Modifier.weight(1f).fillMaxHeight()) {
                    val first = samples.first().first.toDouble()
                    val span = (samples.last().first - samples.first().first).coerceAtLeast(1).toDouble()
                    fun point(s: Pair<Long, Double>) = Offset(((s.first - first) / span * size.width).toFloat(),
                                                              (size.height * (1 - s.second / 100.0)).toFloat())
                    listOf(0f, 0.5f, 1f).forEach { y ->
                        drawLine(grid, Offset(0f, size.height * y), Offset(size.width, size.height * y), 1.dp.toPx())
                    }
                    val points = samples.map(::point)
                    val line = smoothPath(points)
                    val area = Path().apply {
                        addPath(line); lineTo(points.last().x, size.height); lineTo(points.first().x, size.height); close()
                    }
                    drawPath(area, Brush.verticalGradient(listOf(tint.copy(alpha = 0.35f), tint.copy(alpha = 0.02f))))
                    drawPath(line, tint, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round))
                }
                Column(Modifier.fillMaxHeight().padding(start = 6.dp), verticalArrangement = Arrangement.SpaceBetween) {
                    listOf(100, 50, 0).forEach { Text(stringResource(R.string.forge_ed_pct, it), style = Forge.type.caption, color = label) }
                }
            }
        }
    }
}

@Composable
private fun DetailRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = Forge.type.subhead, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
        Text(value, style = Forge.type.subhead, color = Forge.colors.text)
    }
}

@Composable
private fun BatteryButton(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, primary: Boolean,
                          enabled: Boolean, onClick: () -> Unit) {
    val accent = Forge.colors.accent
    val fill = if (primary) (if (enabled) accent else Forge.colors.inset) else Color.Transparent
    val ink = if (primary) (if (enabled) Forge.colors.onAccent else Forge.colors.textTertiary) else accent
    Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).clip(CircleShape).background(fill)
        .then(if (primary) Modifier else Modifier.border(1.5.dp, accent.copy(alpha = 0.5f), CircleShape))
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = ink, modifier = Modifier.size(18.dp))
        Text(title, style = Forge.type.headline, color = ink, modifier = Modifier.padding(start = 8.dp))
    }
}
