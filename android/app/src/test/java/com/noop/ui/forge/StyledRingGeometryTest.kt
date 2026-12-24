package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The sums behind the still ring kinds, with the values iOS's `StyledRingGeometry` is tested with. */
class StyledRingGeometryTest {
    @Test fun aSmallRingHasFewerBlocks() {
        assertEquals(36, StyledRingGeometry.segments(100f))
        assertEquals(36, StyledRingGeometry.segments(70f))
        assertEquals(28, StyledRingGeometry.segments(60f))
    }

    @Test fun litBlocksRoundButNeverHideAScore() {
        assertEquals(21, StyledRingGeometry.lit(0.57f, 36))
        assertEquals(1, StyledRingGeometry.lit(0.001f, 36))
        assertEquals(0, StyledRingGeometry.lit(0f, 36))
        assertEquals(36, StyledRingGeometry.lit(1f, 36))
        assertEquals(36, StyledRingGeometry.lit(1.4f, 36))
        assertEquals(0, StyledRingGeometry.lit(-0.2f, 36))
    }

    @Test fun blocksStandHalfAGapIntoTheirStep() {
        // 36 blocks: a step of 10 degrees, 6 drawn, 2 before and 2 after.
        assertEquals(6f, StyledRingGeometry.blockSweep(36), 0.0001f)
        assertEquals(2f, StyledRingGeometry.blockStart(0, 36), 0.0001f)
        assertEquals(12f, StyledRingGeometry.blockStart(1, 36), 0.0001f)
        assertEquals(358f, StyledRingGeometry.blockStart(35, 36) + StyledRingGeometry.blockSweep(36), 0.001f)
    }

    @Test fun theLevelStandsAtTheScoreAndIsFlatAtBothEnds() {
        for (x in listOf(0f, 0.25f, 0.5f, 0.8f, 1f)) {
            assertEquals(1f, StyledRingGeometry.levelTop(0f, x), 0.0001f)
            assertEquals(0f, StyledRingGeometry.levelTop(1f, x), 0.0001f)
        }
        // One sine period: level at both edges and in the middle, the full wave at the quarters.
        assertEquals(0.4f, StyledRingGeometry.levelTop(0.6f, 0f), 0.0001f)
        assertEquals(0.4f, StyledRingGeometry.levelTop(0.6f, 0.5f), 0.0001f)
        assertEquals(0.425f, StyledRingGeometry.levelTop(0.6f, 0.25f), 0.0001f)
        assertEquals(0.375f, StyledRingGeometry.levelTop(0.6f, 0.75f), 0.0001f)
        assertTrue(StyledRingGeometry.waveHeight(0.02f) < StyledRingGeometry.waveHeight(0.5f))
    }
}
