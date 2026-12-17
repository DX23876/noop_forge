package com.noop.notif

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.provider.Settings
import com.noop.core.CoreRead
import com.noop.core.CoreRhythm
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE, application = android.app.Application::class)
class QuietHoursTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()

    @Test
    fun scheduleOpensTheSpecificRuleBeforeSystemFallbacks() {
        val intents = QuietHoursDnd.scheduleIntents("noop-rule", sdk = 35)
        assertEquals(Settings.ACTION_AUTOMATIC_ZEN_RULE_SETTINGS, intents.first().action)
        assertEquals("noop-rule", intents.first().getStringExtra(Settings.EXTRA_AUTOMATIC_ZEN_RULE_ID))
        assertEquals(QuietHoursDnd.scheduleIntents(null, sdk = 35).map { it.action }, intents.drop(1).map { it.action })
    }

    @Test fun olderAndroidOpensSchedulesThenGeneralDnd() {
        assertEquals(listOf("android.settings.ZEN_MODE_AUTOMATION_SETTINGS", "android.settings.ZEN_MODE_SETTINGS"),
            QuietHoursDnd.scheduleIntents("noop-rule", sdk = 34).map { it.action })
    }

    @Test fun opensOnlyThisAppsDndPageWhenAvailable() {
        val opened = mutableListOf<Intent>()
        assertTrue(QuietHoursDnd.openSettings(context) { opened.add(it) })
        assertEquals("android.settings.NOTIFICATION_POLICY_ACCESS_DETAIL_SETTINGS", opened.single().action)
        assertEquals("package:${context.packageName}", opened.single().dataString)
    }

    @Test fun fallsBackToTheStandardListWhenDetailsAreMissingOrRestricted() {
        for (failure in listOf(ActivityNotFoundException(), SecurityException())) {
            val attempts = mutableListOf<Intent>()
            assertTrue(QuietHoursDnd.openSettings(context) {
                attempts.add(it)
                if (attempts.size == 1) throw failure
            })
            assertEquals(2, attempts.size)
            assertEquals(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS, attempts.last().action)
            assertNull(attempts.last().data)
        }
        assertFalse(QuietHoursDnd.openSettings(context) { throw ActivityNotFoundException() })
    }

    @Test fun bedtimeLeadDefaultsToZeroAndOnlyMovesTheStart() {
        assertEquals(0, WristAlertPolicy.bedtimeLead(context))
        assertEquals(5, WristAlertPolicy.LEAD_STEP)
        assertEquals(240, WristAlertPolicy.MAX_LEAD)
        for (lead in 0..240 step 5) {
            NotifPrefs.setInt(context, NotifPrefs.QUIET_LEAD, lead)
            assertEquals(lead, WristAlertPolicy.bedtimeLead(context))
            val (start, end) = WristAlertPolicy.withBedtimeLead(15, 420, lead)
            assertEquals(Math.floorMod(15 - lead, 1440), start)
            assertEquals(420, end)
            assertTrue(WristAlertPolicy.quietAt(start, start, end))
            assertFalse(WristAlertPolicy.quietAt(end, start, end))
        }
        NotifPrefs.setInt(context, NotifPrefs.QUIET_LEAD, 243)
        assertEquals(240, WristAlertPolicy.bedtimeLead(context))
        NotifPrefs.setInt(context, NotifPrefs.QUIET_LEAD, -5)
        assertEquals(0, WristAlertPolicy.bedtimeLead(context))
    }

    @Test fun sleepAlertWindowAppliesLeadAndWakeLimitOnlyToAlerts() {
        val sleep = 15 to 420
        assertEquals(1395 to 420, WristAlertPolicy.sleepAlertWindow(sleep.first, sleep.second, 60, false, 90))
        assertEquals(1395 to 510, WristAlertPolicy.sleepAlertWindow(sleep.first, sleep.second, 60, true, 90))
        assertEquals(15 to 420, WristAlertPolicy.sleepAlertWindow(sleep.first, sleep.second, 0, false, 0))
    }

    @Test fun legacyAndExplicitCustomTimesIgnoreTheLead() {
        assertTrue(WristAlertPolicy.followsSleep(context))
        NotifPrefs.setInt(context, NotifPrefs.QUIET_START, 1330)
        NotifPrefs.setInt(context, NotifPrefs.QUIET_END, 410)
        assertFalse(WristAlertPolicy.followsSleep(context))
        assertEquals(1330 to 410, WristAlertPolicy.alertWindow(context))
        CoreRhythm.setQuietFollowsSleep(context, true)
        assertTrue(WristAlertPolicy.followsSleep(context))
        CoreRhythm.setQuietFollowsSleep(context, false)
        assertEquals(1330 to 410, WristAlertPolicy.alertWindow(context))
    }

    @Test fun wakeDetectionIsOptInAndCustomTimesIgnoreIt() {
        assertFalse(QuietWake.enabled(context))
        assertEquals(60, QuietWake.extension(context))
        NotifPrefs.setBool(context, QuietWake.ENABLED, true)
        assertTrue(QuietWake.enabled(context))
        assertEquals(5, QuietWake.STEP)
        for (minutes in 0..240 step 5) {
            NotifPrefs.setInt(context, QuietWake.EXTENSION, minutes)
            assertEquals(minutes, QuietWake.extension(context))
        }
        NotifPrefs.setInt(context, QuietWake.EXTENSION, 299)
        assertEquals(240, QuietWake.extension(context))
        NotifPrefs.setInt(context, QuietWake.EXTENSION, -15)
        assertEquals(0, QuietWake.extension(context))
        CoreRhythm.setQuietFollowsSleep(context, false)
        assertFalse(QuietWake.enabled(context))
        assertEquals(1320 to 420, WristAlertPolicy.alertWindow(context))
    }

    @Test fun smartAlarmEndsOnlyCurrentQuietHoursWithoutWakeDetection() {
        val now = ZonedDateTime.parse("2026-12-13T06:30:00Z")
        CoreRhythm.setQuietFollowsSleep(context, false)
        NotifPrefs.setBool(context, NotifPrefs.QUIET, true)
        val (start, end) = WristAlertPolicy.alertWindow(context)
        assertTrue(QuietWake.active(context, now, start, end))
        QuietWake.onSmartAlarm(context, now)
        assertFalse(QuietWake.active(context, now, start, end))
        assertFalse(QuietWake.active(context, now.plusMinutes(15), start, end))
        assertTrue(NotifPrefs.getBool(context, NotifPrefs.QUIET, false))
        assertTrue(QuietWake.active(context, now.withHour(22), start, end))
    }

    @Test fun confirmedWakeEndsOnlyThisWindowAndKeepsTheNextBedtime() {
        val now = ZonedDateTime.parse("2026-12-13T06:30:00Z")
        val bedtime = now.minusDays(1).withHour(22)
        val start = 22 * 60 + 30
        val end = QuietWake.deadline(start, 420, 60)
        assertEquals(bedtime.toEpochSecond(), QuietWake.windowStart(now, start))
        NotifPrefs.setBool(context, QuietWake.ENABLED, true)
        assertTrue(QuietWake.active(context, now, start, end))
        assertTrue(QuietWake.active(context, now.plusHours(1), start, end))
        assertFalse(QuietWake.active(context, now.plusMinutes(90), start, end))
        NotifPrefs.setLong(context, QuietWake.LAST_WAKE, now.minusMinutes(15).toEpochSecond())
        assertFalse(QuietWake.active(context, now, start, end))
        assertFalse(QuietWake.active(context, now.plusHours(1), start, end))
        assertTrue(QuietWake.active(context, bedtime.plusDays(1), start, end))
        NotifPrefs.setBool(context, QuietWake.ENABLED, false)
        assertTrue(QuietWake.active(context, now, start, end))
    }

    @Test fun wakeLimitWrapsMidnightWithoutReachingTheNextBedtime() {
        assertEquals(420, QuietWake.deadline(1320, 420, 0))
        assertEquals(30, QuietWake.deadline(960, 1410, 60))
        assertEquals(959, QuietWake.deadline(960, 900, 240))
        assertEquals(420, QuietWake.deadline(420, 420, 60))
        val spring = ZonedDateTime.parse("2026-03-29T06:30:00+01:00[Europe/London]")
        assertEquals(ZonedDateTime.parse("2026-03-28T22:00:00Z").toEpochSecond(),
            QuietWake.windowStart(spring, 1320))
    }

    @Test fun incompleteNightBriefWakeAndMissingStrapDataCannotEndQuietHours() {
        val start = 100_000L
        val end = start + 8 * 3600L
        val night = CoreRead.Night(start, end, null, null, null, false, emptyList())
        val samples = listOf(CoreRead.HeartPoint(end + 60, 65.0), CoreRead.HeartPoint(end + 600, 70.0))
        val now = end + 600
        assertNull(QuietWake.confirmedWake(start, now, emptyList()) { _, _ -> samples })
        assertNull(QuietWake.confirmedWake(start, now - 1, listOf(night)) { _, _ -> samples })
        assertNull(QuietWake.confirmedWake(start, now, listOf(night)) { _, _ -> samples.take(1) })
        assertNull(QuietWake.confirmedWake(start, now, listOf(night)) { _, _ -> samples.drop(1) })
        assertNull(QuietWake.confirmedWake(end + 1, now, listOf(night)) { _, _ -> samples })
        assertNull(QuietWake.confirmedWake(start, now, listOf(night, night.copy(endTs = now))) { _, _ -> samples })
        assertEquals(end, QuietWake.confirmedWake(start, now, listOf(night)) { _, _ -> samples })
    }

    @Test fun dndTransitionsUseLocalTimeAndSkipEmptyWindows() {
        val evening = ZonedDateTime.parse("2026-12-12T22:30:00Z")
        val wake = evening.plusDays(1).withHour(7).withMinute(0)
        val start = 22 * 60 + 30
        fun next(now: ZonedDateTime) = QuietHoursDnd.nextBoundary(now, start, 420)
        assertEquals(evening.toInstant().toEpochMilli(), next(evening.minusSeconds(1)))
        assertEquals(wake.toInstant().toEpochMilli(), next(evening))
        assertEquals(evening.plusDays(1).toInstant().toEpochMilli(), next(wake))
        assertNull(QuietHoursDnd.nextBoundary(evening, 420, 420))
    }

    @Test fun dndRechecksOnSummerTimeChanges() {
        val before = ZonedDateTime.parse("2026-03-29T00:55:00Z[Europe/London]")
        val transition = before.plusMinutes(5)
        assertEquals(transition.toInstant().toEpochMilli(), QuietHoursDnd.nextBoundary(before, 90, 420))
        assertEquals(transition.plusHours(5).toInstant().toEpochMilli(), QuietHoursDnd.nextBoundary(transition, 90, 420))
    }
}
