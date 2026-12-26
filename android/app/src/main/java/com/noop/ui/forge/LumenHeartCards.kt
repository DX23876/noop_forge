package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import com.noop.core.CoreLumen
import com.noop.core.CoreRead
import com.noop.ui.AppViewModel
import com.noop.ui.ProfileStore
import com.noop.ui.StressBand
import com.noop.ui.cappedFrameLoop
import com.noop.ui.rememberPoseStill
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Locale
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

// Analysis migration required: no. Presentation of the Lumen Today set's heart, stress and breathing cards.

// MARK: - The big heart card

/**
 * "HEART RATE": the pulse large and beating while the strap streams it, its zone as a chip, and the last half hour as
 * a line coloured by zone (iOS `LumenBigHeartCard`). The figure is the one the live tiles show (`LiveState`); the half
 * hour is the stored half-minute means with the live beats laid on top.
 */
@Composable
internal fun LumenBigHeartCard(viewModel: AppViewModel, nav: LumenNav) {
    val context = LocalContext.current
    val colors = Forge.colors
    val live by viewModel.live.collectAsState()
    val bpm = live.heartRate?.takeIf { live.connected && it > 0 }
    val zones = remember { ProfileStore.from(context.applicationContext).hrZoneSet }
    val zone = bpm?.let { zones.zoneNumber(it.toDouble()) }
    val tone = zone?.let { LumenPalette.zones[it.coerceIn(0, LumenPalette.zones.size - 1)] } ?: colors.accent
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val stored by produceState(emptyList<CoreRead.HeartPoint>(), coreRevision) {
        value = withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val now = System.currentTimeMillis() / 1000
            CoreLumen.heartRate(now - 1_800, now, 30)
        }
    }
    val tail = remember { mutableStateListOf<CoreRead.HeartPoint>() }
    LaunchedEffect(live) {
        val b = live.heartRate?.takeIf { live.connected && it > 0 } ?: return@LaunchedEffect
        val now = System.currentTimeMillis() / 1000
        tail.add(CoreRead.HeartPoint(now, b.toDouble()))
        tail.removeAll { it.ts < now - 1_800 }
    }
    val cut = System.currentTimeMillis() / 1000 - 1_800
    val lastStored = stored.lastOrNull()?.ts ?: cut
    val series = (stored + tail.filter { it.ts > lastStored }).filter { it.ts >= cut && it.bpm.isFinite() }
    val shape = RoundedCornerShape(LumenMetrics.panelRadius)
    val surface = forgeCardSurface()
    Column(Modifier.fillMaxWidth()
               .background(Brush.verticalGradient(listOf(tone.copy(alpha = if (bpm != null) 0.18f else 0.08f), surface)), shape)
               .border(0.5.dp, tone.copy(alpha = 0.25f), shape)
               .clickable(role = Role.Button) { nav.openDest(MoreDest.Live) }
               .semantics(mergeDescendants = true) {}.padding(18.dp),
           verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (bpm != null) Box(Modifier.size(6.dp).background(LumenPalette.red, CircleShape))
            Text(stringResource(R.string.lumen_t_big_heart).uppercase(Locale.getDefault()),
                 style = lumenSans(LumenMetrics.eyebrow, FontWeight.SemiBold).copy(letterSpacing = 1.2.sp), color = LumenPalette.copy,
                 modifier = Modifier.weight(1f))
            val chip = when {
                bpm == null || zone == null -> stringResource(R.string.lumen_strap_off)
                zone == 0 -> stringResource(R.string.lumen_below_zone)
                else -> stringResource(R.string.lumen_zone, zone)
            }
            Text(chip, style = lumenSans(LumenMetrics.eyebrow, FontWeight.SemiBold),
                 color = if (bpm != null) tone else LumenPalette.copy,
                 modifier = Modifier.background((if (bpm != null) tone else LumenPalette.white).copy(alpha = 0.16f), CircleShape)
                     .padding(horizontal = 9.dp, vertical = 4.dp))
        }
        if (bpm != null) {
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Rounded.Favorite, null, tint = tone, modifier = Modifier.padding(bottom = 20.dp).size(26.dp).lumenBeat(bpm))
                ShrinkText(bpm.toString(), lumenFigure(88f, FontWeight.Light), colors.text, minScale = 0.6f)
                Text("bpm", style = lumenSans(LumenMetrics.subhead, FontWeight.SemiBold), color = LumenPalette.copy,
                     modifier = Modifier.padding(bottom = 16.dp))
            }
            if (series.size >= 2) LumenHalfHourLine(series, zones, tone) else Spacer(Modifier.height(4.dp))
        } else {
            Text(stringResource(R.string.lumen_put_strap), style = lumenSans(LumenMetrics.footnote), color = LumenPalette.copy)
        }
    }
}

/** The half hour as a line in the zones' colours from its lowest to its highest beat, with its range under it. */
@Composable
private fun LumenHalfHourLine(points: List<CoreRead.HeartPoint>, zones: com.noop.analytics.HrZoneSet, tone: Color) {
    val values = points.map { it.bpm }
    val lo = values.minOrNull() ?: 0.0
    val hi = values.maxOrNull() ?: 1.0
    val first = points.first().ts.toDouble()
    val last = points.last().ts.toDouble()
    val a = zones.zoneNumber(lo)
    val b = max(a, zones.zoneNumber(hi))
    val stops = (a..b).map { LumenPalette.zones[it.coerceIn(0, LumenPalette.zones.size - 1)] }
        .let { if (it.size == 1) listOf(it[0], it[0]) else it }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.semantics(mergeDescendants = true) {}) {
        Canvas(Modifier.fillMaxWidth().height(64.dp)) {
            val w = size.width
            val h = size.height
            val span = max(1.0, hi - lo)
            val inset = 4.dp.toPx()
            val xy = points.map { p ->
                Offset(if (last > first) ((p.ts - first) / (last - first) * w).toFloat() else w,
                       (h - inset - (p.bpm - lo) / span * (h - 2 * inset)).toFloat())
            }
            val path = Path().apply { moveTo(xy[0].x, xy[0].y); xy.drop(1).forEach { lineTo(it.x, it.y) } }
            drawPath(path, Brush.verticalGradient(stops.reversed(), 0f, h),
                     style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            drawCircle(tone, 3.5.dp.toPx(), xy.last())
        }
        Row(Modifier.fillMaxWidth()) {
            val style = lumenSans(LumenMetrics.eyebrow)
            Text(stringResource(R.string.lumen_30_min_ago), style = style, color = LumenPalette.faint)
            Spacer(Modifier.weight(1f))
            Text(stringResource(R.string.lumen_low_high, lo.roundToInt(), hi.roundToInt()), style = style, color = LumenPalette.faint)
            Spacer(Modifier.weight(1f))
            Text(stringResource(R.string.lumen_now), style = style, color = LumenPalette.faint)
        }
    }
}

// MARK: - The stress card

/**
 * "Stress": the stress now with its step, how long it ran high today, and the day as hourly bars (iOS
 * `LumenStressCard`), all from today's stress curve, the one the Stress page draws, and the "now" the day card prints.
 */
@Composable
internal fun LumenStressCard(nav: LumenNav) {
    val colors = Forge.colors
    val read = rememberLumenStress()
    val tone = read?.now?.let(::lumenStressColor) ?: colors.accent
    val shape = RoundedCornerShape(LumenMetrics.panelRadius)
    val surface = forgeCardSurface()
    Column(Modifier.fillMaxWidth()
               .background(Brush.verticalGradient(listOf(tone.copy(alpha = 0.16f), surface)), shape)
               .border(0.5.dp, tone.copy(alpha = 0.25f), shape)
               .clickable(role = Role.Button) { nav.openDest(MoreDest.Stress) }
               .semantics(mergeDescendants = true) {}.padding(18.dp),
           verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(28.dp).background(tone.copy(alpha = 0.16f), CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Speed, null, tint = tone, modifier = Modifier.size(15.dp))
            }
            Text(stringResource(R.string.lumen_t_stress_row), style = lumenSans(LumenMetrics.subhead, FontWeight.SemiBold),
                 color = colors.text, modifier = Modifier.weight(1f))
            LumenChevron()
        }
        when {
            read != null && read.timeline.any { it.level != null } -> {
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    val now = read.now
                    if (now != null) {
                        Text(String.format(Locale.getDefault(), "%.1f", now), style = lumenFigure(LumenMetrics.title2, FontWeight.Light),
                             color = colors.text)
                        Text(StressBand.forScore(now).title, style = lumenSans(LumenMetrics.footnote, FontWeight.SemiBold), color = tone,
                             modifier = Modifier.padding(bottom = 4.dp))
                    } else {
                        Text("—", style = lumenFigure(LumenMetrics.title2, FontWeight.Light), color = LumenPalette.faint)
                    }
                    Spacer(Modifier.weight(1f))
                    Row(Modifier.padding(bottom = 4.dp), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        if (read.highMinutes > 0) Box(Modifier.size(6.dp).background(LumenPalette.stressHigh, CircleShape))
                        Text(if (read.highMinutes > 0) stringResource(R.string.lumen_high_so_far, lumenDuration(read.highMinutes.toDouble()))
                             else stringResource(R.string.lumen_nothing_high),
                             style = lumenSans(LumenMetrics.caption), color = LumenPalette.copy)
                    }
                }
                Row(Modifier.fillMaxWidth().height(40.dp).clearAndSetSemantics {}, verticalAlignment = Alignment.Bottom,
                    horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    read.timeline.forEach { point ->
                        val level = point.level
                        val color = if (level != null) lumenStressColor(level)
                                    else LumenPalette.white.copy(alpha = if (point.maskedForActivity) 0.14f else 0.07f)
                        val height = if (level != null) 6 + min(3.0, level) / 3 * 34 else 4.0
                        Box(Modifier.weight(1f).height(height.dp).background(color, RoundedCornerShape(LumenMetrics.swatchRadius)))
                    }
                }
            }
            read != null -> Text(stringResource(R.string.lumen_stress_empty), style = lumenSans(LumenMetrics.footnote),
                                 color = LumenPalette.copy)
            else -> ForgeLinesLoading(2)
        }
    }
}

// MARK: - The breathing orb

/** The orb's breath: 0 at the empty lung, 1 at the full one; in, hold, out, hold, four seconds each. */
internal fun lumenOrbFill(t: Double): Double {
    val s = ((t % 16.0) + 16.0) % 16.0
    fun ease(x: Double) = 0.5 - cos(PI * x) / 2
    return when {
        s < 4 -> ease(s / 4)
        s < 8 -> 1.0
        s < 12 -> 1 - ease((s - 8) / 4)
        else -> 0.0
    }
}

/** Which word the orb says at [t]: 0 in, 1 hold, 2 out. */
internal fun lumenOrbWord(t: Double): Int {
    val s = ((t % 16.0) + 16.0) % 16.0
    return when {
        s < 4 -> 0
        s >= 8 && s < 12 -> 2
        else -> 1
    }
}

/**
 * A breathing orb inside a dial (iOS `LumenOrbCard`): it swells for four seconds, holds, falls for four and holds, the
 * box breath the Breathe page leads; the live pulse in its middle while a strap streams one. A tap opens Breathe.
 * Still (reduced motion, battery saver, the app's quiet setting) it rests on one frame without a clock, and the clock
 * also stops while the card is scrolled out of sight.
 */
@Composable
internal fun LumenOrbCard(viewModel: AppViewModel, nav: LumenNav) {
    val colors = Forge.colors
    val still = rememberPoseStill()
    var onScreen by remember { mutableStateOf(false) }
    var t by remember { mutableDoubleStateOf(0.0) }
    // Held, not reset, while a page, sheet or dialog lies over it (as the score rings).
    val covered = rememberForgeCovered()
    // Held while the page scrolls under the finger too, and it goes on from its pose (as the score rings).
    val held = LocalScoreRingsHeld.current()
    LaunchedEffect(still, onScreen, covered, held) {
        if (still || !onScreen || covered || held) return@LaunchedEffect
        cappedFrameLoop(30) { dt -> t += dt }
    }
    // Read only while drawing, so a frame composes nothing; the word is composed when it changes.
    val p = { if (still) 0.5f else lumenOrbFill(t).toFloat() }
    val step by remember(still) { derivedStateOf { if (still) 1 else lumenOrbWord(t) } }
    val word = stringResource(when (step) {
        0 -> R.string.lumen_breath_in
        2 -> R.string.lumen_breath_out
        else -> R.string.lumen_breath_hold
    })
    val bpm = rememberLive(viewModel) { live -> live.heartRate?.takeIf { live.connected && it > 0 } }
    val accent = colors.accent
    val title = stringResource(R.string.lumen_t_breathe)
    val hint = stringResource(R.string.lumen_opens_breathe)
    Box(Modifier.fillMaxWidth().height(318.dp)
            .onGloballyPositioned { val r = it.boundsInWindow(); onScreen = r.width > 0f && r.height > 0f }
            .clickable(role = Role.Button) { nav.openDest(MoreDest.Breathe) }
            .clearAndSetSemantics { contentDescription = title; role = Role.Button; onClick(hint) { nav.openDest(MoreDest.Breathe); true } },
        contentAlignment = Alignment.Center) {
        // The dial: 41 ticks over 250 degrees, every fifth longer.
        Canvas(Modifier.size(300.dp)) {
            val c = center
            val r = 142.dp.toPx()
            for (i in 0 until 41) {
                val angle = (145 + 250.0 * i / 40) * PI / 180
                val length = (if (i % 5 == 0) 15 else 9).dp.toPx()
                drawLine(LumenPalette.faint.copy(alpha = 0.38f),
                         Offset(c.x + (cos(angle) * (r - length)).toFloat(), c.y + (sin(angle) * (r - length)).toFloat()),
                         Offset(c.x + (cos(angle) * r).toFloat(), c.y + (sin(angle) * r).toFloat()),
                         1.2.dp.toPx(), cap = StrokeCap.Round)
            }
        }
        Box(Modifier.size(268.dp).graphicsLayer { scaleX = 0.86f + 0.38f * p(); scaleY = scaleX; alpha = 0.32f + 0.48f * p() }
                .background(Brush.radialGradient(listOf(accent.copy(alpha = 0.4f), accent.copy(alpha = 0f))), CircleShape))
        Box(Modifier.size(224.dp).graphicsLayer {
                    scaleX = 0.8f + 0.52f * p(); scaleY = scaleX; alpha = (0.55f - 0.43f * p()).coerceIn(0f, 1f)
                }
                .border(1.dp, LumenPalette.blueLight.copy(alpha = 0.5f), CircleShape))
        LumenOrbBall({ if (still) 0f else ((t % 24.0) / 24.0 * 360).toFloat() },
                     Modifier.size(176.dp).graphicsLayer { scaleX = 0.82f + 0.34f * p(); scaleY = scaleX })
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (bpm != null) {
                Text(bpm.toString(), style = lumenFigure(52f, FontWeight.Thin).copy(
                         letterSpacing = (-1.56).sp, shadow = Shadow(LumenPalette.orbShadow.copy(alpha = 0.55f), Offset(0f, 2f), 8f)),
                     color = LumenPalette.orbLabel, modifier = Modifier.heightIn(min = 52.dp))
            }
            Text(word.uppercase(Locale.getDefault()), style = lumenSans(LumenMetrics.caption, FontWeight.SemiBold).copy(
                     letterSpacing = 1.375.sp, shadow = Shadow(LumenPalette.orbShadow.copy(alpha = 0.5f), Offset(0f, 1f), 4f)),
                 color = LumenPalette.orbLabel.copy(alpha = 0.86f))
        }
    }
}

/**
 * The orb's ball: a radial glass, a deeper tone multiplied towards its rim, and a light sweep that turns once in 24
 * seconds. The sweep's first colour is repeated at its end, so it closes without a seam.
 */
@Composable
private fun LumenOrbBall(rotation: () -> Float, modifier: Modifier) {
    Box(modifier) {
        // The shadow under the ball, below and soft, drawn outside the ball's own layer so it is not cut at its edge.
        Canvas(Modifier.matchParentSize()) {
            val r = size.minDimension / 2
            val scale = size.minDimension / 176.dp.toPx()
            val at = center + Offset(0f, 18.dp.toPx() * scale)
            val reach = r + 26.dp.toPx() * scale
            drawCircle(Brush.radialGradient(0f to LumenPalette.orbShadow.copy(alpha = 0.55f),
                                            (r / reach) to LumenPalette.orbShadow.copy(alpha = 0.3f),
                                            1f to LumenPalette.orbShadow.copy(alpha = 0f), center = at, radius = reach),
                       reach, at)
        }
        Canvas(Modifier.matchParentSize().graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }) {
            val r = size.minDimension / 2
            val scale = size.minDimension / 176.dp.toPx()
            val highlight = Offset(size.width * 0.38f, size.height * 0.32f)
            drawCircle(Brush.radialGradient(LumenPalette.orbBall, highlight, 162.dp.toPx() * scale), r)
            val clear = LumenPalette.white.copy(alpha = 0f)
            drawCircle(Brush.radialGradient(0f to clear, (40f / 120f) to clear, 1f to LumenPalette.orbDeep.copy(alpha = 0.5f),
                                            center = highlight, radius = 120.dp.toPx() * scale),
                       r, blendMode = BlendMode.Multiply)
            rotate(rotation()) {
                drawCircle(Brush.sweepGradient(listOf(LumenPalette.white.copy(alpha = 0.32f), clear, clear,
                                                      LumenPalette.white.copy(alpha = 0.18f), clear,
                                                      // The first colour again closes the sweep without a seam.
                                                      LumenPalette.white.copy(alpha = 0.32f))),
                           r, blendMode = BlendMode.Plus)
            }
        }
    }
}
