package com.noop.ui.forge

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.core.CoreCharts
import com.noop.core.CoreStress
import com.noop.core.StudioText
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs
import com.noop.ui.Palette
import com.noop.ui.TimelineMetric
import com.noop.ui.TimelinePoint
import com.noop.ui.readTimeline
import com.noop.ui.timelineBucketSeconds
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Which second curve a chart of the day or the night can carry (iOS `ChartCompanionKind`). */
internal enum class ChartCompanionKind(private val key: String) {
    PULSE("Pulse"), HRV("HRV"), BREATHING("Breathing"), MOVEMENT("Movement"), STRESS("Stress");

    val label: String get() = StudioText.t(key)

    val color: Color get() = when (this) {
        PULSE -> Palette.metricRose
        HRV -> Palette.metricPurple
        BREATHING -> Palette.metricCyan
        MOVEMENT -> Palette.metricAmber
        STRESS -> Palette.effortColor
    }

    private val gapKind: CoreCharts.Kind get() = when (this) {
        PULSE -> CoreCharts.Kind.PULSE
        HRV -> CoreCharts.Kind.HRV
        BREATHING -> CoreCharts.Kind.BREATHING
        MOVEMENT -> CoreCharts.Kind.MOVEMENT
        STRESS -> CoreCharts.Kind.STRESS
    }

    fun format(v: Double): String = when (this) {
        PULSE, HRV -> v.roundToInt().toString()
        BREATHING, STRESS -> String.format(Locale.getDefault(), "%.1f", v)
        MOVEMENT -> String.format(Locale.getDefault(), "%.2f", v)
    }

    /** Its readings between two moments, thinned to about 160; null without at least two. Off the main thread. */
    suspend fun load(vm: AppViewModel, context: Context, from: Long, to: Long): ChartCompanion? {
        val bucket = timelineBucketSeconds(to - from, targetPoints = 160)
        suspend fun read(metric: TimelineMetric) = readTimeline(vm, vm.activeStrapId, metric, from, to, bucket)
        val points = when (this) {
            PULSE -> read(TimelineMetric.Hr)
            HRV -> read(TimelineMetric.Hrv)
            BREATHING -> read(TimelineMetric.Respiration)
            MOVEMENT -> read(TimelineMetric.Motion).ifEmpty { read(TimelineMetric.Movement) }
            // Only today is scored by the hour.
            STRESS -> withContext(Dispatchers.IO) {
                CoreStress.day(NoopPrefs.stressPersonalBaseline(context))?.result?.timeline.orEmpty()
                    .mapNotNull { hour -> hour.level?.let { TimelinePoint(hour.startTs, it) } }
            }.filter { it.ts in from..to }
        }.filter { it.value.isFinite() }.sortedBy { it.ts }
        if (points.size < 2) return null
        // Joined as far as the shared rule goes across a silence, and no farther.
        val joins = withContext(Dispatchers.IO) { CoreCharts.joins(gapKind, points.map { it.ts }) }
        return ChartCompanion(label, points, color, joins, ::format)
    }
}

/**
 * A second curve laid over a chart of the day or the night at the wearer's wish (iOS `ChartCompanion`), on a scale of
 * its own at the right edge in its own colour, so the two are never read as one measure.
 */
internal class ChartCompanion(val name: String, val points: List<TimelinePoint>, val color: Color, private val joins: Long,
                              private val format: (Double) -> String) {
    private val low: Double
    private val high: Double

    init {
        val lo = points.minOf { it.value }
        val hi = points.maxOf { it.value }
        // Room above and below, so the curve touches neither edge; a flat one lies in the middle.
        val room = if (hi > lo) (hi - lo) * 0.15 else 1.0
        low = lo - room
        high = hi + room
    }

    /** Its value at a moment: the nearest reading no farther away than two readings may lie apart. */
    fun valueAt(at: Double): String? = points.minByOrNull { abs(it.ts - at) }?.takeIf { abs(it.ts - at) <= joins }?.let { format(it.value) }

    /** Over a plot of the whole size whose left edge is [from] and whose right edge is [to]. */
    fun DrawScope.draw(from: Double, to: Double) {
        if (to <= from) return
        val stroke = Stroke(max(1.5.dp.toPx(), ForgeChart.line.toPx() * 0.7f), cap = StrokeCap.Round, join = StrokeJoin.Round)
        var stretch = ArrayList<Offset>()
        fun flush() {
            if (stretch.size == 1) drawCircle(color, 1.5.dp.toPx(), stretch[0]) else if (stretch.size > 1) drawPath(monotonePath(stretch), color, style = stroke)
            stretch = ArrayList()
        }
        points.forEachIndexed { i, p ->
            if (i > 0 && p.ts - points[i - 1].ts > joins) flush()
            stretch.add(Offset(((p.ts - from) / (to - from) * size.width).toFloat(), ((high - p.value) / (high - low) * size.height).toFloat()))
        }
        flush()
        val paint = android.graphics.Paint().apply {
            isAntiAlias = true
            textSize = 12.sp.toPx()
            textAlign = android.graphics.Paint.Align.RIGHT
            color = this@ChartCompanion.color.toArgb()
        }
        for (share in listOf(0.15, 0.5, 0.85)) {
            drawContext.canvas.nativeCanvas.drawText(format(low + (high - low) * share), size.width - 2.dp.toPx(),
                                                     ((1 - share) * size.height).toFloat() + paint.textSize / 3, paint)
        }
    }
}

/** The curves a chart can add and the one it does; the choice stays with the page (iOS `ChartCompanions`). */
@Stable
internal class ChartCompanions(context: Context, page: String) {
    private val prefs = context.getSharedPreferences(NoopPrefs.NAME, Context.MODE_PRIVATE)
    private val key = "chart.companion.$page"
    var offered by mutableStateOf<Map<ChartCompanionKind, ChartCompanion>>(emptyMap())
    var chosen by mutableStateOf(prefs.getString(key, null)?.let { saved -> ChartCompanionKind.entries.firstOrNull { it.name == saved } })
        private set
    val shown: ChartCompanion? get() = chosen?.let { offered[it] }

    fun choose(kind: ChartCompanionKind?) {
        chosen = kind
        prefs.edit().apply { if (kind == null) remove(key) else putString(key, kind.name) }.apply()
    }
}

/** [kinds] for the time from [from] to [to], read again when that or [revision] changes. */
@Composable
internal fun rememberChartCompanions(vm: AppViewModel, page: String, kinds: List<ChartCompanionKind>, from: Long, to: Long,
                                     revision: Any? = null): ChartCompanions {
    val context = LocalContext.current
    val companions = remember(page) { ChartCompanions(context, page) }
    LaunchedEffect(companions, kinds, from, to, revision) {
        companions.offered = buildMap {
            for (kind in kinds) runCatching { kind.load(vm, context, from, to) }.getOrNull()?.let { put(kind, it) }
        }
    }
    return companions
}

/** The buttons under a curve: one per second curve that has data, at most one lit. Nothing at all without any. */
@Composable
internal fun ChartCompanionButtons(companions: ChartCompanions, modifier: Modifier = Modifier) {
    val kinds = ChartCompanionKind.entries.filter { companions.offered[it] != null }
    if (kinds.isEmpty()) return
    Row(modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (kind in kinds) {
            val on = companions.chosen == kind
            val hint = StudioText.t(if (on) "Takes this curve away" else "Lays this curve over the chart")
            Box(Modifier.heightIn(min = 48.dp).selectable(on, role = Role.Switch) { companions.choose(if (on) null else kind) }
                    .semantics { onClick(label = hint, action = null) },
                contentAlignment = Alignment.Center) {
                Row(Modifier.background(if (on) kind.color.copy(alpha = 0.18f) else Forge.colors.inset, RoundedCornerShape(50))
                        .heightIn(min = 32.dp).padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Canvas(Modifier.size(7.dp).background(kind.color, CircleShape)) {}
                    Text(kind.label, style = Forge.type.subhead.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal),
                         color = if (on) Forge.colors.text else Forge.colors.textSecondary)
                }
            }
        }
    }
}
