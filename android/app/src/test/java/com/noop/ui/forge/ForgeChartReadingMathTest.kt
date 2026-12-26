package com.noop.ui.forge

import com.noop.ui.forge.ForgeChartReadingMath as M
import com.noop.ui.panForChart
import com.noop.ui.zoomForChart
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Reading a chart: which place answers a finger, what a move is felt as and what a gap says. The same cases stand in the
 * iPhone's `ChartReadingTests`.
 */
class ForgeChartReadingMathTest {
    private fun spots(vararg at: Double, gaps: List<ChartGapMark> = emptyList()) = M.spots(at.map { it to it }, gaps)

    @Test fun theNearestReadingAnswersAndTheEarlierOfTwo() {
        val s = spots(0.0, 10.0, 20.0)
        assertEquals(0, M.spot(4.0, s))
        assertEquals(0, M.spot(5.0, s))
        assertEquals(1, M.spot(6.0, s))
    }

    @Test fun beyondTheEndsTheEndsAnswer() {
        val s = spots(0.0, 10.0, 20.0)
        assertEquals(0, M.spot(-50.0, s))
        assertEquals(2, M.spot(500.0, s))
    }

    @Test fun oneReadingAndNone() {
        assertEquals(0, M.spot(99.0, spots(10.0)))
        assertNull(M.spot(1.0, emptyList()))
        assertNull(M.spot(Double.NaN, spots(1.0)))
    }

    @Test fun aShortGapReadsAsEstimatesBetweenItsReadings() {
        val s = spots(0.0, 30.0, gaps = listOf(ChartGapMark(0.0, 30.0, true, "estimated", 10.0)))
        assertEquals(listOf(0.0, 10.0, 20.0, 30.0), s.map { it.at })
        assertEquals(listOf(0.0, 10.0, 20.0, 30.0), s.map { it.value })
        assertEquals(listOf(null, "estimated", "estimated", null), s.map { it.note })
        assertEquals(listOf(0, null, null, 1), s.map { it.point })
        assertEquals(1, M.spot(11.0, s))
    }

    @Test fun aLongGapHasNoValueAndSaysWhy() {
        val s = spots(0.0, 100.0, gaps = listOf(ChartGapMark(0.0, 100.0, false, "Strap not worn")))
        assertEquals(3, s.size)
        assertNull(s[1].value)
        for (x in listOf(6.0, 30.0, 50.0, 94.0)) assertEquals("$x", 1, M.spot(x, s))
        // The readings at its ends stay reachable.
        assertEquals(0, M.spot(3.0, s))
        assertEquals(2, M.spot(98.0, s))
    }

    @Test fun anOpenGapAtTheEndHasNoEstimate() {
        assertNull(spots(0.0, 10.0, gaps = listOf(ChartGapMark(10.0, 50.0, true, "estimated"))).last().value)
        assertEquals(0, M.spot(20.0, spots(gaps = listOf(ChartGapMark(0.0, 50.0, false, "No data")))))
    }

    @Test fun slotsForBarsAndTheirAxis() {
        assertEquals(0, M.slot(0f, 100f, count = 4))
        assertEquals(3, M.slot(99f, 100f, count = 4))
        assertEquals(3, M.slot(100f, 100f, count = 4))
        assertEquals(0, M.slot(10f, 120f, 20f, 4))
        assertEquals(1, M.slot(46f, 120f, 20f, 4))
        assertNull(M.slot(10f, 100f, count = 0))
        assertNull(M.slot(10f, 0f, count = 4))
    }

    @Test fun rightToLeftCountsFromTheOtherSide() {
        assertEquals(3, M.slot(1f, 100f, count = 4, rightToLeft = true))
        assertEquals(0, M.slot(99f, 100f, count = 4, rightToLeft = true))
        assertEquals(4, M.edgePoint(0f, 100f, count = 5, rightToLeft = true))
    }

    @Test fun aLineFromEdgeToEdge() {
        assertEquals(0, M.edgePoint(0f, 100f, count = 5))
        assertEquals(1, M.edgePoint(13f, 100f, count = 5))
        assertEquals(4, M.edgePoint(100f, 100f, count = 5))
        assertEquals(0, M.edgePoint(70f, 100f, count = 1))
    }

    @Test fun whatAMoveIsFeltAs() {
        assertEquals(ForgeHaptic.ENGAGE, M.felt(null, 3, 7))
        assertEquals(ForgeHaptic.TICK, M.felt(3, 4, 7))
        assertEquals(ForgeHaptic.EDGE, M.felt(5, 6, 7))
        assertEquals(ForgeHaptic.EDGE, M.felt(1, 0, 7))
        assertNull(M.felt(4, 4, 7))
    }

    @Test fun talkBackStepsFromTheNewest() {
        assertEquals(5, M.stepped(null, -1, 7))
        assertEquals(6, M.stepped(6, 1, 7))
        assertEquals(0, M.stepped(0, -1, 7))
        assertNull(M.stepped(null, 1, 0))
    }

    @Test fun lettingGoGoesBackToTheNewest() {
        val reader = ForgeChartReader()
        reader.read(2, 7, null)
        assertEquals(2, reader.index)
        reader.end()
        assertNull(reader.index)
    }

    @Test fun aLineBreaksAtItsGaps() {
        val gap = ChartGapMark(1.0, 5.0, false, "No data")
        assertEquals(listOf(0, 0, 1, 1), M.stretches(listOf(0.0, 1.0, 5.0, 6.0), listOf(gap)))
        assertEquals(listOf(0, 0), M.stretches(listOf(0.0, 1.0), emptyList()))
    }

    /** The large view: a closer look stays inside the chart and never closer than allowed. */
    @Test fun aCloserLookStaysInside() {
        val full = 0L..1_000L
        val closer = zoomForChart(full, 2f, 0.5f, full, 100L)
        assertEquals(500L, closer.last - closer.first)
        assertEquals(100L, zoomForChart(full, 1_000f, 0.5f, full, 100L).let { it.last - it.first })
        assertEquals(full, zoomForChart(closer, 0.1f, 0.5f, full, 100L))
        assertEquals(500L..1_000L, panForChart(closer, 9_999L, full))
        assertEquals(0L..500L, panForChart(closer, -9_999L, full))
    }
}
