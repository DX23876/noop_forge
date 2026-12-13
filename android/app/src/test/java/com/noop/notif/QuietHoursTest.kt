package com.noop.notif

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.provider.Settings
import com.noop.core.CoreRhythm
import com.noop.ui.NotifPrefs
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

    @Test fun bedtimeLeadDefaultsToThirtyAndOnlyMovesTheStart() {
        assertEquals(30, NotifPrefs.bedtimeLead(context))
        assertEquals(5, NotifPrefs.LEAD_STEP)
        assertEquals(240, NotifPrefs.MAX_LEAD)
        for (lead in 0..240 step 5) {
            NotifPrefs.setInt(context, NotifPrefs.QUIET_LEAD, lead)
            assertEquals(lead, NotifPrefs.bedtimeLead(context))
            val (start, end) = NotifPrefs.withBedtimeLead(15, 420, lead)
            assertEquals(Math.floorMod(15 - lead, 1440), start)
            assertEquals(420, end)
            assertTrue(NotifPrefs.quietAt(start, start, end))
            assertFalse(NotifPrefs.quietAt(end, start, end))
        }
        NotifPrefs.setInt(context, NotifPrefs.QUIET_LEAD, 243)
        assertEquals(240, NotifPrefs.bedtimeLead(context))
        NotifPrefs.setInt(context, NotifPrefs.QUIET_LEAD, -5)
        assertEquals(0, NotifPrefs.bedtimeLead(context))
    }

    @Test fun legacyAndExplicitCustomTimesIgnoreTheLead() {
        assertTrue(NotifPrefs.followsSleep(context))
        NotifPrefs.setInt(context, NotifPrefs.QUIET_START, 1330)
        NotifPrefs.setInt(context, NotifPrefs.QUIET_END, 410)
        assertFalse(NotifPrefs.followsSleep(context))
        assertEquals(1330 to 410, NotifPrefs.alertWindow(context))
        CoreRhythm.setQuietFollowsSleep(context, true)
        assertTrue(NotifPrefs.followsSleep(context))
        CoreRhythm.setQuietFollowsSleep(context, false)
        assertEquals(1330 to 410, NotifPrefs.alertWindow(context))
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
