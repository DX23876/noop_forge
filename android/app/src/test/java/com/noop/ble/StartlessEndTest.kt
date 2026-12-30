package com.noop.ble

import com.noop.protocol.DeviceFamily
import org.junit.Assert.assertEquals
import org.junit.Test

/** The same cases as Swift's `testAnEndWithoutItsChunkIsHeldOnAFive`. */
class StartlessEndTest {
    @Test
    fun anEndWithoutItsChunkIsHeldOnAFive() {
        fun holds(family: DeviceFamily, sawStart: Boolean, trim: Long, held: Int) = Backfiller.holdsStartlessEnd(family, sawStart, trim, held)
        assertEquals(true, holds(DeviceFamily.WHOOP5, false, 7, 0))
        assertEquals(true, holds(DeviceFamily.WHOOP5, false, 7, Backfiller.STARTLESS_LIMIT - 1))
        assertEquals(false, holds(DeviceFamily.WHOOP5, false, 7, Backfiller.STARTLESS_LIMIT))
        assertEquals(false, holds(DeviceFamily.WHOOP5, true, 7, 0))
        assertEquals(false, holds(DeviceFamily.WHOOP5, false, 0xFFFFFFFFL, 0))
        assertEquals(false, holds(DeviceFamily.WHOOP4, false, 7, 0))
    }
}
