package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Small sums of the pages that a review asked to be pinned. */
class ReviewFixesTest {
    /** A block taller than a page runs on: every line is drawn once, none is cut at the foot. */
    @Test fun aLongNoteRunsOverPages() {
        val bottom = { line: Int -> (line + 1) * 10 }
        assertEquals(3, TrainingPlanPdf.linesThatFit(0, 8, 35f, bottom))
        assertEquals(3, TrainingPlanPdf.linesThatFit(3, 8, 35f, bottom))
        assertEquals(2, TrainingPlanPdf.linesThatFit(6, 8, 35f, bottom))
        assertEquals(0, TrainingPlanPdf.linesThatFit(0, 8, 9f, bottom))
    }

    @Test fun aLongWayIsCountedLessOften() {
        assertEquals(5_000L, liveRoutePauseMs(0))
        assertTrue(liveRoutePauseMs(3_600) in 10_000L..15_000L)
        assertEquals(30_000L, liveRoutePauseMs(20_000))
    }
}
