package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** #94: a Charge from before a recalibration is never carried onto Today or the widgets. */
class TodayScoresRecalibrationTest {
    @Test fun noRecalibrationMeansNoFloor() {
        assertNull(TodayScores.recalibrationFloor(0L, 0L))
    }

    @Test fun floorIsTheDayAfterAnEpochDuringTheDay() {
        // 2026-12-06 14:00 UTC
        assertEquals("2026-12-07", TodayScores.recalibrationFloor(0L, 1_796_565_600L))
    }

    @Test fun anEpochAtMidnightIsItsOwnDay() {
        // 2026-12-06 00:00 UTC
        assertEquals("2026-12-06", TodayScores.recalibrationFloor(1_796_515_200L, 0L))
    }

    @Test fun theLaterEpochWins() {
        assertEquals("2026-12-07", TodayScores.recalibrationFloor(1_796_515_200L, 1_796_565_600L))
    }
}
