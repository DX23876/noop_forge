package com.noop.ui.forge

import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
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
}
