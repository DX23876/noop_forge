package com.noop.ui.forge

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.noop.core.CoreDayPage
import com.noop.core.CoreDayPage.State
import kotlin.math.pow
import kotlin.math.sin

/**
 * The line of the day page (iOS `ForgeDayTrailLine`): the wearer's pulse from top to bottom, narrow and dark while it was
 * calm, wide and bright where it was high, the colour of sleep in sleep, a thin cold line where nothing was measured or
 * the hour has not come. What it is made of is the theme's ([ThemeTrail]). Drawn once behind all rows, so it never
 * breaks between them; the rows say the same in words. Presentation only.
 */
internal object DayTrailLine {
    /** The highest level of the pulse scale. */
    private const val TOP_LEVEL = 5.0

    /** A row's stretch of time and where it stands, in pixels. */
    data class Segment(val from: Long, val to: Long, val top: Float, val bottom: Float)

    /** One place on the line. */
    data class Spot(val y: Float, val level: Double, val state: State)

    /** The colours of one drawing, looked up once. */
    @Immutable
    class Ink(val trail: ThemeTrail, private val steps: List<Color>, private val asleep: Color, val cold: Color, val dark: Boolean) {
        fun pulse(level: Double): Color = ForgePulseColors.color(level, steps)
        fun of(spot: Spot): Color = if (spot.state == State.ASLEEP) asleep else pulse(spot.level)
    }

    @Composable
    fun rememberInk(): Ink {
        val trail = ThemeTrail.active
        val steps = ForgePulseColors.steps()
        val colors = Forge.colors
        val asleep = trail.asleep?.resolve() ?: colors.rest
        return remember(trail, steps, asleep, colors) { Ink(trail, steps, asleep, colors.textTertiary, colors.dark) }
    }

    /** Full width in dp at a level: a calm pulse is a good third of the theme's width, zone 5 all of it. */
    fun width(level: Double, trail: ThemeTrail): Float =
        trail.width * (0.36 + 0.64 * (level / TOP_LEVEL).coerceIn(0.0, 1.0).pow(0.75)).toFloat()

    /** The line cut where it changes between measured and not, each piece reaching to the next so nothing gapes.
     *  Points closer than [finest] pixels are finer than the eye and only cost time. */
    fun runs(page: CoreDayPage.Page, segments: List<Segment>, finest: Float): List<List<Spot>> {
        if (page.states.isEmpty()) return emptyList()
        fun spot(ts: Long, y: Float) = Spot(y, page.level(ts) ?: 0.0, page.state(ts))
        val spots = mutableListOf<Spot>()
        for (s in segments) {
            if (s.bottom <= s.top) continue
            if (s.to <= s.from) {
                // A row without length (now): what was, all the way through it.
                val before = spot(maxOf(page.from, s.from - 1), s.top)
                spots += before
                spots += before.copy(y = s.bottom)
                continue
            }
            val perSecond = (s.bottom - s.top) / (s.to - s.from)
            spots += spot(s.from, s.top)
            var ts = page.from + ((s.from - page.from) / page.step + 1) * page.step
            while (ts < s.to) {
                val y = s.top + (ts - s.from) * perSecond
                if (y - spots.last().y >= finest) spots += spot(ts, y)
                ts += page.step
            }
            spots += spot(s.to - 1, s.bottom)
        }
        fun family(state: State) = when (state) { State.AHEAD -> 2; State.SILENT -> 1; else -> 0 }
        val runs = mutableListOf<MutableList<Spot>>()
        for (spot in spots) {
            val last = runs.lastOrNull()?.last()
            if (last != null && family(last.state) == family(spot.state)) runs.last() += spot
            else {
                if (last != null) runs.last() += last.copy(y = spot.y)
                runs += mutableListOf(spot)
            }
        }
        return runs
    }

    /** The same irregularity on every drawing: glowing coal has no straight edge, and it never crawls. */
    private fun noise(index: Int, salt: Int = 0): Float {
        var x = (index.toLong() * 73_856_093L) xor ((salt + 1L) * 19_349_663L)
        x = x xor (x ushr 13); x *= 0x5bd1e995L; x = x xor (x ushr 15)
        return ((x and Long.MAX_VALUE) % 1_000L) / 1_000f
    }

    fun DrawScope.drawDayTrail(runs: List<List<Spot>>, x: Float, ink: Ink) {
        for (run in runs) when (run.first().state) {
            State.SILENT, State.AHEAD -> cold(run, x, ink)
            else -> if (run.size > 1 && run.last().y > run.first().y) when (ink.trail.style) {
                ThemeTrailStyle.EMBER -> ember(run, x, ink)
                ThemeTrailStyle.THREAD -> thread(run, x, ink)
                ThemeTrailStyle.STROKES -> strokes(run, x, ink)
                ThemeTrailStyle.LINE -> drawPath(band(run, x) { _, s, _ -> half(s, ink) }, shade(run) { ink.of(it) })
            }
        }
    }

    private fun DrawScope.half(s: Spot, ink: Ink): Float = width(s.level, ink.trail).dp.toPx() / 2

    private fun shade(run: List<Spot>, color: (Spot) -> Color): Brush {
        val top = run.first().y
        val height = run.last().y - top
        val every = maxOf(1, run.size / 48)
        val stops = run.filterIndexed { i, _ -> i % every == 0 || i == run.lastIndex }.map { (it.y - top) / height to color(it) }
        return Brush.verticalGradient(*stops.toTypedArray(), startY = top, endY = run.last().y)
    }

    /** A closed band around the middle, `half` wide to each side. */
    private fun band(run: List<Spot>, x: Float, half: (Int, Spot, Int) -> Float): Path = Path().apply {
        moveTo(x - half(0, run[0], -1), run[0].y)
        curve(run.mapIndexed { i, s -> Offset(x - half(i, s, -1), s.y) })
        val right = run.mapIndexed { i, s -> Offset(x + half(i, s, 1), s.y) }.asReversed()
        lineTo(right[0].x, right[0].y)
        curve(right)
        close()
    }

    private fun Path.curve(points: List<Offset>) = points.zipWithNext { a, b ->
        val middle = (a.y + b.y) / 2
        cubicTo(a.x, middle, b.x, middle, b.x, b.y)
    }

    private fun DrawScope.ember(run: List<Spot>, x: Float, ink: Ink) {
        fun heat(s: Spot) = if (s.state == State.ASLEEP) 0f else (0.2 + s.level / 3.5).coerceIn(0.0, 1.0).toFloat()
        if (ink.trail.glow > 0) {
            // Light swells and fades: the heat around a point is the mean of its neighbours, so a glow has no corners.
            val warmth = run.indices.map { i -> (i - SWELL..i + SWELL).map { heat(run[it.coerceIn(run.indices)]) }.average().toFloat() }
            val reach = width(TOP_LEVEL, ink.trail).dp.toPx() * 1.7f
            // Soft round lights closely behind each other, since a blur is not drawn on every phone this runs on.
            var last = Float.NEGATIVE_INFINITY
            run.forEachIndexed { i, s ->
                val radius = half(s, ink) + reach * warmth[i]
                val step = radius / 5
                if (warmth[i] <= 0f || s.y - last < step) return@forEachIndexed
                last = s.y
                val light = ink.of(s).copy(alpha = ink.trail.glow * warmth[i] * (if (ink.dark) 0.16f else 0.1f))
                val center = Offset(x, s.y)
                drawCircle(Brush.radialGradient(0f to light, 0.45f to light.copy(alpha = light.alpha * 0.45f), 1f to light.copy(alpha = 0f),
                                                center = center, radius = radius), radius, center)
            }
        }
        drawPath(band(run, x) { i, s, side -> half(s, ink) * (0.86f + 0.28f * noise(i, if (side > 0) 1 else 2)) }, shade(run) { ink.of(it) })
        // The heart of the ember, hotter than its rim.
        for (share in HEART) drawPath(band(run, x) { i, s, _ -> half(s, ink) * share * (0.7f + 0.6f * noise(i, 3)) },
                                      shade(run) { Color.White.copy(alpha = heat(it) * (if (ink.dark) 0.36f else 0.3f)) })  // theme-ok: the white heat of the ember
        // Sparks beside the hot stretches.
        run.forEachIndexed { i, s ->
            if (s.state == State.AWAKE && s.level > 2 && noise(i, 4) < 0.16f + s.level * 0.06f) {
                val side = if (noise(i, 5) < 0.5f) -1 else 1
                drawCircle(ink.of(s).copy(alpha = 0.85f), (0.6f + 1.1f * noise(i, 7)).dp.toPx(), Offset(x + side * half(s, ink) * (1.3f + 1.5f * noise(i, 6)), s.y))
            }
        }
    }

    private fun DrawScope.thread(run: List<Spot>, x: Float, ink: Ink) {
        val strands = 7
        val brush = shade(run) { ink.of(it) }
        fun strand(n: Int): Path {
            val across = n / (strands - 1f) * 2 - 1
            // Strands cross where the pulse is calm and fan out where it is high.
            val points = run.map { s -> Offset(x + half(s, ink) * (across * 0.8f + 0.28f * sin(s.y.toDp().value / 21 + n * 1.7f)), s.y) }
            return Path().apply { moveTo(points[0].x, points[0].y); curve(points) }
        }
        if (ink.trail.glow > 0) for (n in 1 until strands step 2) for (wide in STRAND_GLOW)
            drawPath(strand(n), brush, alpha = ink.trail.glow * (if (ink.dark) 0.2f else 0.13f), style = Stroke(wide.dp.toPx(), cap = StrokeCap.Round))
        for (n in 0 until strands) drawPath(strand(n), brush, style = Stroke((if (n == strands / 2) 1.6f else 0.8f).dp.toPx(), cap = StrokeCap.Round))
    }

    private fun DrawScope.strokes(run: List<Spot>, x: Float, ink: Ink) {
        var place = 0
        var index = 0
        var y = run.first().y + 2.dp.toPx()
        while (y < run.last().y) {
            while (place + 1 < run.size && run[place + 1].y <= y) place += 1
            val wide = half(run[place], ink) * (0.88f + 0.24f * noise(index, 8))
            drawLine(ink.of(run[place]), Offset(x - wide, y), Offset(x + wide, y), 1.8.dp.toPx(), StrokeCap.Round)
            y += 5.dp.toPx(); index += 1
        }
    }

    /** Nothing measured, or still to come. */
    private fun DrawScope.cold(run: List<Spot>, x: Float, ink: Ink) {
        val ahead = run.first().state == State.AHEAD
        drawLine(ink.cold.copy(alpha = if (ahead) 0.7f else 0.5f), Offset(x, run.first().y), Offset(x, run.last().y), 1.5.dp.toPx(), StrokeCap.Round,
                 if (ahead) PathEffect.dashPathEffect(floatArrayOf(0.5.dp.toPx(), 6.dp.toPx())) else null)
    }

    /** Points to each side over which the glow swells. */
    private const val SWELL = 4
    private val HEART = listOf(0.44f, 0.24f)
    private val STRAND_GLOW = listOf(7f, 4.5f, 2.5f)
}

/** The brightest point of the line: now. */
@Composable
internal fun ForgeDayNowPoint(level: Double, modifier: Modifier = Modifier) {
    val ink = DayTrailLine.rememberInk()
    val breath = if (com.noop.ui.rememberPoseStill()) null
        else rememberInfiniteTransition(label = "now").animateFloat(0.55f, 0.95f, infiniteRepeatable(tween(1_800, easing = LinearEasing), RepeatMode.Reverse), label = "breath")
    val color = ink.pulse(level.coerceAtLeast(2.5))
    // A layer of its own: its breath redraws this point and not the line of the day under it.
    Canvas(modifier.size(36.dp).graphicsLayer {}) {
        val glow = (breath?.value ?: 0.55f) * ink.trail.glow.coerceAtLeast(0.35f)
        drawCircle(Brush.radialGradient(listOf(color.copy(alpha = glow), color.copy(alpha = 0f))), 18.dp.toPx())
        drawCircle(color, 7.dp.toPx())
        drawCircle(Color.White, 3.dp.toPx())  // theme-ok: the white heat of now
    }
}

/** A day in 24 hours, in the theme's colours: the same width and colour rule as the large line. */
@Composable
internal fun ForgeDaySmallTrail(hours: List<Double?>, modifier: Modifier) {
    val ink = DayTrailLine.rememberInk()
    Canvas(modifier) {
        if (hours.isEmpty()) return@Canvas
        val step = size.height / hours.size
        val strokes = ink.trail.style == ThemeTrailStyle.STROKES
        hours.forEachIndexed { i, level ->
            val wide = level?.let { DayTrailLine.width(it, ink.trail) / ink.trail.width * size.width } ?: 1.dp.toPx()
            val tall = if (strokes) maxOf(1f, step * 0.55f) else step + 0.5f
            drawRoundRect(level?.let(ink::pulse) ?: ink.cold.copy(alpha = 0.4f), Offset((size.width - wide) / 2, i * step), Size(wide, tall),
                          CornerRadius(minOf(1.2.dp.toPx(), wide / 2)))
        }
    }
}
