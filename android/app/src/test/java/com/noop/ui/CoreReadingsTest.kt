package com.noop.ui

import com.noop.core.CoreTile
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * A measure's page states the core's own days and values, those its tile stands on; the stores only name each day's
 * source (#377: the page used to layer the step stores a second time, and could end on another figure than the tile).
 */
class CoreReadingsTest {
    private fun r(day: String, v: Double, src: String) = day to VitalReading(day, v, src)

    @Test fun theValueIsTheCoresAndTheSourceIsWhoeverHoldsIt() {
        val history = CoreTile.History(listOf("2026-07-10", "2026-07-11", "2026-07-13"), listOf(7_000.0, 60_000.0, 9_000.0), null)
        val real = mapOf(r("2026-07-13", 9_000.0, "strap"))
        val imported = mapOf(r("2026-07-13", 8_000.0, "health-connect"), r("2026-07-10", 7_000.0, "apple-health"))
        assertEquals(listOf(VitalReading("2026-07-10", 7_000.0, "apple-health"), VitalReading("2026-07-11", 60_000.0, ""),
                            VitalReading("2026-07-13", 9_000.0, "strap")),
                     coreReadings(history, imported, real))
    }

    @Test fun aDayOnlyAStoreHoldsIsNotAdded() =
        assertEquals(emptyList<VitalReading>(), coreReadings(CoreTile.History.none, mapOf(r("2026-07-10", 7_000.0, "apple-health"))))
}
