package com.noop.ui.forge

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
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
import androidx.compose.ui.composed
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import com.noop.ui.rememberPoseStill
import com.noop.ui.rememberReduceMotion
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.roundToLong

// Analysis migration required: no. Drawing pieces of the Lumen Today set.

// MARK: - Text

/** "1h 24m", "45m", "2h" (iOS `LumenText.duration`); "—" for a length that is not a number. */
@Composable
internal fun lumenDuration(minutes: Double): String {
    if (!minutes.isFinite()) return "—"
    val total = max(0L, minutes.roundToLong()).toInt()
    val h = total / 60
    val m = total % 60
    return when {
        h == 0 -> stringResource(R.string.lumen_dur_m, m)
        m == 0 -> stringResource(R.string.lumen_dur_h, h)
        else -> stringResource(R.string.lumen_dur_hm, h, m)
    }
}

/** A time of day in the wearer's clock (iOS `LumenText.clock`), from unix seconds. */
@Composable
internal fun lumenClock(epochSec: Long): String =
    java.time.Instant.ofEpochSecond(epochSec).atZone(java.time.ZoneId.systemDefault()).format(rememberClockFormatter())

/** A whole number with the language's grouping (iOS `LumenText.grouped`); "—" for one that is not a number. */
internal fun lumenGrouped(value: Double): String =
    if (!value.isFinite()) "—" else NumberFormat.getIntegerInstance(Locale.getDefault()).format(value.roundToLong())

// MARK: - The card surface

/** The set's card: the theme's surface with a hairline edge (iOS `lumenCard`). */
@Composable
internal fun Modifier.lumenCard(radius: Dp): Modifier {
    val shape = RoundedCornerShape(radius)
    return background(forgeCardSurface(), shape).border(0.5.dp, LumenPalette.white.copy(alpha = 0.06f), shape)
}

// MARK: - The gradient icon

/** A grey of the same lightness, for a dimmed icon (SwiftUI `saturation(0)`). */
private fun Color.greyed(): Color {
    val l = 0.2126f * red + 0.7152f * green + 0.0722f * blue
    return Color(l, l, l, alpha)
}

/** A capsule icon with a vertical gradient, a gloss and a soft coloured shadow (iOS `LumenGlossTile`). */
@Composable
internal fun LumenGlossTile(icon: ImageVector, tint: LumenPalette.Tint, side: Dp = 36.dp, beat: Int? = null,
                            dimmed: Boolean = false) {
    val top = if (dimmed) tint.top.greyed() else tint.top
    val bottom = if (dimmed) tint.bottom.greyed() else tint.bottom
    Box(Modifier.size(width = side * 1.18f, height = side)
            .then(if (dimmed) Modifier.alpha(0.5f)
                  else Modifier.shadow(7.dp, CircleShape, clip = false, ambientColor = tint.bottom.copy(alpha = 0.45f),
                                       spotColor = tint.bottom.copy(alpha = 0.45f)))
            .background(Brush.verticalGradient(listOf(top, bottom)), CircleShape),
        contentAlignment = Alignment.Center) {
        Box(Modifier.fillMaxSize().padding(1.5.dp).background(
            Brush.verticalGradient(0f to LumenPalette.white.copy(alpha = 0.28f), 0.5f to LumenPalette.white.copy(alpha = 0f),
                                   1f to LumenPalette.white.copy(alpha = 0f)), CircleShape))
        Box(Modifier.fillMaxSize().border(0.75.dp, LumenPalette.white.copy(alpha = 0.25f), CircleShape))
        Icon(icon, contentDescription = null, tint = LumenPalette.white,
             modifier = Modifier.size(side * 0.5f).lumenBeat(if (dimmed) null else beat))
    }
}

/**
 * Swells twice per beat at [bpm], as a heart does (iOS `LumenBeat`): 1.16, back, 1.08, back, then rest, over one
 * period of 60 / bpm seconds. Still without a pulse, while motion is posed still, and while nobody can see it: scrolled
 * out of sight or under a page, sheet or dialog. The scale is read as it is drawn, so a beat composes nothing.
 */
internal fun Modifier.lumenBeat(bpm: Int?): Modifier = composed {
    val still = rememberPoseStill()
    if (bpm == null || bpm <= 0 || still) return@composed this
    var onScreen by remember { mutableStateOf(false) }
    val tracked = tracksOnScreen { onScreen = it }
    if (!onScreen || rememberForgeCovered()) return@composed tracked
    val period = (60_000 / bpm.coerceIn(30, 200))
    val transition = rememberInfiniteTransition()
    val scale by transition.animateFloat(1f, 1.0001f, infiniteRepeatable(keyframes {
        durationMillis = period
        1f at 0
        1.16f at (period * 0.12f).roundToInt() using FastOutSlowInEasing
        1f at (period * 0.26f).roundToInt() using FastOutSlowInEasing
        1.08f at (period * 0.36f).roundToInt() using FastOutSlowInEasing
        1f at (period * 0.52f).roundToInt() using LinearEasing
        1f at period
    }))
    tracked.graphicsLayer { scaleX = scale; scaleY = scale }
}

/** Reports whether any part of this is in the window: a column that scrolls keeps what it scrolled away composed. */
private fun Modifier.tracksOnScreen(report: (Boolean) -> Unit): Modifier =
    onGloballyPositioned { val r = it.boundsInWindow(); report(r.width > 0f && r.height > 0f) }

/** A dot with a halo that grows and fades, for a live reading (iOS `LumenLiveDot`); no halo when still or out of sight. */
@Composable
internal fun LumenLiveDot(color: Color) {
    val still = rememberPoseStill()
    val covered = rememberForgeCovered()
    var onScreen by remember { mutableStateOf(false) }
    Box(Modifier.size(16.dp).tracksOnScreen { onScreen = it }, contentAlignment = Alignment.Center) {
        if (!still && onScreen && !covered) {
            val transition = rememberInfiniteTransition()
            val t by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(1400, easing = FastOutSlowInEasing),
                                                                       RepeatMode.Restart))
            Box(Modifier.size(14.dp).graphicsLayer { scaleX = 0.5f + 0.5f * t; scaleY = scaleX; alpha = 1f - t }
                    .background(color.copy(alpha = 0.28f), CircleShape))
        }
        Box(Modifier.size(7.dp).background(color, CircleShape))
    }
}

// MARK: - The pill

/** What sits at a pill's trailing edge (iOS `LumenSlotPill.Accessory`). */
internal sealed interface LumenAccessory {
    data object None : LumenAccessory
    data object Chevron : LumenAccessory
    /** A ring filled to the share (0 to 1). */
    data class Progress(val value: Double) : LumenAccessory
    /** A ring filled to the share, with the target band beside it and a tick at its middle (0 to 1). */
    data class Target(val value: Double, val low: Double, val high: Double) : LumenAccessory
    data object Live : LumenAccessory
}

/**
 * The 60 dp capsule every tile of the set is drawn as: the gradient icon, a title and a line, an accessory (iOS
 * `LumenSlotPill`). On its first appearance the title's digits read 0 and roll to the figure, at once under reduced
 * motion. Read by a screen reader as "subtitle, title", as one button.
 */
@Composable
internal fun LumenSlotPill(icon: ImageVector, tint: LumenPalette.Tint, title: String, subtitle: String,
                           accessory: LumenAccessory = LumenAccessory.Chevron, beat: Int? = null, dimmed: Boolean = false,
                           glow: Boolean = false, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val colors = Forge.colors
    val reduce = rememberReduceMotion()
    var entered by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        if (!entered) { if (!reduce) kotlinx.coroutines.delay(120); entered = true }
    }
    val fill by animateFloatAsState(if (entered) 1f else 0f, if (reduce) tween(0) else tween(600))
    val shownTitle = if (entered) title else title.map { if (it.isDigit()) '0' else it }.joinToString("")
    val shape = CircleShape
    Row(modifier.fillMaxWidth().heightIn(min = LumenMetrics.pillHeight)
            .then(if (glow) Modifier.drawBehind {
                // A soft glow in the icon's colour behind the pill, a few widening layers in place of a blur.
                for (i in 1..4) {
                    val grow = (i * 3).dp.toPx()
                    drawRoundRect(tint.bottom.copy(alpha = 0.18f / i), Offset(-grow, -grow),
                                  Size(size.width + 2 * grow, size.height + 2 * grow),
                                  CornerRadius(size.height / 2 + grow))
                }
            } else Modifier)
            .background(Brush.verticalGradient(listOf(LumenPalette.white.copy(alpha = 0.075f),
                                                      LumenPalette.white.copy(alpha = 0.045f))), shape)
            .border(if (glow) 1.dp else 0.5.dp,
                    if (glow) tint.top.copy(alpha = 0.55f) else LumenPalette.white.copy(alpha = 0.09f), shape)
            .clickable(role = Role.Button, onClick = onClick)
            .clearAndSetSemantics { contentDescription = listOf(subtitle, title).joinToString(", "); role = Role.Button }
            .padding(start = 9.dp, end = 13.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        LumenGlossTile(icon, tint, 36.dp, beat, dimmed)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            AnimatedContent(shownTitle, transitionSpec = {
                if (reduce) fadeIn(tween(0)) togetherWith fadeOut(tween(0))
                else (slideInVertically(tween(450)) { it / 2 } + fadeIn(tween(450))) togetherWith
                    (slideOutVertically(tween(450)) { -it / 2 } + fadeOut(tween(300)))
            }) { text ->
                ShrinkText(text, lumenSans(LumenMetrics.subhead, FontWeight.SemiBold),
                           if (dimmed) LumenPalette.faint else colors.text, minScale = 0.72f)
            }
            ShrinkText(subtitle, lumenSans(LumenMetrics.caption), LumenPalette.copy, minScale = 0.72f)
        }
        when (accessory) {
            LumenAccessory.None -> Unit
            LumenAccessory.Chevron -> Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = LumenPalette.faint,
                                          modifier = Modifier.size(16.dp))
            is LumenAccessory.Progress -> LumenRing(accessory.value * fill, null, tint.top)
            is LumenAccessory.Target -> LumenRing(accessory.value * fill, accessory.low to accessory.high, tint.top)
            LumenAccessory.Live -> LumenLiveDot(tint.top)
        }
    }
}

/** The pill's 20 dp ring: a faint track, the share in [color] and, for a target, its band and a tick at its middle. */
@Composable
private fun LumenRing(value: Double, band: Pair<Double, Double>?, color: Color) {
    val shown by animateFloatAsState(value.coerceIn(0.001, 1.0).toFloat(), tween(600))
    Canvas(Modifier.size(20.dp)) {
        val stroke = 3.dp.toPx()
        val inset = 1.5.dp.toPx()
        val arcSize = Size(size.width - 2 * inset, size.height - 2 * inset)
        val topLeft = Offset(inset, inset)
        drawCircle(LumenPalette.white.copy(alpha = 0.1f), radius = arcSize.width / 2, style = Stroke(stroke))
        if (band != null) {
            val lo = band.first.coerceIn(0.0, 1.0).toFloat()
            val hi = band.second.coerceIn(0.0, 1.0).toFloat()
            if (hi > lo) drawArc(LumenPalette.white.copy(alpha = 0.22f), -90f + 360f * lo, 360f * (hi - lo), false,
                                 topLeft, arcSize, style = Stroke(stroke))
        }
        drawArc(color, -90f, 360f * shown, false, topLeft, arcSize, style = Stroke(stroke, cap = StrokeCap.Round))
        if (band != null) {
            val mid = ((band.first + band.second) / 2).coerceIn(0.0, 1.0).toFloat()
            rotate(360f * mid) {
                val w = 1.6.dp.toPx()
                val h = 3.dp.toPx()
                drawRoundRect(LumenPalette.white, Offset(center.x - w / 2, center.y - 8.5.dp.toPx() - h / 2), Size(w, h),
                              CornerRadius(w / 2))
            }
        }
    }
}

// MARK: - Small pieces

/** A thin right chevron drawn as a stroke (iOS `LumenChevron`). */
@Composable
internal fun LumenChevron(size: Dp = 8.dp, color: Color = LumenPalette.chevronDim) {
    Canvas(Modifier.size(size)) {
        val s = this.size.width
        val p = Path().apply { moveTo(s * 0.3f, 0f); lineTo(s * 0.8f, s * 0.5f); lineTo(s * 0.3f, s) }
        drawPath(p, color, style = Stroke(1.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** A small capitalised section label (iOS `LumenSectionLabel`). */
@Composable
internal fun LumenSectionLabel(text: String, color: Color = LumenPalette.faint) {
    Text(text.uppercase(Locale.getDefault()), style = lumenSans(LumenMetrics.eyebrow, FontWeight.SemiBold).copy(letterSpacing = 1.2.sp),
         color = color, maxLines = 1)
}

/** The set's line glyphs, drawn on a 24-unit grid: moon, heart, lungs and a spark (iOS `LumenGlyph`). */
internal enum class LumenGlyphKind { Moon, Heart, Lungs, Spark }

@Composable
internal fun LumenGlyph(kind: LumenGlyphKind, size: Dp = 21.dp, color: Color) {
    Canvas(Modifier.size(size)) {
        val s = this.size.width / 24f
        fun x(v: Float) = v * s
        val path = Path()
        when (kind) {
            LumenGlyphKind.Moon -> {
                path.moveTo(x(20f), x(14.5f))
                val r = 8.5f * s
                // Clockwise on screen from 74° to 196° round the first centre, then back the other way round the second.
                path.arcTo(Rect(Offset(x(17.676175f), x(6.323825f)), r), 74.13384f, 121.73232f, false)
                path.arcTo(Rect(Offset(x(11.823825f), x(12.176175f)), r), 254.13384f, -238.26768f, false)
                path.close()
            }
            LumenGlyphKind.Heart -> {
                path.moveTo(x(12f), x(20f))
                path.cubicTo(x(8f), x(17.5f), x(5f), x(14.2f), x(5f), x(10.6f))
                path.cubicTo(x(5f), x(6.1f), x(10f), x(5.1f), x(12f), x(8f))
                path.cubicTo(x(14f), x(5.1f), x(19f), x(6.1f), x(19f), x(10.6f))
                path.cubicTo(x(19f), x(14.2f), x(16f), x(17.5f), x(12f), x(20f))
            }
            LumenGlyphKind.Lungs -> {
                path.moveTo(x(12f), x(4f)); path.lineTo(x(12f), x(12f))
                path.moveTo(x(8.6f), x(20f))
                path.cubicTo(x(6.6f), x(20f), x(5f), x(18.6f), x(5f), x(16.6f))
                path.cubicTo(x(5f), x(13.9f), x(5.9f), x(11.5f), x(7.5f), x(9.9f))
                path.cubicTo(x(8.3f), x(9f), x(9.6f), x(9.6f), x(9.6f), x(10.8f))
                path.lineTo(x(9.6f), x(17.7f))
                path.cubicTo(x(9.6f), x(19f), x(9.1f), x(20f), x(8.6f), x(20f))
                path.moveTo(x(15.4f), x(20f))
                path.cubicTo(x(17.4f), x(20f), x(19f), x(18.6f), x(19f), x(16.6f))
                path.cubicTo(x(19f), x(13.9f), x(18.1f), x(11.5f), x(16.5f), x(9.9f))
                path.cubicTo(x(15.7f), x(9f), x(14.4f), x(9.6f), x(14.4f), x(10.8f))
                path.lineTo(x(14.4f), x(17.7f))
                path.cubicTo(x(14.4f), x(19f), x(14.9f), x(20f), x(15.4f), x(20f))
            }
            LumenGlyphKind.Spark -> {
                path.moveTo(x(12f), x(3.5f)); path.lineTo(x(13.6f), x(9f)); path.lineTo(x(19f), x(10.6f))
                path.lineTo(x(13.6f), x(12f)); path.lineTo(x(12f), x(17.5f)); path.lineTo(x(10.4f), x(12f))
                path.lineTo(x(5f), x(10.6f)); path.lineTo(x(10.4f), x(9f)); path.close()
            }
        }
        drawPath(path, color, style = Stroke(1.7f * s, cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** The clamp a share is drawn at: 0 to 1, and 0 for a share that is not a number. */
internal fun lumenShare(value: Double): Double = if (value.isFinite()) min(1.0, max(0.0, value)) else 0.0

/** The sign of a change as the set prints it: plus, minus, or ± inside a twentieth. */
internal fun lumenSign(change: Double): String = when {
    change > 0.05 -> "+"
    change < -0.05 -> "\u2212"
    else -> "±"
}
