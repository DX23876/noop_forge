package com.noop.ui.forge

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.CoreWayPlan
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.UnitSystem
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.text.NumberFormat
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.roundToInt

/*
 * What lies under and beside the ways on a drawing: the streets and paths of the map data on the phone, how long a stretch is, where
 * north is and where the wearer stands. The iPhone has a map for that; this app asks no map service.
 * Analysis migration required: no. Presentation only.
 */

/** The streets and paths around a place, as lines in metres from [origin]. [credit] has to be readable wherever they are drawn. */
internal class WaysGround private constructor(val origin: LatLng?, val roads: Path, val ways: Path, val credit: String?) {
    val isEmpty get() = origin == null

    companion object {
        fun of(json: JSONObject): WaysGround {
            fun lines(key: String) = json.optJSONArray(key).strings().mapNotNull { p -> runCatching { RouteMath.decode(p) }.getOrNull()?.takeIf { it.size > 1 } }
            val roads = lines("roads")
            val ways = lines("ways")
            val origin = WaysArea.of(roads + ways)?.middle
            fun path(lines: List<List<LatLng>>) = Path().apply {
                if (origin != null) lines.forEach { line -> line.forEachIndexed { i, p ->
                    val at = metersFrom(origin, p)
                    if (i == 0) moveTo(at.x, at.y) else lineTo(at.x, at.y)
                } }
            }
            return WaysGround(origin, path(roads), path(ways), json.str("creditText").takeIf { origin != null })
        }
    }
}

/** How far [p] lies east and south of [origin], in metres. */
private fun metersFrom(origin: LatLng, p: LatLng) =
    Offset(((p.lon - origin.lon) * WAYS_METERS_PER_DEGREE * waysShrink(origin.lat)).toFloat(), ((origin.lat - p.lat) * WAYS_METERS_PER_DEGREE).toFloat())

/** From the middle of an area to its corner, in metres. */
internal val WaysArea.reachM: Double
    get() = hypot((north - south) * WAYS_METERS_PER_DEGREE, (east - west) * WAYS_METERS_PER_DEGREE * waysShrink(middle.lat)) / 2

/** Further out the streets would only be a grey haze, and slow to read. */
private const val GROUND_REACH_MAX = 6_000.0
private val GROUND_STEPS = listOf(1_000.0, 2_000.0, 3_500.0, GROUND_REACH_MAX)

/**
 * The streets around [middle] as far as [reachM]; null until they were read and where the drawing shows too much for them. Read again
 * only once the middle has moved by about half a kilometre or a wider stretch is shown, so that a run does not read them at every step.
 */
@Composable
internal fun rememberGround(middle: LatLng?, reachM: Double): WaysGround? {
    val context = LocalContext.current
    var ground by remember { mutableStateOf<WaysGround?>(null) }
    val reach = GROUND_STEPS.firstOrNull { reachM <= it }
    val lat = middle?.let { (it.lat / GROUND_GRID).roundToInt() * GROUND_GRID }
    val lon = middle?.let { (it.lon / GROUND_GRID).roundToInt() * GROUND_GRID }
    LaunchedEffect(lat, lon, reach) {
        if (lat == null || lon == null || reach == null) return@LaunchedEffect
        // While the fingers still move, the last one asks.
        delay(250)
        val got = CoreWayPlan.ground(context, lat, lon, reach + 600).json ?: return@LaunchedEffect
        ground = withContext(Dispatchers.Default) { WaysGround.of(got) }
    }
    return ground.takeIf { reach != null }
}

/** From the middle of a phone's screen to its corner, about. */
internal const val WAYS_SCREEN_DP = 400.0

private const val GROUND_GRID = 0.005

/** The streets under the ways: broad and pale, the paths thin. [at] is where the ground's origin lies on the drawing. */
internal fun DrawScope.drawGround(ground: WaysGround, perMeter: Double, at: Offset, ink: Color) {
    if (ground.isEmpty || perMeter <= 0) return
    // As broad as a street is, but never a hair and never a band.
    val road = (7 * perMeter).toFloat().coerceIn(1.5.dp.toPx(), 9.dp.toPx())
    val path = (2.5 * perMeter).toFloat().coerceIn(1.dp.toPx(), 2.5.dp.toPx())
    withTransform({
        translate(at.x, at.y)
        scale(perMeter.toFloat(), perMeter.toFloat(), Offset.Zero)
    }) {
        drawPath(ground.ways, ink.copy(alpha = 0.32f), style = Stroke((path / perMeter).toFloat(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        drawPath(ground.roads, ink.copy(alpha = 0.24f), style = Stroke((road / perMeter).toFloat(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** Where the wearer stands. */
internal fun DrawScope.drawHere(at: Offset, tint: Color, around: Color) {
    drawCircle(around, 9.dp.toPx(), at)
    drawCircle(tint, 6.dp.toPx(), at)
}

/** Where a route starts: a ring, so that it is not taken for the wearer. */
internal fun DrawScope.drawStart(at: Offset, tint: Color, around: Color) {
    drawCircle(around, 7.dp.toPx(), at)
    drawCircle(tint, 5.5.dp.toPx(), at, style = Stroke(3.dp.toPx()))
}

/** North, how long a stretch is and whose map data it is, in the corners of a drawing. */
internal class WaysMarks(private val measurer: TextMeasurer, private val style: TextStyle, private val paper: Color, private val north: String, private val units: UnitSystem) {
    fun draw(scope: DrawScope, perMeter: Double, credit: String?) = with(scope) {
        if (perMeter <= 0) return@with
        val ink = style.color
        val edge = 12.dp.toPx()
        val letter = measurer.measure(north, style)
        val length = ScaleLength.fitting(96.dp.toPx() / perMeter, units)
        val label = length?.let { measurer.measure(it.text(units), style) }
        val bar = length?.let { (it.meters * perMeter).toFloat() } ?: 0f
        val gap = 6.dp.toPx()
        val arrow = 8.dp.toPx()
        val high = maxOf(letter.size.height + arrow, (label?.size?.height ?: 0) + gap)
        val left = edge + maxOf(letter.size.width.toFloat(), arrow)
        // The paper of the drawing behind it, so that it stays readable over streets and ways.
        drawRoundRect(paper.copy(alpha = 0.8f), Offset(edge - gap, edge - gap),
                      Size(left - edge + 2 * gap + (if (label == null) 0f else 2 * gap + maxOf(bar, label.size.width.toFloat())), high + 2 * gap),
                      CornerRadius(gap, gap))
        val middle = (edge + left) / 2
        drawPath(Path().apply { moveTo(middle, edge); lineTo(middle + arrow / 2, edge + arrow); lineTo(middle - arrow / 2, edge + arrow); close() }, ink)
        drawText(letter, topLeft = Offset(middle - letter.size.width / 2f, edge + arrow))
        if (label != null) {
            val from = left + 2 * gap
            val y = edge + high - 1.dp.toPx()
            val tick = 4.dp.toPx()
            val line = 1.5.dp.toPx()
            drawText(label, topLeft = Offset(from, y - tick - label.size.height))
            drawLine(ink, Offset(from, y), Offset(from + bar, y), line)
            drawLine(ink, Offset(from, y - tick), Offset(from, y), line)
            drawLine(ink, Offset(from + bar, y - tick), Offset(from + bar, y), line)
        }
        if (credit != null) {
            val text = measurer.measure(credit, style)
            val top = size.height - text.size.height - gap
            drawRoundRect(paper.copy(alpha = 0.8f), Offset(gap, top - gap / 2), Size(text.size.width + 2 * gap, text.size.height + gap),
                          CornerRadius(gap, gap))
            drawText(text, topLeft = Offset(2 * gap, top))
        }
    }
}

@Composable
internal fun rememberWaysMarks(): WaysMarks {
    val context: Context = LocalContext.current
    val measurer = rememberTextMeasurer()
    val style = Forge.type.caption.copy(color = Forge.colors.textSecondary)
    val paper = Forge.colors.inset
    val units = UnitPrefs.distanceSystem(context)
    val north = StudioText.t("N")
    return remember(measurer, style, paper, units, north) { WaysMarks(measurer, style, paper, north, units) }
}

/** A round length for the scale, in the unit it is written in: metres or kilometres, yards or miles. */
internal class ScaleLength private constructor(val meters: Double, private val amount: Double, private val isSmall: Boolean) {
    fun text(units: UnitSystem): String =
        if (isSmall) UnitFormatter.distanceFromMeters(meters, units) else NumberFormat.getInstance().format(amount) + " " + UnitFormatter.distanceUnit(units)

    companion object {
        private const val YARD = 0.9144
        private const val MILE = 1_609.344

        /** The longest of 1, 2 or 5 times a power of ten that is not longer than [meters]; null below five of the small unit. */
        fun fitting(meters: Double, units: UnitSystem): ScaleLength? {
            val small = if (units == UnitSystem.IMPERIAL) YARD else 1.0
            val large = if (units == UnitSystem.IMPERIAL) MILE else 1_000.0
            val isSmall = meters < (if (units == UnitSystem.IMPERIAL) MILE / 10 else 1_000.0)
            val unit = if (isSmall) small else large
            val most = meters / unit
            if (!most.isFinite() || isSmall && most < 5) return null
            // A little over, so that a tenth of a mile is not lost to the last digit.
            val power = 10.0.pow(floor(log10(most * 1.000001)))
            val amount = listOf(5, 2, 1).first { it * power <= most * 1.000001 } * power
            return ScaleLength(amount * unit, amount, isSmall)
        }
    }
}
