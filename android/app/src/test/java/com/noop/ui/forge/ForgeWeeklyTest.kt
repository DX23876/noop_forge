package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.DayOfWeek
import java.time.LocalDate

/** The weekly report's weeks and figures, as iOS's `ForgeWeekly`. */
class ForgeWeeklyTest {
    @Test fun theWeekAndTheOneBeforeStartOnTheTrainingWeeksFirstDay() {
        val (now, before) = ForgeWeekly.weeks(LocalDate.parse("2026-11-11"), DayOfWeek.MONDAY) { ForgeWeekly.DayValues() }
        assertEquals("2026-11-09", now.days.first()); assertEquals("2026-11-15", now.days.last())
        assertEquals("2026-11-02", before.days.first())
    }

    @Test fun onTheFirstDayTheReportIsAboutTheWeekThatEnded() {
        val (now, _) = ForgeWeekly.weeks(LocalDate.parse("2026-11-09"), DayOfWeek.MONDAY) { ForgeWeekly.DayValues() }
        assertEquals("2026-11-02", now.days.first())
    }

    @Test fun meansSkipMissingDaysAndTheBestDayIsTheHighest() {
        val (now, _) = ForgeWeekly.weeks(LocalDate.parse("2026-11-11"), DayOfWeek.MONDAY) { d ->
            when (d) { "2026-11-09" -> ForgeWeekly.DayValues(charge = 40.0); "2026-11-10" -> ForgeWeekly.DayValues(charge = 80.0); else -> ForgeWeekly.DayValues() }
        }
        assertEquals(60.0, now.mean { it.charge }!!, 1e-9)
        assertEquals(1, now.bestIndex { it.charge })
        assertNull(now.mean { it.steps })
        // The bar a chart lights is the one it reads: the newest with a value, not the highest.
        assertEquals(1, now.lastIndex { it.charge }); assertEquals(-1, now.lastIndex { it.steps })
    }

    @Test fun anArrowComesFromTheAmountBesideIt() {
        assertEquals(ForgeWeekly.Change(0.0, 0), ForgeWeekly.change(93.2, 92.9))
        assertEquals(ForgeWeekly.Change(1.0, -1), ForgeWeekly.change(41.6, 42.4))
        assertEquals(ForgeWeekly.Change(0.1, 1), ForgeWeekly.change(13.36, 13.24, 1))
        // Half away from zero, as the core's `WeekInReview.change`: 2.5 moved is 3, down as up, and 0.5 is 1.
        assertEquals(ForgeWeekly.Change(3.0, 1), ForgeWeekly.change(62.5, 60.0))
        assertEquals(ForgeWeekly.Change(3.0, -1), ForgeWeekly.change(60.0, 62.5))
        assertEquals(ForgeWeekly.Change(1.0, 1), ForgeWeekly.change(60.5, 60.0))
        assertEquals(ForgeWeekly.Change(0.0, 0), ForgeWeekly.change(60.0, 60.0))
    }

    /** Wednesday 11 November 2026 lies in the week from Sunday the 8th; on a Sunday the report is about the week before. */
    @Test fun aWeekThatStartsOnSundayStartsOnSunday() {
        val (now, before) = ForgeWeekly.weeks(LocalDate.parse("2026-11-11"), DayOfWeek.SUNDAY) { ForgeWeekly.DayValues() }
        assertEquals("2026-11-08", now.days.first()); assertEquals("2026-11-14", now.days.last())
        assertEquals("2026-11-01", before.days.first())
        assertEquals("2026-11-01", ForgeWeekly.weeks(LocalDate.parse("2026-11-08"), DayOfWeek.SUNDAY) { ForgeWeekly.DayValues() }.first.days.first())
    }
}
