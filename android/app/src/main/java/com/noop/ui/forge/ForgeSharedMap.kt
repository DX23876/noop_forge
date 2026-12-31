package com.noop.ui.forge

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.OpenInFull
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.StudioText
import kotlin.math.PI
import kotlin.math.cos

/** A way of a [ForgeWayMap]. Parts that belong together but were not walked through (a pause) are lines of their own. */
internal class ForgeWay(val lines: List<List<LatLng>>, /** The one the page is about; the others are drawn thin. */ val strong: Boolean = true, val tint: Color? = null)

/** A place with its radius. */
internal class ForgeAround(val center: LatLng, val meters: Double)

/**
 * Ways as lines: one, many, one to follow, a circle around a place. The iPhone lays them on its own map; this app has none and
 * stays offline, so they lie on a plain card, as the workout's way does. Only draws what it is given; what may be shown to
 * others is decided before (`CoreWays.shareLine`). [spoken] is what TalkBack says in place of the picture, [credit] stands under
 * every way that comes from a loaded region. The streets of a loaded region lie under it, with north and the scale in the corner. With
 * [onLarge] a tap opens it large.
 *
 * Analysis migration required: no. Presentation only.
 */
@Composable
internal fun ForgeWayMap(ways: List<ForgeWay>, spoken: String, circle: ForgeAround? = null, height: Dp = 260.dp, credit: String? = null, onLarge: (() -> Unit)? = null) {
    val line = Forge.colors.trainingAccent
    val around = Forge.colors.accent
    val street = Forge.colors.textSecondary
    val marks = rememberWaysMarks()
    val area = WaysArea.of(ways.flatMap { it.lines }) ?: circle?.let { WaysArea.around(it.center, it.meters) }
    val ground = rememberGround(area?.middle, area?.reachM ?: 0.0)
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Box(if (onLarge == null) Modifier else Modifier.clickable(role = Role.Button, onClickLabel = StudioText.t("Opens the map large"), onClick = onLarge)) {
        Canvas(Modifier.fillMaxWidth().height(height).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Forge.colors.inset)
                   .clearAndSetSemantics { contentDescription = spoken }
                   .drawWithCache {
                       val place = Fit.of(ways.flatMap { it.lines.flatten() }, circle, size.width, size.height, 20.dp.toPx())
                       val paths = if (place == null) emptyList() else ways.map { way ->
                           way to Path().apply {
                               way.lines.filter { it.size > 1 }.forEach { part ->
                                   part.forEachIndexed { i, p -> place.at(p).let { if (i == 0) moveTo(it.x, it.y) else lineTo(it.x, it.y) } }
                               }
                           }
                       }
                       val thick = Stroke(4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
                       val thin = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
                       onDrawBehind {
                           if (place != null) ground?.let { g -> g.origin?.let { drawGround(g, place.perMeter, place.at(it), street) } }
                           // The page's own way last, over the others.
                           paths.sortedBy { it.first.strong }.forEach { (way, path) ->
                               drawPath(path, (way.tint ?: line).copy(alpha = if (way.strong) 1f else 0.5f), style = if (way.strong) thick else thin)
                           }
                           if (circle != null && place != null) {
                               val radius = (circle.meters * place.perMeter).toFloat()
                               drawCircle(around.copy(alpha = 0.14f), radius, place.at(circle.center))
                               drawCircle(around, radius, place.at(circle.center), style = thin)
                           }
                           // The credit stands under the drawing here.
                           if (place != null) marks.draw(this, place.perMeter, null)
                       }
                   }) {}
        if (onLarge != null) Icon(Icons.Rounded.OpenInFull, contentDescription = null, tint = Forge.colors.text,
                                  modifier = Modifier.align(Alignment.TopEnd).padding(8.dp).background(Forge.colors.surface, CircleShape).padding(8.dp).size(16.dp))
        }
        (credit ?: ground?.credit)?.let { Text(it, style = Forge.type.caption, color = Forge.colors.textSecondary) }
    }
}

/** Where a point of the earth lands on the card: the same scale both ways, everything inside, in the middle. */
private class Fit(private val west: Double, private val north: Double, private val shrink: Double, val perMeter: Double, private val left: Double, private val top: Double) {
    fun at(p: LatLng) = Offset((left + (p.lon - west) * shrink * perMeter).toFloat(), (top + (north - p.lat) * METERS_PER_DEGREE * perMeter).toFloat())

    companion object {
        private const val METERS_PER_DEGREE = 111_320.0

        fun of(points: List<LatLng>, circle: ForgeAround?, width: Float, height: Float, margin: Float): Fit? {
            val edges = points + (circle?.let { c ->
                val up = c.meters / METERS_PER_DEGREE
                val side = up / cos(c.center.lat * PI / 180).coerceAtLeast(0.01)
                listOf(LatLng(c.center.lat + up, c.center.lon - side), LatLng(c.center.lat - up, c.center.lon + side))
            } ?: emptyList())
            if (edges.isEmpty()) return null
            val north = edges.maxOf { it.lat }; val south = edges.minOf { it.lat }
            val west = edges.minOf { it.lon }; val east = edges.maxOf { it.lon }
            val shrink = METERS_PER_DEGREE * cos((north + south) / 2 * PI / 180)
            // Never closer than a hundred metres, so that a short way is not blown up to a zigzag.
            val wide = ((east - west) * shrink).coerceAtLeast(100.0); val high = ((north - south) * METERS_PER_DEGREE).coerceAtLeast(100.0)
            val scale = minOf((width - 2 * margin) / wide, (height - 2 * margin) / high)
            return Fit(west, north, shrink, scale, (width - (east - west) * shrink * scale) / 2, (height - (north - south) * METERS_PER_DEGREE * scale) / 2)
        }
    }
}
