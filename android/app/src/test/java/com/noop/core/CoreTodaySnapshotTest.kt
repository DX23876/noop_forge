package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * `today.snapshot` answers in the shape `CoreTodaySnapshot.out` encodes (NoopCoreJNI `CoreTodaySnapshotTests` pins the
 * rings themselves). A broken answer must read as no answer, never as empty rings.
 */
class CoreTodaySnapshotTest {
    @Test fun aCarriedChargeKeepsItsNightAndItsFreshness() {
        val s = CoreTodaySnapshot.parse("""{"day":"2026-06-17","isToday":true,"charge":57,"chargeState":"carried",
            "carriedDay":"2026-06-16","carriedStale":false,"rest":81.5,"storedEffort":3,"effort":3}""")!!
        assertEquals("2026-06-17", s.day)
        assertTrue(s.isToday)
        assertEquals(57.0, s.charge!!, 0.0)
        assertEquals("carried", s.chargeState)
        assertEquals("2026-06-16", s.carriedDay)
        assertFalse(s.carriedStale)
        assertNull(s.calibratingNights)
        assertEquals(81.5, s.rest!!, 0.0)
        assertEquals(3.0, s.storedEffort!!, 0.0)
    }

    @Test fun aCalibratingChargeIsAnEmptyRingWithItsNights() {
        val s = CoreTodaySnapshot.parse("""{"day":"2026-06-17","isToday":true,"chargeState":"calibrating",
            "calibratingNights":2}""")!!
        assertNull(s.charge)
        assertEquals("calibrating", s.chargeState)
        assertEquals(2, s.calibratingNights)
        assertNull(s.carriedDay)
        assertNull(s.rest)
        assertNull(s.effort)
    }

    @Test fun malformedAnswersAreFailures() {
        listOf("null", "{", "{}", "{\"error\":\"store\"}").forEach { assertNull(it, CoreTodaySnapshot.parse(it)) }
    }
}
