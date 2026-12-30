package com.noop.ui.forge

import android.content.Context
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.core.CoreRead
import com.noop.core.SwiftCore
import com.noop.ui.rememberPoseStill
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** What a tab tells the theme's place behind it, and how far it has scrolled over it (iOS `ForgePlaceState`). */
@Stable
internal class ForgePlaceState(val tab: ForgeTab) {
    /** How dark the place lies under the words, 0 at rest to 1 once they stand over the mountains. */
    var dim by mutableFloatStateOf(0f)
    /** The moment the sky shows, in seconds; null for now. Sleep shows the night it speaks about. */
    var at by mutableStateOf<Long?>(null)
    /** The share of the week's planned sessions that are done; null without a plan. */
    var way by mutableStateOf<Float?>(null)
}

/** The tab's place, for the page that stands on it; null where no page leaves it room. */
internal val LocalForgePlace = staticCompositionLocalOf<ForgePlaceState?> { null }

/** The moment a scene shows instead of now. */
internal val LocalThemeSceneAt = staticCompositionLocalOf<Long?> { null }

/** Whether the page draws on the place's water (iOS `ThemeScenePage.quietWater`); a photographed place lies darker for it. */
internal val LocalThemeQuietWater = staticCompositionLocalOf { false }

internal object ForgePlace {
    /** Whether the active theme stands on a place; the wearer's own photo wins. */
    val isActive: Boolean get() = ThemeBackdropKind.active is ThemeBackdropKind.Scene && !com.noop.ui.BackgroundImageStore.isActive

    /** How dark the place gets under the words. */
    const val DARKEST = 0.74f

    /** The width the place is painted for. */
    const val WIDTH = 440f

    /** How far a tab raises the picture, so its shore lies under the page's first words. */
    fun lift(tab: ForgeTab): Dp = when (tab) {
        ForgeTab.Sleep -> 30.dp
        ForgeTab.Nutrition -> 60.dp
        ForgeTab.Health -> 100.dp
        else -> 0.dp
    }

    /** Where the lake meets the far shore, from the top of the unraised picture. */
    fun shore(screenWidth: Float): Float = 450f * maxOf(1f, screenWidth / WIDTH)

    /** How dark it lies while the foot of the page's free room stands at [foot] and the shore at [shore] (iOS the same). */
    fun dim(foot: Float, shore: Float): Float = Math.round(((shore - 24 - foot) / 130).coerceIn(0f, 1f) * 25) / 25f

    /** The place's trail up the mountain in the picture's own points, laid by the core. */
    fun way(context: Context, place: String): List<Offset> = runCatching {
        val marks = JSONObject(context.assets.open("$place/place.json").use { it.readBytes().decodeToString() }).getJSONArray("way")
        val points = JSONObject(SwiftCore.call("tarn.trail", JSONObject().put("marks", marks).toString())).getJSONArray("points")
        (0 until points.length()).map { i -> points.getJSONArray(i).let { Offset(it.getDouble(0).toFloat(), it.getDouble(1).toFloat()) } }
    }.getOrDefault(emptyList())
}

/** The free room a page leaves the place under its first words. Nothing under a theme without one. */
@Composable
internal fun ForgePlaceRoom(height: Dp) {
    val state = LocalForgePlace.current ?: return
    if (!ForgePlace.isActive) return
    val density = LocalDensity.current
    val shore = ForgePlace.shore(LocalConfiguration.current.screenWidthDp.toFloat()) - ForgePlace.lift(state.tab).value
    Spacer(Modifier.fillMaxWidth().height(height).onGloballyPositioned {
        val foot = with(density) { (it.positionInWindow().y + it.size.height).toDp().value }
        val dim = ForgePlace.dim(foot, shore)
        if (dim != state.dim) state.dim = dim
    })
}

/** A view of a tab that leaves the place no room (a list, a chart page): it lies dark while that view shows. */
@Composable
internal fun ForgePlaceDark() {
    val state = LocalForgePlace.current ?: return
    LaunchedEffect(state) { state.dim = 1f }
}

/** The place behind a page: raised for its tab and darker as the words come over it; dark for a page without [state]. */
@Composable
internal fun BoxScope.ForgePlaceBackdrop(state: ForgePlaceState?) {
    val canvas = Forge.colors.canvas
    val lift = state?.let { ForgePlace.lift(it.tab) } ?: 0.dp
    Box(Modifier.matchParentSize()) {
        // Today keeps the place clear; every other tab has words and figures down over its lights and water.
        val quiet = state != null && state.tab != ForgeTab.Today
        CompositionLocalProvider(LocalThemeSceneAt provides state?.at, LocalThemeQuietWater provides quiet) {
            // Under the words, and behind a page without a view of it, it lies too dark for its water to be seen running.
            val covered by remember(state) { derivedStateOf { state == null || state.dim >= 1f } }
            ThemeBackdrop(Modifier.fillMaxSize().graphicsLayer { translationY = -lift.toPx() }, scrolling = covered)
        }
        val kind = ThemeBackdropKind.active
        val way = state?.way
        if (way != null && kind is ThemeBackdropKind.Scene) {
            TarnWay(kind.id, way, Modifier.fillMaxSize().graphicsLayer { translationY = -lift.toPx(); alpha = 1 - state.dim })
        }
        Box(Modifier.matchParentSize().drawBehind { drawRect(canvas, alpha = (state?.dim ?: 1f) * ForgePlace.DARKEST) })
    }
}

/**
 * The way up the mountain (iOS `TarnWay`): its foot is the first planned session of the week, the summit the last one,
 * the light stands at the [share] that is done. The page says the same in words, so this is a picture only.
 */
@Composable
private fun TarnWay(place: String, share: Float, modifier: Modifier) {
    val context = LocalContext.current
    val points by produceState(emptyList<Offset>(), place) { value = withContext(Dispatchers.Default) { ForgePlace.way(context, place) } }
    val still = rememberPoseStill()
    val here = remember { Animatable(0f) }
    LaunchedEffect(share, still) { if (still) here.snapTo(share) else here.animateTo(share, tween(1600, delayMillis = 400)) }
    val shade = Forge.colors.canvas.copy(alpha = 0.5f)
    val light = Forge.colors.text
    Canvas(modifier) {
        val last = points.size - 1
        if (last <= 2) return@Canvas
        // The picture is centred at its own size and grows only on a wider screen.
        val unit = maxOf(density, size.width / ForgePlace.WIDTH)
        val left = (size.width - ForgePlace.WIDTH * unit) / 2
        fun on(p: Offset) = Offset(left + p.x * unit, p.y * unit)
        fun at(f: Float): Offset {
            val i = f.toInt().coerceIn(0, last - 1)
            return points[i] + (points[i + 1] - points[i]) * (f - i)
        }
        val done = here.value.coerceIn(0f, 1f) * last
        for (lit in listOf(false, true)) for (i in 0 until last) {
            val width = 2.6f - 1.2f * i / last
            if (i < done) drawLine(if (lit) light else shade, on(points[i]), on(at(minOf(i + 1f, done))),
                                   (if (lit) width else width + 1.8f) * unit, StrokeCap.Round)
            else if (i % 2 == 0) drawCircle(if (lit) light.copy(alpha = 0.9f) else shade, (width / 2 + if (lit) 0f else 0.8f) * unit, on(points[i]))
        }
        val p = on(at(done))
        drawCircle(shade, 5.4f * unit, p)
        drawCircle(light, 4.3f * unit, p)
    }
}

/**
 * The night hangs in the lake (iOS `ForgeNightLake`): awake is the surface, deep sleep the bottom. Dragging along it names
 * the hour and the stage there. [runs] are the core's smoothed runs, the ones the band and the lanes draw.
 */
@Composable
internal fun ForgeNightLake(runs: List<CoreRead.Night.Stage>, origin: Long, minutes: Map<String, Double>, clock: (Long) -> String,
                            spoken: String) {
    if (runs.isEmpty()) return
    val colors = Forge.colors
    val order = listOf("wake", "rem", "light", "deep")
    val depth = mapOf("wake" to 34f, "rem" to 80f, "light" to 128f, "deep" to 180f)
    val hue = mapOf("wake" to colors.sleepAwake, "rem" to colors.sleepRem, "light" to colors.sleepLight, "deep" to colors.sleepDeep)
    val names = order.associateWith { stageLabel(it) }
    val lengths = order.associateWith { durationWords(minutes[it] ?: 0.0) }
    val end = runs.maxOf { it.end }
    val span = maxOf(1L, end - origin).toFloat()
    var touch by remember(origin) { mutableStateOf<Float?>(null) }
    val still = rememberPoseStill()
    val shown = remember(origin) { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(origin) { shown.animateTo(1f, tween(1500, delayMillis = 300)) }
    val height = 190.dp
    val side = 66.dp
    Column(Modifier.fillMaxWidth().clearAndSetSemantics {
               contentDescription = spoken
               stateDescription = order.joinToString(", ") { "${names[it]} ${lengths[it]}" }
           }, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.fillMaxWidth().height(height)) {
            Canvas(Modifier.fillMaxSize().padding(end = side).pointerInput(origin) {
                detectHorizontalDragGestures(onDragEnd = { touch = null }, onDragCancel = { touch = null }) { change, _ ->
                    touch = (change.position.x / size.width).coerceIn(0f, 1f)
                }
            }) {
                val dash = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(2.dp.toPx(), 4.dp.toPx()))
                for (s in order) {
                    val y = depth.getValue(s).dp.toPx()
                    drawLine(colors.text.copy(alpha = 0.16f), Offset(0f, y), Offset(size.width, y), 0.75.dp.toPx(), pathEffect = dash)
                }
                val top = 20.dp.toPx()
                fun x(ts: Long) = (ts - origin) / span * size.width
                fun y(stage: String) = top + ((depth[stage] ?: 34f).dp.toPx() - top) * shown.value
                val line = Path()
                line.moveTo(x(runs.first().start), y(runs.first().stage))
                runs.zipWithNext { a, b ->
                    val k = minOf(1.8.dp.toPx(), (x(a.end) - x(a.start)) / 2, (x(b.end) - x(b.start)) / 2).coerceAtLeast(0f)
                    val m = x(b.start)
                    line.lineTo(m - k, y(a.stage))
                    line.cubicTo(m + k * 0.2f, y(a.stage), m - k * 0.2f, y(b.stage), m + k, y(b.stage))
                }
                line.lineTo(x(runs.last().end), y(runs.last().stage))
                val stops = order.map { depth.getValue(it) / 190f to hue.getValue(it) }.toTypedArray()
                val water = Path().apply {
                    addPath(line)
                    lineTo(x(runs.last().end), top); lineTo(x(runs.first().start), top); close()
                }
                drawPath(water, Brush.verticalGradient(*order.map {
                    val at = depth.getValue(it) / 190f
                    at to hue.getValue(it).copy(alpha = 0.42f * ((at - 0.25f) / 0.75f).coerceIn(0f, 1f))
                }.toTypedArray()))
                drawPath(line, Brush.verticalGradient(*stops), style = Stroke(2.25.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                touch?.let { at ->
                    val stage = runs.lastOrNull { it.start <= origin + (at * span).toLong() }?.stage ?: "wake"
                    drawLine(colors.text.copy(alpha = 0.7f), Offset(at * size.width, 18.dp.toPx()), Offset(at * size.width, size.height), 1.dp.toPx())
                    drawCircle(colors.text, 4.5.dp.toPx(), Offset(at * size.width, (depth[stage] ?: 34f).dp.toPx()))
                }
            }
            for (s in order) Column(Modifier.align(androidx.compose.ui.Alignment.TopEnd).width(side - 8.dp)
                                        .offset(y = (depth.getValue(s) - 16).dp)) {
                Text(names.getValue(s), style = Forge.type.caption, color = colors.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(lengths.getValue(s), style = Forge.type.caption, color = colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            touch?.let { at ->
                val ts = origin + (at * span).toLong()
                val stage = runs.lastOrNull { it.start <= ts }?.stage ?: "wake"
                Text(listOfNotNull(clock(ts), names[stage]).joinToString("  "), style = Forge.type.subhead, color = colors.text)
            }
        }
        Row(Modifier.fillMaxWidth().padding(end = side), horizontalArrangement = Arrangement.SpaceBetween) {
            for (ts in listOf(origin, end)) Text(clock(ts), style = Forge.type.caption.copy(fontFeatureSettings = "tnum"), color = colors.textSecondary)
        }
    }
}
