package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Test

/** The detailed tile's line, after iOS `LiquidSparkWindowTests`. */
class KeyMetricSparkTest {
    @Test fun aDenseSeriesKeepsItsWindow() {
        val points = listOf("2026-10-01" to 1.0, "2026-10-20" to 2.0, "2026-10-21" to 3.0, "2026-10-22" to 4.0)
        assertEquals(listOf(2.0, 3.0, 4.0), windowedSpark(points, "2026-10-15", 14))
    }

    @Test fun aSparseSeriesFallsBackToItsLatestMeasurements() {
        val points = listOf("2026-08-01" to 80.0, "2026-09-01" to 79.5, "2026-10-01" to 79.0, "2026-10-22" to 78.8)
        assertEquals(listOf(79.5, 79.0, 78.8), windowedSpark(points, "2026-10-15", 3))
    }

    /** The same figures as iOS `TileTrendLineTests`. */
    @Test fun `a tile's line keeps its ends and eases the days between`() {
        val line = easedTrend(listOf(10.0, 20.0, 10.0, 20.0, 10.0))
        assertEquals(17, line.size)
        assertEquals(10.0, line.first(), 0.0)
        assertEquals(10.0, line.last(), 0.0)
        assertEquals(13.75, line[4], 1e-9)
        assertEquals(15.0, line[8], 1e-9)
        assertEquals(11.796875, line[2], 1e-9)
        assertEquals(listOf(1.0, 9.0, 2.0), easedTrend(listOf(1.0, 9.0, 2.0)))
    }
}
