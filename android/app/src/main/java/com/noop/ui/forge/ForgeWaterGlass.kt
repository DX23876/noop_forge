package com.noop.ui.forge

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.unit.dp
import com.noop.ui.rememberPoseStill
import kotlin.math.PI
import kotlin.math.sin

/**
 * A drinking glass filling with water, the water page's picture of the day (iOS `ForgeWaterGlass`): the level rises
 * with the figure under it and the surface sways for a few seconds after each change, then rests. Reduced motion, the
 * battery saver and the quiet setting keep the surface flat. The colours are water's own on any theme's card, so the
 * empty part is glass, not a dark ball on white. Decoration: the figures under it speak.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun ForgeWaterGlass(fraction: Float, modifier: Modifier = Modifier) {
    val water = ForgeTokens.StrandPalette.metricCyan.resolve()
    val deep = ForgeTokens.Color.systemBlue.resolve()
    val still = rememberPoseStill()
    val level by animateFloatAsState(fraction.coerceIn(0f, 1f), if (still) tween(0) else tween(900), label = "water")
    val sway = remember { Animatable(1f) }
    LaunchedEffect(fraction, still) {
        if (still) { sway.snapTo(1f); return@LaunchedEffect }
        sway.snapTo(0f)
        sway.animateTo(1f, tween(SETTLE_MS, easing = LinearEasing))
    }
    Box(modifier.size(172.dp, 136.dp), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(104.dp, 136.dp)) {
            val fade = 1f - sway.value
            drawGlass(level, phase = sway.value * SETTLE_MS / 1000f * 2.4f, swell = 3.5.dp.toPx() * fade * fade, water, deep)
        }
        Icon(Icons.Rounded.WaterDrop, null, Modifier.offset(70.dp, (-38).dp).size(20.dp), tint = water)
        Icon(Icons.Rounded.WaterDrop, null, Modifier.offset((-66).dp, 8.dp).size(13.dp), tint = water.copy(alpha = 0.6f))
        Icon(Icons.Rounded.AutoAwesome, null, Modifier.offset(62.dp, 30.dp).size(14.dp), tint = water.copy(alpha = 0.7f))
    }
}

/** How long the surface sways after a change. */
private const val SETTLE_MS = 3_200

/** Where the bubbles stand: across the glass, and up the water. */
private val BUBBLES = listOf(0.35f to 0.2f, 0.55f to 0.45f, 0.45f to 0.65f, 0.62f to 0.3f, 0.40f to 0.8f)

private fun DrawScope.drawGlass(level: Float, phase: Float, swell: Float, water: Color, deep: Color) {
    val glass = glassPath()
    drawPath(glass, Brush.verticalGradient(listOf(water.copy(alpha = 0.10f), water.copy(alpha = 0.04f))))
    clipPath(glass) {
        val surface = size.height * (1f - level.coerceAtLeast(0.035f))
        val body = Path().apply {
            moveTo(0f, size.height)
            for (step in 0..24) {
                val x = size.width * step / 24f
                lineTo(x, surface + (if (level > 0.001f) swell else 0f) * sin(phase + x / size.width * PI.toFloat() * 2.2f))
            }
            lineTo(size.width, size.height)
            close()
        }
        drawPath(body, Brush.verticalGradient(listOf(water.copy(alpha = 0.65f), water, deep.copy(alpha = 0.85f)),
                                              startY = surface, endY = size.height))
        if (level > 0.05f) BUBBLES.forEachIndexed { i, (x, up) ->
            drawCircle(Color.White.copy(alpha = 0.55f), radius = (3 + i % 3 * 2).dp.toPx() / 2, // theme-ok: light in the drawn water
                       center = Offset(size.width * x, size.height * (1f - level * up)))
        }
    }
    rotate(-5f, pivot = Offset(size.width * 0.22f, size.height * 0.42f)) {
        val wide = size.width * 0.07f
        val tall = size.height * 0.62f
        drawRoundRect(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.55f), Color.Transparent), // theme-ok: light on the drawn glass
                                             startY = size.height * 0.11f, endY = size.height * 0.73f),
                      topLeft = Offset(size.width * 0.22f - wide / 2, size.height * 0.11f), size = Size(wide, tall),
                      cornerRadius = CornerRadius(wide / 2))
    }
    drawPath(glass, water.copy(alpha = 0.55f), style = Stroke(2.dp.toPx()))
}

/** Wide at the rim, narrowing to a rounded foot. */
private fun DrawScope.glassPath(): Path {
    val inset = size.width * 0.12f
    val round = 8.dp.toPx()
    val w = size.width
    val h = size.height
    return Path().apply {
        moveTo(0f, 0f)
        lineTo(w, 0f)
        lineTo(w - inset, h - round)
        quadraticBezierTo(w - inset, h, w - inset - round, h)
        lineTo(inset + round, h)
        quadraticBezierTo(inset, h, inset, h - round)
        close()
    }
}
