package com.noop.ui.forge

import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WorkoutWeeksTest {
    /** As Swift `WorkoutWeeksTests`: each group starts at its local midnight across both New York clock changes. */
    @Test fun midnightStartsEachGroupAcrossBothClockChanges() {
        val zone = ZoneId.of("America/New_York")
        for (date in listOf("2026-03-13", "2026-11-06")) {
            val today = LocalDate.parse(date)
            val now = today.atTime(LocalTime.of(14, 0)).atZone(zone).toEpochSecond()
            val starts = listOf(-27L, -20L, -13L, -6L).map { today.plusDays(it).atStartOfDay(zone).toEpochSecond() }
            val times = starts.flatMap { listOf(it - 1, it, it + 86_399) } + listOf(now, now + 1)
            assertEquals(listOf(3.0, 3.0, 3.0, 3.0), workoutWeekCounts(times, now, zone))
        }
    }

    /**
     * A screen left open over midnight, then moved from Doha to New York, with the same workout throughout: each of
     * the two alone puts it in another bar.
     */
    @OptIn(ExperimentalCoroutinesApi::class)
    @Test fun midnightAndANewZoneEachReachAScreenLeftOpen() = runTest {
        val doha = ZoneId.of("Asia/Qatar")
        var zone = doha
        val opened = LocalDate.parse("2026-12-22").atTime(23, 58, 30).atZone(doha).toEpochSecond()
        val workout = LocalDate.parse("2026-12-16").atTime(12, 0).atZone(doha).toEpochSecond()
        val seen = mutableListOf<LocalMoment>()
        backgroundScope.launch { localMoments { LocalMoment(opened + currentTime / 1000, zone) }.toList(seen) }
        fun bars() = workoutWeekCounts(listOf(workout), seen.last().epochSec, seen.last().zone)

        runCurrent()
        assertEquals(listOf(0.0, 0.0, 0.0, 1.0), bars())
        advanceTimeBy(120_000)
        runCurrent()
        assertEquals("midnight", listOf(0.0, 0.0, 1.0, 0.0), bars())
        zone = ZoneId.of("America/New_York")
        advanceTimeBy(60_000)
        runCurrent()
        assertEquals("the new zone", listOf(0.0, 0.0, 0.0, 1.0), bars())
    }

    /** The 30 days end at the minute, not at midnight. */
    @Test fun theThirtyDaysRoll() {
        val start = 1_780_000_000L
        assertTrue(inLastThirtyDays(start, start + 30L * 86_400))
        assertFalse(inLastThirtyDays(start, start + 30L * 86_400 + 1))
    }

    /** A workout dated ahead of the clock counts in neither the 30 days nor the bars; one starting now in both. */
    @Test fun aFutureWorkoutIsInNeitherTheCountNorTheBars() {
        val now = 1_780_000_000L
        val zone = ZoneId.of("America/New_York")
        for ((start, counted) in listOf(now to true, now + 1 to false, now + 40L * 86_400 to false)) {
            assertEquals(counted, inLastThirtyDays(start, now))
            assertEquals(if (counted) 1.0 else 0.0, workoutWeekCounts(listOf(start), now, zone).sum(), 0.0)
        }
    }
}
