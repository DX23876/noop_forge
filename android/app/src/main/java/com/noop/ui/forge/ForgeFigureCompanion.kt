package com.noop.ui.forge

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.core.CoreStudio.str
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray

/** One picture of a gesture and how the body stands in it, as the core said it (`Figure.Step`). */
internal class FigureStep(val picture: String, val ms: Int, val lift: Float, val lean: Float)

/**
 * A gesture: the clip of its name, which begins and ends in the picture [stand], or a few pictures one after another and the one it stays
 * in. One that is [painted] has no clip, and nobody walks off out of it (`Figure.Scene`).
 */
internal class FigureScene(val gesture: String, val steps: List<FigureStep>, val end: String, val stand: String? = null, val painted: Boolean = false) {
    /** The picture it stands in before and after, where its clip is played ([moving]) and where it is not. */
    fun rests(moving: Boolean): String = if (moving) stand ?: end else end

    companion object {
        fun list(a: JSONArray?): List<FigureScene> = a.jsonItems().mapNotNull { s ->
            val steps = s.optJSONArray("steps").jsonItems().map {
                FigureStep(it.str("picture").orEmpty(), it.optInt("ms"), it.optDouble("lift", 0.0).toFloat(), it.optDouble("lean", 0.0).toFloat())
            }
            FigureScene(s.str("gesture") ?: return@mapNotNull null, steps, s.str("end") ?: return@mapNotNull null, s.str("stand"), s.optBoolean("painted"))
        }
    }
}

/** One time a gesture is played. Once [over] it is not played again, also when its page comes back. */
internal class FigureTurn(val scene: FigureScene) { var over = false }

/** The clip of a gesture, null where nothing may move or there is none. */
internal fun FigureClips?.gesture(scene: FigureScene, moves: Boolean): FigureWay? =
    this?.takeIf { moves && it.has(listOf(scene.gesture)) }?.let { FigureWay(it, it.clips(listOf(scene.gesture)), arrives = false) }

/** Whether any of it is to be seen: what scrolls away or lies in a closed page does not move. */
internal fun Modifier.onFigureScreen(seen: (Boolean) -> Unit): Modifier =
    onGloballyPositioned { c -> seen(c.boundsInWindow().let { it.width > 0 && it.height > 0 }) }

/**
 * The figure at the lower edge of its box, [tall] from the soles to the hair; raised hands and props reach over it. It plays [turn] once
 * and stands in [rest] before and after. Without [moves] it only changes its picture. A gesture [clips] have is a video, any other a few
 * pictures with a small movement (iOS `FigureStage`).
 */
@Composable
internal fun FigureStage(rest: String, turn: FigureTurn?, moves: Boolean, tall: Dp, clips: FigureClips?, seen: () -> Float = { 1f }) {
    val scale = tall / FIGURE_HEIGHT
    var picture by remember { mutableStateOf(rest) }
    var fade by remember { mutableIntStateOf(250) }
    val lift = remember { Animatable(0f) }
    val lean = remember { Animatable(0f) }
    var run by remember { mutableStateOf<FigureWay?>(null) }
    // The clip's first picture is there and the still gives way to it.
    var covered by remember { mutableStateOf(false) }
    LaunchedEffect(rest, turn, moves) {
        run = null
        covered = false
        if (turn != null && !turn.over) {
            turn.over = true
            val clip = clips.gesture(turn.scene, moves)
            if (clip != null) run = clip
            else if (moves) turn.scene.steps.forEach { step ->
                fade = (step.ms * 0.4f).toInt().coerceAtMost(300)
                picture = step.picture
                val way = tween<Float>((step.ms * 0.8f).toInt().coerceIn(1, 500))
                launch { lift.animateTo(step.lift, way) }
                launch { lean.animateTo(step.lean, way) }
                delay(step.ms.toLong())
            }
        }
        lift.snapTo(0f)
        lean.snapTo(0f)
        fade = 250
        picture = rest
    }
    // Room for every picture, or raised hands would be cut while one fades into the next.
    Box(Modifier.fillMaxSize().wrapContentSize(Alignment.BottomCenter, unbounded = true).size(tall, tall * 1.2f).graphicsLayer {
            alpha = if (covered) 0f else seen()
            transformOrigin = TransformOrigin(0.5f, 1f)
            rotationZ = lean.value
            translationY = -lift.value * scale * density
        }) {
        Crossfade(picture, Modifier.fillMaxSize(), tween(fade), label = "picture") { name ->
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                val still = painterResource(TodayFigure.picture(name))
                // The pictures are three pixels a point for a figure 164 points high, whatever the phone's own density.
                Image(still, contentDescription = null, contentScale = ContentScale.FillBounds,
                      modifier = Modifier.size((still.intrinsicSize.width / 3 * scale).dp, (still.intrinsicSize.height / 3 * scale).dp))
            }
        }
    }
    run?.let { r ->
        key(r) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
                FigurePlayer(r, tall, onFirst = { if (run === r) covered = true }) { if (run === r) { covered = false; run = null } }
            }
        }
    }
}

/**
 * The figure at a place other than Today's message ([spot], the core's `Figure.Spot`): small, in the room its page leaves it. Nobody was
 * chosen, or the letters are at their largest: nothing stands there and no room is kept. It plays once when it is first seen and again
 * after a tap, and says nothing to a screen reader (iOS `FigureCompanion`).
 *
 * Analysis migration required: no.
 */
@Composable
internal fun FigureCompanion(spot: String, modifier: Modifier = Modifier, tall: Dp = 112.dp) {
    if (!pageReady("figure") || LocalDensity.current.fontScale >= 1.5f) return
    val context = LocalContext.current
    LaunchedEffect(spot) { TodayFigure.readSpots(context, again = spot == "workout" || spot == "medal") }
    val person = TodayFigure.person ?: return
    val first = TodayFigure.spots[spot]?.firstOrNull() ?: return
    val scope = rememberCoroutineScope()
    val still = com.noop.ui.rememberPoseStill()
    var onScreen by remember { mutableStateOf(false) }
    var turn by remember(person) { mutableStateOf<FigureTurn?>(null) }
    val clips = TodayFigure.clips
    val scene = turn?.scene ?: first
    LaunchedEffect(onScreen, person) { if (onScreen && turn == null) turn = TodayFigure.act(context, spot, tapped = false) }
    Box(modifier.size(tall * 0.42f, tall).clearAndSetSemantics {}.onFigureScreen { onScreen = it }
            .pointerInput(spot) { detectTapGestures { scope.launch { TodayFigure.act(context, spot, tapped = true)?.let { turn = it } } } }) {
        FigureStage(scene.rests(clips.gesture(scene, !still) != null), turn, moves = !still && onScreen, tall = tall, clips = clips)
    }
}

/** At the foot of Today on a day whose message is not the figure's: there is never more than one of it on a page. */
@Composable
internal fun FigureAtPageEnd() {
    if (TodayFigure.place != TodayFigure.Place.Away) return
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { FigureCompanion("pageEnd", Modifier.padding(top = ForgeMetrics.space6)) }
}

/** An empty list's sentence with the figure beside it. */
@Composable
internal fun FigureBesideEmpty(spot: String = "empty", words: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4), verticalAlignment = Alignment.Bottom) {
        Box(Modifier.weight(1f).align(Alignment.Top)) { words() }
        FigureCompanion(spot)
    }
}
