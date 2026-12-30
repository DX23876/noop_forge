package com.noop.ui.forge

import android.graphics.BlurMaskFilter
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.ui.rememberReduceMotion
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin

/**
 * The way to the next medal as a tube of cut glass in the colours of the medal's own frame (iOS `MedalBar`; change both together). With
 * [runs] it fills when it appears and a light runs through it now and then; otherwise it stands still.
 */
@Composable
internal fun MedalBar(share: Double, colours: List<String>, height: Dp, modifier: Modifier = Modifier, runs: Boolean = false) {
    val moves = runs && !rememberReduceMotion()
    val full = share.toFloat().coerceIn(0f, 1f)
    val ink = Forge.colors.text
    val tones = remember(colours) { colours.map { Color(0xFF000000 or it.toLong(16)) } }   // theme-ok: the medal's own glass
    var nanos by remember { mutableLongStateOf(0L) }
    LaunchedEffect(moves) {
        if (!moves) return@LaunchedEffect
        val began = withFrameNanos { it }
        while (true) withFrameNanos { if (it - began - nanos >= 32_000_000) nanos = it - began }
    }
    Canvas(modifier.height(height)) { paintGlass(tones, ink, full, if (moves) nanos / 1e9f else null, glows = runs) }
}

/** How far it is filled [t] seconds after it appeared: quick at first, then gently to its place. */
internal fun medalBarFilled(t: Float, share: Float): Float {
    val x = ((t - 0.35f) / 1.3f).coerceIn(0f, 1f)
    return share * (1 - (1 - x).pow(3))
}

// theme-ok: every colour below is light and shadow on the medal's glass, not a colour of the page
private fun DrawScope.paintGlass(tones: List<Color>, ink: Color, full: Float, passed: Float?, glows: Boolean) {
    val h = size.height
    val round = CornerRadius(h / 2)
    drawRoundRect(ink.copy(alpha = 0.1f), cornerRadius = round)
    drawRoundRect(ink.copy(alpha = 0.12f), cornerRadius = round, style = Stroke(1.dp.toPx()))
    val now = passed?.let { medalBarFilled(it, full) } ?: full
    if (now <= 0f || tones.size < 2) return
    val w = max(h, size.width * now)
    val light = Brush.horizontalGradient(tones, startX = 0f, endX = w)
    if (glows) drawIntoCanvas { canvas ->
        val paint = Paint()
        light.applyTo(Size(w, h), paint, 0.65f)
        paint.asFrameworkPaint().maskFilter = BlurMaskFilter(9.dp.toPx(), BlurMaskFilter.Blur.NORMAL)
        canvas.drawRoundRect(0f, 0f, w, h, h / 2, h / 2, paint)
    }
    clipPath(Path().apply { addRoundRect(RoundRect(Rect(0f, 0f, w, h), round)) }) {
        drawRect(light, size = Size(w, h))
        // The cuts: every facet takes the light at its own angle.
        val step = h * 1.15f
        for (i in 0..(w / step).toInt() + 1) {
            val x = i * step - step / 2
            drawPath(shape(listOf(Offset(x, 0f), Offset(x + step, 0f), Offset(x + step / 2, h))), Color.White.copy(alpha = floatArrayOf(0.26f, 0.10f, 0.18f)[i % 3]))   // theme-ok: light on the medal's glass
            drawPath(shape(listOf(Offset(x + step / 2, h), Offset(x + step * 1.5f, h), Offset(x + step, 0f))), Color.Black.copy(alpha = floatArrayOf(0.10f, 0.22f, 0.14f)[i % 3]))   // theme-ok: light on the medal's glass
        }
        drawRoundRect(Color.White.copy(alpha = 0.45f), Offset(h * 0.35f, h * 0.12f), Size(max(0f, w - h * 0.7f), h * 0.16f), CornerRadius(h * 0.08f))   // theme-ok: light on the medal's glass
        // A light runs along the glass, then the tube rests for a while.
        if (passed != null && passed > 1.7f) {
            val at = (passed - 1.7f) % 4.2f / 1.3f
            if (at < 1f) {
                val x = -h + (w + 2 * h) * at
                drawPath(shape(listOf(Offset(x, 0f), Offset(x + h * 1.3f, 0f), Offset(x + h * 0.6f, h), Offset(x - h * 0.7f, h))),
                         Color.White.copy(alpha = 0.55f * sin(PI.toFloat() * at)))   // theme-ok: light on the medal's glass
            }
        }
        // The tip burns brightest.
        val tip = Offset(w - h * 0.5f, h / 2)
        drawCircle(Brush.radialGradient(listOf(Color.White.copy(alpha = 0.85f), Color.White.copy(alpha = 0f)), tip, h * 1.6f), h * 1.6f, tip)   // theme-ok: light on the medal's glass
    }
}

private fun shape(points: List<Offset>): Path = Path().apply {
    points.forEachIndexed { i, p -> if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
    close()
}
