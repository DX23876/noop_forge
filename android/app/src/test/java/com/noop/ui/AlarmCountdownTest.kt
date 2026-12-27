package com.noop.ui

import com.noop.alarm.SmartAlarmScheduler
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

/**
 * The Alarms hero countdown ("Alarm in 17 hours 47 minutes", with the date beneath it).
 *
 * Twin of the Apple `AlarmWakeTimeLabellingTests` countdown cases. The invariant on both platforms is the
 * same: the readout resolves through the SAME pure function the scheduler arms from, takes the per-day
 * overrides, and is not shown at all when nothing will actually fire. A countdown is a promise.
 */
class AlarmCountdownTest {

    /**
     * An override day counts down to ITS deadline, not the default one.
     *
     * This is the behaviour behind the display: a day whose wake was moved has a different deadline, and a
     * countdown resolved from the default would be wrong on exactly the days someone took the trouble to
     * change. `nextDeadline` is pure but for the clock, so it pins without an AlarmManager.
     */
    @Test fun anOverrideDayCountsDownToItsOwnDeadline() {
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        // Wednesday 2026-09-16, 09:00 UTC. Saturday only, base 06:30 + 30m window = 07:00,
        // but Saturday's wake is overridden to 20:00, so its deadline is 20:30.
        cal.set(2026, Calendar.SEPTEMBER, 16, 9, 0, 0)
        cal.set(Calendar.MILLISECOND, 0)
        val next = SmartAlarmScheduler.nextDeadline(
            now = cal,
            weekdays = setOf(Calendar.SATURDAY),
            windowMinutes = 30,
            targetForDay = { dow -> if (dow == Calendar.SATURDAY) 20 * 60 else 6 * 60 + 30 },
        )
        assertNotNull("a reachable Saturday must resolve", next)
        assertEquals(Calendar.SATURDAY, next!!.get(Calendar.DAY_OF_WEEK))
        assertEquals(20, next.get(Calendar.HOUR_OF_DAY))
        assertEquals(30, next.get(Calendar.MINUTE))
    }

    /** Without an override the deadline is the default wake plus the window, which is what the card promises. */
    @Test fun anUntouchedDayUsesTheDefaultWakePlusTheWindow() {
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        cal.set(2026, Calendar.SEPTEMBER, 16, 9, 0, 0)
        cal.set(Calendar.MILLISECOND, 0)
        val next = SmartAlarmScheduler.nextDeadline(
            now = cal,
            weekdays = emptySet(),
            windowMinutes = 30,
            targetForDay = { 6 * 60 + 30 },
        )
        assertNotNull(next)
        assertEquals(7, next!!.get(Calendar.HOUR_OF_DAY))
        assertEquals(0, next.get(Calendar.MINUTE))
    }

    /** Days, hours and minutes: a weekday alarm can be a week out, and "151 hours" is not an answer. */
    @Test fun theTimeLeftIsSplitIntoDaysHoursAndMinutes() {
        assertEquals(Triple(0, 17, 47), countdownParts(17 * 60 + 47))
        assertEquals(Triple(6, 7, 0), countdownParts(151 * 60))
    }

    /** The page's large figure is the next wake: today's while it is ahead, then tomorrow's, each with its own time. */
    @Test fun theNextWakeIsTheNextDaysOwnTime() {
        val friday = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply { set(2026, Calendar.SEPTEMBER, 18, 6, 0, 0) }
        val own = mapOf(Calendar.SATURDAY to 9 * 60)
        assertEquals(7 * 60, nextWakeMinutes(7 * 60, own, friday))
        friday.set(Calendar.HOUR_OF_DAY, 8)
        assertEquals(9 * 60, nextWakeMinutes(7 * 60, own, friday))
    }

    /** Two alarms with different times stay two; the same times entered in two ways are one. */
    @Test fun aStrapAlarmKeepsItsOwnTimesOnlyBesideAnotherAlarm() {
        val usual = 420 to emptyMap<Int, Int>()
        val strap = 405 to emptyMap<Int, Int>()
        assertTrue(strapTimesDiffer(strapRings = true, phoneRings = true, usual = usual, strap = strap))
        assertFalse(strapTimesDiffer(strapRings = true, phoneRings = false, usual = usual, strap = strap))
        assertFalse(strapTimesDiffer(strapRings = false, phoneRings = true, usual = usual, strap = strap))
        assertFalse(strapTimesDiffer(strapRings = true, phoneRings = true, usual = usual, strap = 420 to mapOf(7 to 420)))
    }

    /**
     * One wake time on the page, and one resolver for what rings next.
     *
     * Source-asserted because a Composable over a live clock has no unit seam. The page once held three time pickers, two
     * countdowns and two switches, and a wearer could not tell which one wakes them. The countdown comes from
     * `rememberAlarmStatement`, the reading the Sleep tab and Today name, which knows a missing permission, a strap that
     * refused the alarm and one that was never allowed to buzz.
     */
    @Test fun thePageHasOneWakeTimeAndOneCountdown() {
        val src = screenSource()
        assertEquals("one place for the usual wake time", 1, Regex("vm\\.setUsualWake\\(").findAll(src).count())
        assertEquals("one countdown", 2, Regex("\\bcountdown\\(").findAll(src).count())
        assertTrue("the countdown's moment and its clock come from one reading", src.contains("countdown(fire, next.readAtMs)"))
        assertFalse("no page resolves an alarm of its own", src.contains("nextSmartAlarmEpochSec("))
        assertTrue("the guaranteed alarm is promised only while the system holds it", src.contains("if (enabled && !canSchedule)"))
        assertTrue("the stored times are joined when the page opens", src.contains("vm.joinWakeTimes()"))
    }

    private fun screenSource(): String {
        var root = java.io.File(System.getProperty("user.dir") ?: ".").canonicalFile
        repeat(4) {
            val f = java.io.File(root, "android/app/src/main/java/com/noop/ui/SmartAlarmScreen.kt")
            if (f.isFile) return f.readText()
            root = root.parentFile ?: root
        }
        throw IllegalStateException("SmartAlarmScreen.kt not found from ${System.getProperty("user.dir")}")
    }
}
