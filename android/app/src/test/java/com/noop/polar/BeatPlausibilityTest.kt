package com.noop.polar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** The cases of PolarProtocol's `BeatPlausibilityTests.swift`. */
class BeatPlausibilityTest {
    @Test fun theReportedPackets() {
        val packets = listOf(849 to 66, 505 to 119, 973 to 66, 311 to 69, 314 to 69, 311 to 0)
        assertEquals(listOf(false, false, false, true, true, false), packets.map { BeatPlausibility.tooShort(it.first, it.second) })
    }

    @Test fun threeShortBeatsAreReportedOnce() {
        val check = BeatPlausibility()
        assertNull(check.packet(66, listOf(849)))
        assertNull(check.packet(69, listOf(311, 314)))
        assertEquals(
            "3 beats in the last 3 packets are far shorter than the heart rate sent with them (69 bpm). " +
                "No skin contact flag from this strap: it may be loose or off the body, or these are early beats",
            check.packet(69, listOf(311)),
        )
        assertNull(check.packet(69, listOf(311, 314, 311)))
    }

    @Test fun rareEarlyBeatsStayQuiet() {
        val check = BeatPlausibility()
        repeat(600) { assertNull(check.packet(60, if (it % 20 == 0) listOf(560) else listOf(1_000))) }
    }

    @Test fun aSecondStretchIsReportedAgain() {
        val check = BeatPlausibility()
        assertNotNull(check.packet(69, listOf(311, 314, 311)))
        repeat(BeatPlausibility.WINDOW) { assertNull(check.packet(69, listOf(870))) }
        assertNotNull(check.packet(69, listOf(311, 314, 311)))
    }
}
