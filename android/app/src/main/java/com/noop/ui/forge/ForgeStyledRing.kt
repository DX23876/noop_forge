package com.noop.ui.forge

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.ui.KeyMetric
import com.noop.ui.rememberPoseStill
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/** The sums behind [StyledScoreRing], the same on both phones (iOS `StyledRingGeometry`). */
internal object StyledRingGeometry {
    /** The share of a block's step that is drawn; the rest is the gap, half of it before the block. */
    const val BLOCK_SHARE = 0.6f

    /** Where the gauge starts and how far its full arc reaches, in degrees clockwise from 3 o'clock. */
    const val GAUGE_START = 135f
    const val GAUGE_SWEEP = 270f

    /** How many blocks a segment ring of [diameter] dp has: fewer on a small ring, so each stays readable. */
    fun segments(diameter: Float): Int = if (diameter < 70f) 28 else 36

    /** How many of [count] blocks are lit at [fraction]: none at zero, at least one above it. */
    fun lit(fraction: Float, count: Int): Int {
        val share = fraction.coerceIn(0f, 1f)
        return if (share > 0f) maxOf(1, (share * count).roundToInt()) else 0
    }

    /** Where block [index] of [count] starts, in degrees after 12 o'clock: half a gap into its step. */
    fun blockStart(index: Int, count: Int): Float = 360f / count * (index + (1f - BLOCK_SHARE) / 2)

    /** How many degrees of a block are drawn in a ring of [count]. */
    fun blockSweep(count: Int): Float = 360f / count * BLOCK_SHARE

    /** The filling disc's surface at [x] (0 to 1 across it), as a share of the disc's height from its top. */
    fun levelTop(fraction: Float, x: Float): Float {
        val share = fraction.coerceIn(0f, 1f)
        return 1f - share + waveHeight(share) * sin(x * 2 * PI.toFloat())
    }

    /** The surface wave's height as a share of the disc: calm in the middle, none when empty or full. */
    fun waveHeight(fraction: Float): Float = 0.025f * min(1f, min(fraction, 1f - fraction) * 8f)
}

/** The blurred light reaches past the ring's square, so it fades out instead of being cut. */
private const val GLOW_ROOM = 1.3f

/**
 * A still score ring in one of the kinds a theme can bring besides the living, classic and coloured one, as iOS's
 * `StyledScoreRing`. It draws in the caller's [tint], takes the theme's ring thickness and ends ([drawnThemeRings]) and
 * runs no frame clock: the arc springs in once and again when the value changes. Without a score it shows its empty
 * track and a dash, or nothing in the middle while [loading].
 */
@Composable
internal fun StyledScoreRing(kind: ScoreRingStyle, score: Double?, tint: Color, diameter: Dp, metric: OrganicMetric,
                             modifier: Modifier = Modifier, format: (Double) -> String = WHOLE_NUMBER,
                             loading: Boolean = false) {
    val colors = Forge.colors
    val still = rememberPoseStill()
    val ring = diameter * 0.84f
    val rings = drawnThemeRings()
    val blocks = StyledRingGeometry.segments(ring.value)
    var appeared by remember { mutableStateOf(still) }
    LaunchedEffect(Unit) { appeared = true }
    val share = if (score == null) 0f else (score / 100.0).toFloat().coerceIn(0f, 1f)
    // A segment ring ends on a whole block; its spring still sweeps over them.
    val target = if (kind == ScoreRingStyle.Segments) StyledRingGeometry.lit(share, blocks) / blocks.toFloat() else share
    val sprung by animateFloatAsState(if (appeared) target else 0f,
        if (still) snap() else spring(dampingRatio = 0.86f, stiffness = 120f), label = "ring")
    val filled = sprung.coerceIn(0f, 1f)
    val shown by animateFloatAsState(if (appeared) (score ?: 0.0).toFloat() else 0f,
        if (still) snap() else tween(850, easing = FastOutSlowInEasing), label = "score")
    Box(modifier.size(diameter), contentAlignment = Alignment.Center) {
        when (kind) {
            ScoreRingStyle.Neon -> NeonRing(filled, tint, diameter, ring, rings)
            ScoreRingStyle.Segments -> Canvas(Modifier.size(diameter)) { segments(filled, blocks, tint, ring.toPx(), rings) }
            ScoreRingStyle.Dial -> Canvas(Modifier.size(diameter)) { dial(filled, tint, colors.text, ring.toPx(), rings) }
            ScoreRingStyle.Gauge -> Canvas(Modifier.size(diameter)) { gauge(filled, tint, ring.toPx(), rings) }
            ScoreRingStyle.Level -> {
                val path = remember { Path() }
                val disc = remember { Path() }
                Canvas(Modifier.size(diameter)) { level(filled, tint, colors.dark, ring.toPx(), path, disc) }
            }
            // No ring at all; the living, classic and coloured rings are drawn elsewhere (`OrganicRing`).
            else -> Unit
        }
        val missing = if (loading) "" else "–"
        // The size is fitted to the settled figure, so it does not change while the number counts up to it.
        val settled = if (score == null) missing else format(score)
        val text = if (score == null) missing else format(shown.toDouble())
        val ink = if ((kind == ScoreRingStyle.Neon || kind == ScoreRingStyle.Figure) && colors.dark && score != null) tint else colors.text
        if (kind == ScoreRingStyle.Figure) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(ring * 0.05f)) {
                Icon(metric.symbol, contentDescription = null, tint = tint, modifier = Modifier.size(ring * 0.22f))
                RingNumber(text, settled, ring * 0.46f, ring, ink)
            }
        } else {
            RingNumber(text, settled, ring * (if (kind == ScoreRingStyle.Dial) 0.40f else 0.36f), ring * 0.7f, ink)
        }
    }
}

/** The symbol a score carries where no ring is drawn: its key metric's. */
private val OrganicMetric.symbol: ImageVector
    get() = when (this) {
        OrganicMetric.Charge -> KeyMetric.CHARGE
        OrganicMetric.Effort -> KeyMetric.EFFORT
        OrganicMetric.Rest -> KeyMetric.REST
    }.icon

/** The figure on one line at [size], smaller when [settled] would be wider than [room] ("14.8", "100"). */
@Composable
private fun RingNumber(text: String, settled: String, size: Dp, room: Dp, color: Color) {
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    val style = Forge.type.heroNumber.copy(fontSize = with(density) { size.toSp() } * forgeFigureScale, fontFeatureSettings = "tnum")
    val fit = remember(settled, style, room, density) {
        val width = measurer.measure(settled, style, softWrap = false, maxLines = 1).size.width
        val available = with(density) { room.toPx() }
        if (width <= available) 1f else (available / width).coerceAtLeast(0.5f)
    }
    Text(text, style = style.copy(fontSize = style.fontSize * fit), color = color, textAlign = TextAlign.Center, maxLines = 1,
         softWrap = false)
}

// MARK: The kinds. Every line stands on the circle of the ring's diameter, as iOS strokes it.

/** A crisp arc over its own soft light. The light is a layer of its own, so only it is blurred. */
@Composable
private fun NeonRing(filled: Float, tint: Color, diameter: Dp, ring: Dp, rings: ThemeRingStyle) {
    val line = rings.lineWidth(ring * 0.07f)
    val cap = rings.cap(StrokeCap.Round)
    val light = if (Forge.colors.dark) 0.55f else 0.4f
    Canvas(Modifier.size(diameter)) {
        arc(rings.track(tint.copy(alpha = tint.alpha * 0.14f)), ring.toPx(), 0f, 360f, Stroke(line.toPx()))
    }
    if (filled > 0f) {
        val blur = ring * 0.05f
        Canvas(Modifier.requiredSize(diameter * GLOW_ROOM).graphicsLayer {
            if (blurSupported) renderEffect = BlurEffect(blur.toPx(), blur.toPx(), TileMode.Decal)
        }) {
            // Without blur a wider, fainter line stands for the light.
            if (blurSupported) arc(tint.copy(alpha = tint.alpha * light), ring.toPx(), -90f, sweep(filled), Stroke(line.toPx(), cap = cap))
            else arc(tint.copy(alpha = tint.alpha * 0.2f), ring.toPx(), -90f, sweep(filled), Stroke(line.toPx() * 2, cap = cap))
        }
        Canvas(Modifier.size(diameter)) { arc(tint, ring.toPx(), -90f, sweep(filled), Stroke(line.toPx(), cap = cap)) }
    }
}

/** A drawn arc's sweep: never quite nothing, so a low score still shows its rounded end. */
private fun sweep(filled: Float, full: Float = 360f): Float = maxOf(filled, 0.0001f) * full

/** An arc on the circle of [across] pixels around the middle; [start] in degrees clockwise from 3 o'clock. */
private fun DrawScope.arc(color: Color, across: Float, start: Float, sweep: Float, stroke: Stroke) {
    drawArc(color, start, sweep, false, Offset(center.x - across / 2, center.y - across / 2), Size(across, across), style = stroke)
}

private fun DrawScope.segments(filled: Float, count: Int, tint: Color, across: Float, rings: ThemeRingStyle) {
    val stroke = Stroke(rings.lineWidth(across * 0.11f), cap = StrokeCap.Butt)
    val sweep = StyledRingGeometry.blockSweep(count)
    val reach = filled * 360f
    for (i in 0 until count) {
        val start = StyledRingGeometry.blockStart(i, count)
        arc(tint.copy(alpha = tint.alpha * 0.16f), across, start - 90f, sweep, stroke)
        val lit = min(sweep, reach - start)
        if (lit > 0f) arc(tint, across, start - 90f, lit, stroke)
    }
}

private fun DrawScope.dial(filled: Float, tint: Color, ink: Color, across: Float, rings: ThemeRingStyle) {
    arc(ink.copy(alpha = ink.alpha * 0.22f), across, 0f, 360f, Stroke(maxOf(1.dp.toPx(), across * 0.018f)))
    if (filled <= 0f) return
    val sweep = sweep(filled)
    arc(tint, across, -90f, sweep, Stroke(rings.lineWidth(across * 0.035f), cap = StrokeCap.Round))
    val angle = Math.toRadians((sweep - 90f).toDouble())
    val tip = Offset(center.x + across / 2 * cos(angle).toFloat(), center.y + across / 2 * sin(angle).toFloat())
    drawCircle(tint, radius = rings.lineWidth(across * 0.11f) / 2, center = tip)
}

private fun DrawScope.gauge(filled: Float, tint: Color, across: Float, rings: ThemeRingStyle) {
    val stroke = Stroke(rings.lineWidth(across * 0.11f), cap = rings.cap(StrokeCap.Round))
    arc(rings.track(tint.copy(alpha = tint.alpha * 0.18f)), across, StyledRingGeometry.GAUGE_START, StyledRingGeometry.GAUGE_SWEEP, stroke)
    if (filled > 0f) arc(tint, across, StyledRingGeometry.GAUGE_START, sweep(filled, StyledRingGeometry.GAUGE_SWEEP), stroke)
}

/** A disc filled from below to [filled], its surface one gentle wave; [wave] and [disc] are reused between frames. */
private fun DrawScope.level(filled: Float, tint: Color, dark: Boolean, across: Float, wave: Path, disc: Path) {
    val left = center.x - across / 2
    val top = center.y - across / 2
    drawCircle(tint.copy(alpha = tint.alpha * 0.14f), radius = across / 2)
    if (filled > 0f) {
        wave.reset()
        wave.moveTo(left, top + across)
        for (step in 0..24) {
            val x = step / 24f
            wave.lineTo(left + across * x, top + across * StyledRingGeometry.levelTop(filled, x))
        }
        wave.lineTo(left + across, top + across)
        wave.close()
        disc.reset()
        disc.addOval(androidx.compose.ui.geometry.Rect(center, across / 2))
        clipPath(disc) { drawPath(wave, tint.copy(alpha = tint.alpha * (if (dark) 0.5f else 0.42f))) }
    }
    val line = across * 0.028f
    drawCircle(tint, radius = (across - line) / 2, style = Stroke(line))
}
