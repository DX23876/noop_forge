package com.noop.ui.forge

import com.noop.core.CoreCharts
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** A silence of a chart as it is drawn and read (iOS `ChartGapMark`), in the chart's own x units. */
internal data class ChartGapMark(val from: Double, val to: Double, val isEstimated: Boolean, val note: String, val step: Double? = null)

internal fun CoreCharts.Gap.mark() = ChartGapMark(from.toDouble(), to.toDouble(), estimated, note, step?.toDouble())

/** One place of a chart a finger can stop at: a reading, an estimated place inside a short gap, or an empty stretch. */
internal data class ChartSpot(val at: Double, val from: Double, val to: Double, val value: Double?, val point: Int?, val note: String?)

/**
 * The arithmetic of reading a chart (iOS `ChartReadingMath`, the same cases in `ForgeChartReadingMathTest`). Presentation
 * only: which gaps there are and why comes from the core.
 */
internal object ForgeChartReadingMath {
    /** The places of a series, oldest first. [points] are ascending (at, value). */
    fun spots(points: List<Pair<Double, Double>>, gaps: List<ChartGapMark> = emptyList()): List<ChartSpot> {
        val out = points.mapIndexedTo(ArrayList()) { i, p -> ChartSpot(p.first, p.first, p.first, p.second, i, null) }
        if (gaps.isEmpty()) return out
        for (gap in gaps) {
            if (gap.to <= gap.from) continue
            val a = points.lastOrNull { it.first <= gap.from }
            val b = points.firstOrNull { it.first >= gap.to }
            if (!gap.isEstimated || a == null || b == null || b.first <= a.first) {
                out.add(ChartSpot((gap.from + gap.to) / 2, gap.from, gap.to, null, null, gap.note))
                continue
            }
            val missing = gap.step?.let { (((gap.to - gap.from) / it).roundToInt() - 1).coerceIn(1, 24) } ?: 1
            val width = (gap.to - gap.from) / (missing + 1)
            for (i in 1..missing) {
                val at = gap.from + width * i
                val share = (at - a.first) / (b.first - a.first)
                out.add(ChartSpot(at, at - width / 2, at + width / 2, a.second + (b.second - a.second) * share, null, gap.note))
            }
        }
        return out.sortedBy { it.at }
    }

    /** The place at [x]: an empty stretch for its middle nine tenths, elsewhere the nearest, the earlier of two as near. */
    fun spot(x: Double, spots: List<ChartSpot>): Int? {
        if (spots.isEmpty() || !x.isFinite()) return null
        var low = 0
        var high = spots.size
        while (low < high) {
            val middle = (low + high) / 2
            if (spots[middle].at < x) low = middle + 1 else high = middle
        }
        val around = listOf(low - 1, low).filter { it in spots.indices }
        around.firstOrNull { i ->
            val s = spots[i]
            val edge = (s.to - s.from) / 20
            s.value == null && s.to > s.from && x > s.from + edge && x < s.to - edge
        }?.let { return it }
        fun distance(i: Int): Double {
            val s = spots[i]
            return if (s.value == null) max(0.0, max(s.from - x, x - s.to)) + (s.to - s.from) / 20 else abs(s.at - x)
        }
        return around.minByOrNull(::distance)
    }

    /** The slot of [count] equal ones under [x]; [inset] is what the axis takes on the leading side. */
    fun slot(x: Float, width: Float, inset: Float = 0f, count: Int, rightToLeft: Boolean = false): Int? {
        if (count <= 0 || width <= inset || !x.isFinite()) return null
        val leading = if (rightToLeft) width - x else x
        return floor((leading - inset) / (width - inset) * count).toInt().coerceIn(0, count - 1)
    }

    /** The point of [count] evenly spread from edge to edge nearest [x]. */
    fun edgePoint(x: Float, width: Float, inset: Float = 0f, count: Int, rightToLeft: Boolean = false): Int? {
        if (count <= 0 || width <= inset || !x.isFinite()) return null
        if (count == 1) return 0
        val leading = if (rightToLeft) width - x else x
        return ((leading - inset) / (width - inset) * (count - 1)).roundToInt().coerceIn(0, count - 1)
    }

    /** What a move is felt as: the hold took, one step, or an end of the chart. Null when nothing changed. */
    fun felt(from: Int?, to: Int, count: Int): ForgeHaptic? = when {
        from == to -> null
        from == null -> ForgeHaptic.ENGAGE
        to == 0 || to == count - 1 -> ForgeHaptic.EDGE
        else -> ForgeHaptic.TICK
    }

    /** The place one step of TalkBack asks for, starting from the newest. */
    fun stepped(from: Int?, by: Int, count: Int): Int? =
        if (count <= 0) null else min(max((from ?: (count - 1)) + by, 0), count - 1)

    /** Which unbroken stretch of the line each reading belongs to: the number of gaps before it. */
    fun stretches(at: List<Double>, gaps: List<ChartGapMark>): List<Int> = at.map { x -> gaps.count { it.to <= x } }
}
