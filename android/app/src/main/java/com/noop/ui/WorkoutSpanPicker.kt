package com.noop.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.noop.analytics.ClockFormat
import com.noop.core.CoreActivity
import com.noop.core.StudioText
import java.text.SimpleDateFormat
import java.time.Instant
import java.time.ZoneId
import java.util.Date
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** What a drag on the curve does (iOS `WorkoutSpanPicker.DragMode`). Times in epoch seconds. */
internal sealed interface SpanDrag {
    data object Start : SpanDrag
    data object End : SpanDrag
    data class Move(val grab: Long, val length: Long) : SpanDrag
    data class Create(val anchor: Long) : SpanDrag
}

/** The span's arithmetic as iOS has it: every edge on the whole minute, a minute at least, nothing past now or outside the picture. */
internal object WorkoutSpanMath {
    private const val MIN_SPAN = 60L

    fun apply(mode: SpanDrag, raw: Long, start: Long, end: Long, view: LongRange, now: Long): Pair<Long, Long> {
        val upper = min(view.last, now)
        val at = snap(raw.coerceIn(view.first, max(view.first, upper)))
        return when (mode) {
            SpanDrag.Start -> min(at, end - MIN_SPAN) to end
            SpanDrag.End -> start to max(at, start + MIN_SPAN)
            is SpanDrag.Move -> min(max(snap(raw - mode.grab), view.first), upper - mode.length).let { it to it + mode.length }
            is SpanDrag.Create -> {
                val a = snap(mode.anchor)
                val lo = min(a, at)
                val hi = max(a, at)
                if (hi - lo >= MIN_SPAN) lo to hi else min(lo, upper - MIN_SPAN).let { it to it + MIN_SPAN }
            }
        }
    }

    private fun snap(ts: Long) = Math.floorDiv(ts + 30, 60L) * 60

    /** The span with 45 minutes or half its length on both sides, never past now, two hours at least. */
    fun focus(start: Long, end: Long, now: Long): LongRange {
        val pad = max(45 * 60L, max(end - start, 60L) / 2)
        val hi = min(end + pad, now)
        val lo = min(start - pad, hi - 60)
        return (if (hi - lo < 2 * 3600) hi - 2 * 3600 else lo)..hi
    }

    /** The calendar day of [start], cut at now when it is today. */
    fun day(start: Long, now: Long, zone: ZoneId = ZoneId.systemDefault()): LongRange {
        val date = Instant.ofEpochSecond(start).atZone(zone).toLocalDate()
        val lo = date.atStartOfDay(zone).toEpochSecond()
        return lo..max(min(date.plusDays(1).atStartOfDay(zone).toEpochSecond(), now), lo + 3600)
    }
}

/**
 * The strap's heart rate around the workout being logged, with its span shaded (iOS `WorkoutSpanPicker`): drag an edge, shift the
 * span from inside it, or draw a new one. What stood out on that day is offered below. The strap records around the clock, so a walk
 * nobody started can still be found and logged. The fields below stay the precise input.
 */
@Composable
internal fun WorkoutSpanPicker(start: Long, end: Long, editing: LongRange?, maxHr: Int, onChange: (Long, Long) -> Unit) {
    fun now() = System.currentTimeMillis() / 1000
    var wholeDay by remember { mutableStateOf(false) }
    var view by remember { mutableStateOf(WorkoutSpanMath.focus(start, end, now())) }
    var drag by remember { mutableStateOf<SpanDrag?>(null) }
    var read by remember { mutableStateOf<Pair<LongRange, CoreActivity.Span?>?>(null) }
    val span by rememberUpdatedState(start to end)
    val change by rememberUpdatedState(onChange)
    fun frame() { view = if (wholeDay) WorkoutSpanMath.day(span.first, now()) else WorkoutSpanMath.focus(span.first, span.second, now()) }
    // A change from the fields re-frames the curve once the span leaves it; a drag keeps it still until it ends.
    LaunchedEffect(start, end) {
        if (drag == null && (start !in view || end !in view || (wholeDay && WorkoutSpanMath.day(start, now()).first != view.first))) frame()
    }
    LaunchedEffect(view) {
        val asked = view
        val got = withContext(Dispatchers.IO) { CoreActivity.span(asked.first, asked.last, span.first, maxHr, editing) }
        read = asked to got
    }
    val points = read?.second?.points.orEmpty()
    val spotted = read?.second?.spotted.orEmpty()
    val context = LocalContext.current
    val clock = remember(context) { SimpleDateFormat(ClockFormat.hourMinutePattern(ClockPrefs.uses24Hour(context)), Locale.getDefault()) }
    fun time(ts: Long) = clock.format(Date(ts * 1000))
    val inside = points.filter { it.ts in start until end }
    val seconds = inside.sumOf { it.seconds }
    val minutes = max(0L, (end - start) / 60).toInt()
    val readout = if (seconds == 0) StudioText.t("%@ to %@ · %lld min", time(start), time(end), minutes)
        else StudioText.t("%@ to %@ · %lld min · avg %lld bpm · max %lld bpm", time(start), time(end), minutes,
                          (inside.sumOf { it.bpm * it.seconds } / seconds).roundToInt(), inside.maxOf { it.max }.roundToInt())
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(StudioText.t("Heart rate"), style = NoopType.footnote, color = Palette.textSecondary, modifier = Modifier.weight(1f))
            SpanChip(StudioText.t("Session"), !wholeDay) { wholeDay = false; frame() }
            SpanChip(StudioText.t("Whole day"), wholeDay) { wholeDay = true; frame() }
        }
        val curveLabel = StudioText.t("Heart rate curve with the selected workout span")
        val effort = Palette.effortColor
        val band = Palette.trainingTint
        val grid = Palette.hairline
        val knob = Palette.surfaceBase
        Box(Modifier.fillMaxWidth().height(160.dp).semantics { contentDescription = curveLabel; stateDescription = readout },
            contentAlignment = Alignment.Center) {
            Canvas(Modifier.fillMaxWidth().height(160.dp).pointerInput(view) {
                val length = (view.last - view.first).toFloat()
                fun at(x: Float) = view.first + ((x / size.width).coerceIn(0f, 1f) * length).toLong()
                fun x(ts: Long) = (ts - view.first) / length * size.width
                var x = 0f
                detectHorizontalDragGestures(
                    onDragStart = { p ->
                        x = p.x
                        val (s, e) = span
                        val toStart = abs(x(s) - p.x)
                        val toEnd = abs(x(e) - p.x)
                        val here = at(p.x)
                        drag = when {
                            min(toStart, toEnd) <= 24.dp.toPx() -> if (toStart <= toEnd) SpanDrag.Start else SpanDrag.End
                            here in (s + 1) until e -> SpanDrag.Move(here - s, e - s)
                            else -> SpanDrag.Create(here)
                        }
                    },
                    onDragEnd = { drag = null; if (!wholeDay) frame() },
                    onDragCancel = { drag = null },
                ) { input, amount ->
                    input.consume()
                    x += amount
                    drag?.let { mode ->
                        val (s, e) = WorkoutSpanMath.apply(mode, at(x), span.first, span.second, view, now())
                        change(s, e)
                    }
                }
            }) {
                val low = max(30.0, (points.minOfOrNull { it.bpm } ?: 60.0) - 8)
                val high = max(low + 20, (points.maxOfOrNull { it.bpm } ?: 160.0) + 8)
                val length = (view.last - view.first).toFloat()
                fun x(ts: Long) = ((ts - view.first) / length).coerceIn(0f, 1f) * size.width
                fun y(bpm: Double) = (size.height * (1 - (bpm - low) / (high - low))).toFloat()
                for (i in 0..3) drawLine(grid, Offset(0f, size.height * i / 3), Offset(size.width, size.height * i / 3), 1.dp.toPx())
                spotted.forEach { drawRect(band.copy(alpha = 0.12f), Offset(x(it.start), 0f), Size(x(it.end) - x(it.start), size.height)) }
                drawRect(effort.copy(alpha = 0.2f), Offset(x(start), 0f), Size(x(end) - x(start), size.height))
                val line = Path()
                points.forEachIndexed { i, p ->
                    // Hours without the strap stay a gap and are not bridged by a line.
                    if (i == 0 || p.ts - points[i - 1].ts > 900) line.moveTo(x(p.ts), y(p.bpm)) else line.lineTo(x(p.ts), y(p.bpm))
                }
                drawPath(line, effort, style = Stroke(1.6.dp.toPx()))
                listOf(start, end).filter { it in view }.forEach { edge ->
                    val at = x(edge)
                    drawLine(effort, Offset(at, 0f), Offset(at, size.height), 2.dp.toPx())
                    val grip = Size(8.dp.toPx(), 24.dp.toPx())
                    val corner = Offset(at - grip.width / 2, (size.height - grip.height) / 2)
                    drawRoundRect(effort, corner, grip, CornerRadius(grip.width / 2))
                    drawRoundRect(knob, corner, grip, CornerRadius(grip.width / 2), style = Stroke(2.dp.toPx()))
                }
            }
            if (points.isEmpty() && read?.first == view) {
                Text(StudioText.t("No heart rate stored for this time."), style = NoopType.footnote, color = Palette.textTertiary)
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            listOf(view.first, (view.first + view.last) / 2, view.last).forEach {
                Text(time(it), style = NoopType.footnote, color = Palette.textTertiary)
            }
        }
        Text(readout, style = NoopType.footnote, color = Palette.textSecondary)
        if (spotted.isNotEmpty()) {
            Text(StudioText.t("Spotted on this day"), style = NoopType.footnote, color = Palette.textSecondary)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                spotted.forEach { s ->
                    SpanChip(StudioText.t("%@ to %@ · avg %lld", time(s.start), time(s.end), s.avgBpm ?: 0), start == s.start && end == s.end) {
                        change(s.start, s.end)
                        view = if (wholeDay) WorkoutSpanMath.day(s.start, now()) else WorkoutSpanMath.focus(s.start, s.end, now())
                    }
                }
            }
        }
        Text(StudioText.t("Drag the edges to adjust, or drag across the curve to mark a new span."), style = NoopType.footnote,
             color = Palette.textTertiary)
    }
}

@Composable
private fun SpanChip(label: String, selected: Boolean, onClick: () -> Unit) {
    Text(label, style = NoopType.footnote, color = if (selected) Palette.textPrimary else Palette.textSecondary, maxLines = 1,
         modifier = Modifier.clip(CircleShape)
             .background(if (selected) Palette.effortColor.copy(alpha = 0.2f) else Palette.surfaceInset)
             .clickable(role = Role.Button, onClick = onClick).padding(horizontal = 12.dp, vertical = 8.dp))
}
