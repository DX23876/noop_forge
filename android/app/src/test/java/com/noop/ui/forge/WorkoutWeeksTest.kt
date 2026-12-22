package com.noop.ui.forge

import java.time.ZoneId
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

/** The counting itself is the core's (`WorkoutWeeksTests`, `CoreWorkoutWeeksTests`). */
class WorkoutWeeksTest {
    /** A screen left open sees midnight pass and a new time zone within a minute each. */
    @OptIn(ExperimentalCoroutinesApi::class)
    @Test fun aScreenLeftOpenSeesTheClockAndTheZoneMove() = runTest {
        val doha = ZoneId.of("Asia/Qatar")
        val newYork = ZoneId.of("America/New_York")
        var zone = doha
        val seen = mutableListOf<LocalMoment>()
        backgroundScope.launch { localMoments { LocalMoment(1_000 + currentTime / 1000, zone) }.toList(seen) }
        runCurrent()
        assertEquals(LocalMoment(1_000, doha), seen.last())
        advanceTimeBy(120_000)
        runCurrent()
        assertEquals(LocalMoment(1_120, doha), seen.last())
        zone = newYork
        advanceTimeBy(60_000)
        runCurrent()
        assertEquals(LocalMoment(1_180, newYork), seen.last())
    }
}
