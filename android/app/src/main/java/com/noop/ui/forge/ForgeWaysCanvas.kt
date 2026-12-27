package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreStudio.objects
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.PI
import kotlin.math.cos

/** A line of the map of all ways. [level]: once, twice, four times, eight times and more. */
internal class WaysLine(val points: List<LatLng>, val level: Int) {
    companion object {
        /** Of `ways.map`, the often used last, over the others. */
        fun of(map: JSONObject): List<WaysLine> = map.optJSONArray("lines").objects()
            .mapNotNull { l -> runCatching { RouteMath.decode(l.optString("polyline")) }.getOrNull()?.takeIf { it.size > 1 }?.let { WaysLine(it, l.optInt("level")) } }.sortedBy { it.level }
    }
}

/** How strong a line is, by how often the way was used. Width and depth together, so that it does not hang on the colour alone. */
internal object WaysLevel {
    fun opacity(level: Int): Float = minOf(1f, 0.5f + 0.17f * level)
    fun width(level: Int): Float = minOf(5f, 2f + 0.75f * level)
}

/** South, west, north, east. */
internal data class WaysArea(val south: Double, val west: Double, val north: Double, val east: Double) {
    val middle get() = LatLng((south + north) / 2, (west + east) / 2)

    companion object {
        fun of(json: JSONArray?): WaysArea? = json?.takeIf { it.length() == 4 }?.let { WaysArea(it.optDouble(0), it.optDouble(1), it.optDouble(2), it.optDouble(3)) }
        fun of(lines: List<List<LatLng>>): WaysArea? {
            val all = lines.flatten().ifEmpty { return null }
            return WaysArea(all.minOf { it.lat }, all.minOf { it.lon }, all.maxOf { it.lat }, all.maxOf { it.lon })
        }
        /** [meters] to every side of [middle]. */
        fun around(middle: LatLng, meters: Double): WaysArea {
            val up = meters / METERS_PER_DEGREE
            val side = up / shrink(middle.lat)
            return WaysArea(middle.lat - up, middle.lon - side, middle.lat + up, middle.lon + side)
        }
    }
}

private const val METERS_PER_DEGREE = 111_320.0
private fun shrink(lat: Double) = cos(lat * PI / 180).coerceAtLeast(0.01)

/** What lies in the middle and how large it is drawn (pixels for one metre). */
private data class WaysCamera(val middle: LatLng, val perMeter: Double) {
    companion object {
        fun on(area: WaysArea, size: IntSize, margin: Float): WaysCamera {
            // Never closer than a hundred metres, so that a short way is not blown up to a zigzag.
            val wide = ((area.east - area.west) * METERS_PER_DEGREE * shrink(area.middle.lat)).coerceAtLeast(100.0)
            val high = ((area.north - area.south) * METERS_PER_DEGREE).coerceAtLeast(100.0)
            return WaysCamera(area.middle, minOf((size.width - 2 * margin).coerceAtLeast(1f) / wide, (size.height - 2 * margin).coerceAtLeast(1f) / high))
        }
    }
}

/**
 * Many ways at once as lines. The iPhone lays them on its map; this app has none and stays offline, so they lie on the card's plain
 * ground, as every way does here. With [moves] one finger moves it, two fingers and a double tap bring it closer. It starts on [area]
 * and goes there again when that changes.
 *
 * [onZoom] is told how many metres one dp covers, [onMiddle] what lies in the middle, both once the fingers have moved it.
 * [circleM] draws a circle of that radius in the middle, which stands still while the ways move under it.
 *
 * Analysis migration required: no. Presentation only.
 */
@Composable
internal fun WaysCanvas(lines: List<WaysLine>, area: WaysArea?, spoken: String, modifier: Modifier = Modifier, moves: Boolean = false, quiet: Boolean = false,
                        circleM: Double? = null, onZoom: ((Double) -> Unit)? = null, onMiddle: ((LatLng) -> Unit)? = null) {
    var size by remember { mutableStateOf(IntSize.Zero) }
    /** Null until the fingers moved it: then it lies on [area]. */
    var moved by remember(area) { mutableStateOf<WaysCamera?>(null) }
    val tint = if (quiet) Forge.colors.textSecondary else Forge.colors.trainingAccent
    val around = Forge.colors.accent
    val zoomed by rememberUpdatedState(onZoom)
    val middle by rememberUpdatedState(onMiddle)
    val density = androidx.compose.ui.platform.LocalDensity.current
    val margin = with(density) { 24.dp.toPx() }
    fun camera(): WaysCamera? = moved ?: area?.takeIf { size.width > 0 }?.let { WaysCamera.on(it, size, margin) }
    fun zoom(by: Float, at: Offset, pan: Offset = Offset.Zero) {
        val old = camera() ?: return
        val next = (old.perMeter * by).coerceIn(size.width / 6_000_000.0, density.density * 4.0)
        // What lay under the fingers stays under them.
        val dx = (at.x - size.width / 2.0) * (1 / old.perMeter - 1 / next) - pan.x / next
        val dy = (at.y - size.height / 2.0) * (1 / old.perMeter - 1 / next) - pan.y / next
        moved = WaysCamera(LatLng((old.middle.lat - dy / METERS_PER_DEGREE).coerceIn(-85.0, 85.0), old.middle.lon + dx / (METERS_PER_DEGREE * shrink(old.middle.lat))), next)
    }
    if (moves) LaunchedEffect(area) {
        snapshotFlow { moved }.collect { it?.let { camera -> zoomed?.invoke(density.density / camera.perMeter); middle?.invoke(camera.middle) } }
    }
    Spacer(modifier.clipToBounds().onSizeChanged { size = it }
        .then(if (!moves) Modifier else Modifier
            .pointerInput(area) { detectTransformGestures { at, pan, by, _ -> zoom(by, at, pan) } }
            .pointerInput(area) { detectTapGestures(onDoubleTap = { zoom(2f, it) }) })
        .clearAndSetSemantics { contentDescription = spoken }
        .drawWithCache {
            // Once for these lines: metres from their middle, moved and scaled while drawing.
            val origin = WaysArea.of(lines.map { it.points })?.middle ?: area?.middle
            val paths = if (origin == null) emptyList() else lines.groupBy { it.level }.toSortedMap().map { (level, group) ->
                level to Path().apply {
                    group.forEach { line -> line.points.forEachIndexed { i, p ->
                        val x = ((p.lon - origin.lon) * METERS_PER_DEGREE * shrink(origin.lat)).toFloat(); val y = ((origin.lat - p.lat) * METERS_PER_DEGREE).toFloat()
                        if (i == 0) moveTo(x, y) else lineTo(x, y)
                    } }
                }
            }
            onDrawBehind {
                val now = camera() ?: return@onDrawBehind
                if (origin != null) withTransform({
                    translate(this.size.width / 2 + ((origin.lon - now.middle.lon) * METERS_PER_DEGREE * shrink(origin.lat) * now.perMeter).toFloat(),
                              this.size.height / 2 + ((now.middle.lat - origin.lat) * METERS_PER_DEGREE * now.perMeter).toFloat())
                    scale(now.perMeter.toFloat(), now.perMeter.toFloat(), Offset.Zero)
                }) {
                    paths.forEach { (level, path) ->
                        drawPath(path, tint.copy(alpha = WaysLevel.opacity(level)),
                                 style = Stroke((WaysLevel.width(level).dp.toPx() / now.perMeter).toFloat(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                    }
                }
                if (circleM != null) {
                    val radius = (circleM * now.perMeter).toFloat()
                    drawCircle(around.copy(alpha = 0.14f), radius)
                    drawCircle(around, radius, style = Stroke(2.dp.toPx()))
                    drawCircle(around, 4.dp.toPx())
                }
            }
        })
}

/** A way as a small drawing. Ways have no names, so its outline is what a person knows it by. */
@Composable
internal fun WayShape(line: List<LatLng>, modifier: Modifier = Modifier) {
    val tint = Forge.colors.trainingAccent
    Canvas(modifier.clearAndSetSemantics {}) {
        val area = WaysArea.of(listOf(line)) ?: return@Canvas
        val camera = WaysCamera.on(area, IntSize(size.width.toInt(), size.height.toInt()), 4.dp.toPx())
        val path = Path()
        line.forEachIndexed { i, p ->
            val x = (size.width / 2 + (p.lon - camera.middle.lon) * METERS_PER_DEGREE * shrink(camera.middle.lat) * camera.perMeter).toFloat()
            val y = (size.height / 2 + (camera.middle.lat - p.lat) * METERS_PER_DEGREE * camera.perMeter).toFloat()
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        drawPath(path, tint, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}
