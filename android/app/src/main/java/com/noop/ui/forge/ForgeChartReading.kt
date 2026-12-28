package com.noop.ui.forge

import android.view.View
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import kotlinx.coroutines.delay
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt

/**
 * What is said about the place a finger rests on (iOS `ChartReading`): the value with its unit, when it was, and what
 * else there is to know. [value] is empty over a stretch without one, and [note] then says why.
 */
internal data class ChartReading(val value: String, val whenText: String, val note: String? = null) {
    val spoken: String get() = listOfNotNull(value, whenText, note).filter { it.isNotEmpty() }.joinToString(", ")
}

/**
 * Which place of a chart is being read, and nothing else: only the line, the dot and the figure above the chart read it,
 * the first two while drawing, so a finger moving over a year of readings never recomposes the chart or its page.
 */
@Stable
internal class ForgeChartReader {
    var index by mutableStateOf<Int?>(null)
        private set
    private var holding = false

    fun read(new: Int?, count: Int, view: View?) {
        if (new == null || count <= 0) return
        ForgeChartReadingMath.felt(if (holding) index else null, new, count)?.let { felt -> view?.let(felt::play) }
        holding = true
        stepped = null
        index = new
    }

    /** Let go: every reader falls back to the newest reading. */
    fun end() {
        holding = false
        stepped = null
        index = null
    }

    /** Where TalkBack stands: the next step goes on from there, also after [settle]. */
    var stepped by mutableStateOf<Int?>(null)
        private set

    /** One reading on or back, for TalkBack. */
    fun step(to: Int, count: Int) {
        stepped = to.coerceIn(0, max0(count - 1))
        index = stepped
    }

    /** A while after the last step the figure of the page is the newest reading again. */
    fun settle() { if (!holding) index = null }

    private fun max0(v: Int) = if (v < 0) 0 else v
}

@Composable
internal fun rememberChartReader(vararg keys: Any?): ForgeChartReader = remember(*keys) { ForgeChartReader() }

/** How long a finger rests before it reads, as on the iPhone: shorter than any hold a card or a page waits for. */
private const val HOLD_MS = 200L

/** How long a stepped reading stands before the newest one comes back, as on the iPhone. */
private const val STEP_REST_MS = 8_000L

/**
 * Makes a chart readable by touch: hold, then move. The hold tells reading from everything else a finger does here: an
 * immediate move up or down scrolls the page, an immediate move sideways turns the day, the tab or the time before. From
 * the hold on every event is taken, so nothing around the chart scrolls, turns or opens. [place] maps a point in the
 * chart to one of [count] places.
 */
@Composable
internal fun Modifier.forgeChartReading(reader: ForgeChartReader, count: Int, place: (Offset, IntSize) -> Int?): Modifier {
    if (count <= 0) return this
    val view = LocalView.current
    val find by rememberUpdatedState(place)
    DisposableEffect(reader) { onDispose { reader.end() } }
    return pointerInput(reader, count) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            // True once the finger moved on, was lifted or was taken by somebody else before the hold took.
            val gone = withTimeoutOrNull(HOLD_MS) {
                while (true) {
                    val event = awaitPointerEvent()
                    val change = event.changes.firstOrNull { it.id == down.id } ?: return@withTimeoutOrNull true
                    if (event.changes.size > 1 || change.isConsumed || change.changedToUpIgnoreConsumed() ||
                        (change.position - down.position).getDistance() > viewConfiguration.touchSlop) return@withTimeoutOrNull true
                }
                @Suppress("UNREACHABLE_CODE") true
            }
            if (gone != null) return@awaitEachGesture
            reader.read(find(down.position, size), count, view)
            // The page may not take the drag from here on, whatever its own scrolling waits for.
            view.parent?.requestDisallowInterceptTouchEvent(true)
            try {
                while (true) {
                    // Before anything inside or beside the chart hears of it, so letting go of a held bar opens nothing.
                    val change = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: break
                    val up = change.changedToUpIgnoreConsumed()
                    if (!up) reader.read(find(change.position, size), count, view)
                    change.consume()
                    if (up) break
                }
            } finally {
                reader.end()
            }
        }
    }
}

/** Where the line and the dot stand: [y] is null where there is no value. */
internal data class ChartMark(val x: Float, val y: Float?, val color: Color)

/** The line at the touched place and the dot on its value, drawn over the chart without recomposing it. */
@Composable
internal fun Modifier.forgeChartMark(reader: ForgeChartReader, at: DrawScope.(Int) -> ChartMark?): Modifier {
    val line = Forge.colors.textSecondary
    val ground = Forge.colors.surface
    return drawWithContent {
        drawContent()
        val mark = reader.index?.let { at(it) } ?: return@drawWithContent
        drawLine(line, Offset(mark.x, 0f), Offset(mark.x, size.height), 1.dp.toPx())
        mark.y?.let { y ->
            drawCircle(ground, ForgeChart.dot.toPx() / 2 + 2.dp.toPx(), Offset(mark.x, y))
            drawCircle(mark.color, ForgeChart.dot.toPx() / 2, Offset(mark.x, y))
        }
    }
}

/**
 * The figure of a chart at one fixed place above it: the newest reading ([rest]), and the touched one while a finger is
 * on the chart. The value large, when it was beside it, never under the finger. TalkBack hears it from the chart itself.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ForgeChartReadout(reader: ForgeChartReader, rest: Int?, modifier: Modifier = Modifier, large: Boolean = false,
                               ink: Color = Forge.colors.text, quiet: Color = Forge.colors.textSecondary,
                               reading: (Int) -> ChartReading?) {
    val shown = (reader.index ?: rest)?.let(reading)
    val empty = shown?.value.isNullOrEmpty()
    val size = if (large) 48.sp else 22.sp
    FlowRow(modifier.fillMaxWidth().heightIn(min = if (large) 56.dp else 30.dp).clearAndSetSemantics {},
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        // A stretch without a value says why in the value's own place, so nothing jumps.
        Text((if (empty) shown?.note else shown?.value) ?: " ", modifier = Modifier.alignByBaseline(),
             style = Forge.type.heroNumber.copy(fontSize = (if (empty && large) 28.sp else size) * forgeFigureScale, lineHeight = size * 1.15f,
                                                fontWeight = FontWeight.SemiBold),
             color = if (empty) quiet else ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(listOfNotNull(shown?.whenText, if (empty) null else shown?.note).filter { it.isNotEmpty() }.joinToString(" · "),
             modifier = Modifier.alignByBaseline(), style = Forge.type.subhead, color = quiet, maxLines = 2,
             overflow = TextOverflow.Ellipsis)
    }
}

/**
 * The chart as one element for TalkBack whose readings are stepped through with the volume keys or a swipe, like a
 * slider. Put it before a `spokenChart` or `clearAndSetSemantics` in the same chain, which clear what stands after them.
 */
@Composable
internal fun Modifier.forgeChartSteps(reader: ForgeChartReader, count: Int, reading: (Int) -> ChartReading?): Modifier {
    if (count <= 1 || !rememberScreenReaderOn()) return this
    val at = reader.index ?: reader.stepped?.coerceAtMost(count - 1)
    val said = at?.let(reading)?.spoken
    // Nothing says when somebody is done stepping.
    LaunchedEffect(reader, reader.stepped) {
        if (reader.stepped != null) {
            delay(STEP_REST_MS)
            reader.settle()
        }
    }
    return semantics {
        progressBarRangeInfo = ProgressBarRangeInfo((at ?: (count - 1)).toFloat(), 0f..(count - 1).toFloat(), (count - 2).coerceAtLeast(0))
        said?.let { stateDescription = it }
        setProgress { to ->
            reader.step(to.roundToInt(), count)
            true
        }
    }
}

/**
 * A drawn chart that can be read: its figure above it at one fixed place and the line at the touched one (iOS
 * `readableChart`). [chart] puts the modifier it gets on its canvas, before its own semantics. [slots] are equal ones
 * across the plot from [inset]; with [edges] the points run from edge to edge instead. [y] is where a value lies in a
 * plot of the given height, null for a mark without a dot. At rest the figure is [rest]'s, or nothing for null.
 */
@Composable
internal fun ReadableChart(slots: Int, reading: (Int) -> ChartReading?, tint: Color, key: Any?, modifier: Modifier = Modifier,
                           rest: Int? = slots - 1, inset: Dp = 0.dp, end: Dp = 0.dp,
                           edges: Boolean = false, y: (DrawScope.(Int) -> Float?)? = null, chart: @Composable (Modifier) -> Unit) {
    val reader = rememberChartReader(key)
    val density = LocalDensity.current
    val left = with(density) { inset.toPx() }
    val right = with(density) { end.toPx() }
    Column(modifier.fillMaxWidth()) {
        ForgeChartReadout(reader, rest?.takeIf { it >= 0 }, reading = reading)
        chart(Modifier
            .forgeChartReading(reader, slots) { at, size ->
                if (edges) ForgeChartReadingMath.edgePoint(at.x, size.width - right, left, slots)
                else ForgeChartReadingMath.slot(at.x, size.width - right, left, slots)
            }
            .forgeChartMark(reader) { i ->
                val plot = size.width - left - right
                val x = if (edges) (if (slots > 1) plot * i / (slots - 1) else plot / 2) else plot * (i + 0.5f) / slots.coerceAtLeast(1)
                ChartMark(left + x, y?.invoke(this, i), tint)
            }
            .forgeChartSteps(reader, slots, reading))
    }
}
