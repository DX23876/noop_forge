package com.noop.ui.forge

import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The "Last night" sheet opens once per morning, keyed on the night's day rather than its wake second. */
class ForgeMorningSheetGateTest {
    private val zone = ZoneId.of("Europe/Berlin")
    private fun at(hour: Int, minute: Int) = ZonedDateTime.of(2026, 12, 6, hour, minute, 0, 0, zone).toEpochSecond()

    @Test
    fun aMovedWakeTimeDoesNotOpenTheSheetAgain() {
        val first = ForgeMorningSheet.Night(start = at(0, 10), end = at(6, 52), asleepMinutes = 400.0)
        val shown = ForgeMorningSheet.dayOf(first, zone)
        assertEquals("2026-12-06", shown)
        // A later pass moves the wake time by six minutes: still the same morning.
        val moved = first.copy(end = at(6, 58))
        assertNull(ForgeMorningSheet.due(moved, at(7, 40), shown, true, zone))
    }

    @Test
    fun aNewMorningOpensIt() {
        val night = ForgeMorningSheet.Night(start = at(0, 10), end = at(6, 52), asleepMinutes = 400.0)
        assertEquals(night, ForgeMorningSheet.due(night, at(7, 10), "2026-12-05", true, zone))
        assertEquals(night, ForgeMorningSheet.due(night, at(7, 10), null, true, zone))
    }
}
