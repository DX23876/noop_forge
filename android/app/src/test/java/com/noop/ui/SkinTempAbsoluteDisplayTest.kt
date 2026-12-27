package com.noop.ui

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * #1636: the skin-temp TILE leads with the night's ABSOLUTE.
 *
 * A deviation with no anchor cannot be read — the reporter's flu night was "+0.94 Δ°F", which looks
 * like nothing, against 96.4 °F on a 94.4 °F mean. Both numbers are needed and neither is sufficient.
 *
 * `vitalsFor` resolves strings through `NoopApplication` and cannot run in a JVM test at all, so the
 * BRANCH is asserted through its pure seam. Twin of Swift `SkinTempAbsoluteDisplayTests`.
 */
class SkinTempAbsoluteDisplayTest {

    // The branch: absolute-led, or the pre-#1636 deviation-led display

    @Test
    fun aNightThatMeasuredAnAbsoluteLeadsWithIt() {
        assertTrue(skinTempLeadsWithAbsolute(34.6))
    }

    @Test
    fun aNightPredatingTheColumnKeepsTheOldDisplay() {
        // Deviation-only: the tile must look exactly as it did before, not blank out.
        assertFalse(skinTempLeadsWithAbsolute(null))
    }

    /**
     * A CALIBRATING night is the case worth having: `recomputeSkinTempDev` returns null until the
     * baseline is usable (~4 nights) while the absolute is already measured. The tile leads with the temperature.
     */
    @Test
    fun aCalibratingNightLeadsWithTheAbsolute() {
        assertTrue(skinTempLeadsWithAbsolute(34.6))
    }
}
