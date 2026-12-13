package com.noop.notif

import android.app.Application
import com.noop.ui.BiofeedbackPrefs
import com.noop.ui.HapticPrefs
import com.noop.ui.NotifPrefs
import java.util.Calendar
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE, application = Application::class)
class WristCueTest {
    private val context get() = RuntimeEnvironment.getApplication()

    @Test
    fun queuedCuesRespectCurrentWearStateAndQuietHoursAtBothBoundaries() {
        fun allowed(hour: Int, worn: Boolean = true) = NotifPrefs.canBuzz(context, worn, Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, 0)
        })
        assertFalse(allowed(12))
        NotifPrefs.setBool(context, NotifPrefs.MASTER, true)
        assertTrue(allowed(12))
        assertFalse(allowed(12, worn = false))
        NotifPrefs.setBool(context, NotifPrefs.WORN, false)
        assertTrue(allowed(12, worn = false))
        NotifPrefs.setInt(context, NotifPrefs.QUIET_START, 22 * 60)
        NotifPrefs.setInt(context, NotifPrefs.QUIET_END, 7 * 60)
        NotifPrefs.setBool(context, NotifPrefs.QUIET, true)
        assertTrue(allowed(21))
        assertFalse(allowed(22))
        assertFalse(allowed(0, worn = false))
        assertFalse(allowed(6))
        assertTrue(allowed(7))
        NotifPrefs.setBool(context, NotifPrefs.QUIET, false)
        assertTrue(allowed(22))
        NotifPrefs.setBool(context, NotifPrefs.MASTER, false)
        assertFalse(allowed(12, worn = false))
    }

    @Test
    fun targetZoneIsIndependentOfWorkoutCuesAndRespectsQuietHours() {
        assertTrue(HapticPrefs.enabled(context, HapticPrefs.TARGET_ZONE))
        HapticPrefs.setEnabled(context, HapticPrefs.WORKOUT, true)
        HapticPrefs.setEnabled(context, HapticPrefs.TARGET_ZONE, false)
        assertFalse(HapticPrefs.enabled(context, HapticPrefs.TARGET_ZONE))
        assertTrue(HapticPrefs.enabled(context, HapticPrefs.WORKOUT))
        HapticPrefs.setEnabled(context, HapticPrefs.TARGET_ZONE, true)
        NotifPrefs.setBool(context, NotifPrefs.MASTER, true)
        NotifPrefs.setInt(context, NotifPrefs.QUIET_START, 22 * 60)
        NotifPrefs.setInt(context, NotifPrefs.QUIET_END, 7 * 60)
        NotifPrefs.setBool(context, NotifPrefs.QUIET, true)
        fun allowed(hour: Int) = NotifPrefs.canBuzz(context, true,
            Calendar.getInstance().apply { set(Calendar.HOUR_OF_DAY, hour) }, HapticPrefs.TARGET_ZONE)
        assertFalse(allowed(23))
        assertTrue(allowed(12))
        NotifPrefs.setBool(context, NotifPrefs.MASTER, false)
        assertFalse(allowed(12))
    }

    @Test
    fun trainingAndBreathingBypassQuietHoursAndStillRequireMasterAndWearPermission() {
        val midnight = Calendar.getInstance().apply { set(Calendar.HOUR_OF_DAY, 0) }
        NotifPrefs.setInt(context, NotifPrefs.QUIET_START, 22 * 60)
        NotifPrefs.setInt(context, NotifPrefs.QUIET_END, 7 * 60)
        NotifPrefs.setBool(context, NotifPrefs.QUIET, true)
        for (gate in listOf(HapticPrefs.BREATHING, HapticPrefs.INTERVALS, HapticPrefs.LIVE_SESSION, HapticPrefs.WORKOUT)) {
            NotifPrefs.setBool(context, NotifPrefs.MASTER, false)
            assertFalse(NotifPrefs.canBuzz(context, true, midnight, gate))
            NotifPrefs.setBool(context, NotifPrefs.MASTER, true)
            assertTrue(NotifPrefs.canBuzz(context, true, midnight, gate))
            NotifPrefs.setBool(context, NotifPrefs.WORN, true)
            assertFalse(NotifPrefs.canBuzz(context, false, midnight, gate))
            NotifPrefs.setBool(context, NotifPrefs.WORN, false)
            assertTrue(NotifPrefs.canBuzz(context, false, midnight, gate))
        }
        assertFalse(NotifPrefs.canBuzz(context, true, midnight, "unknown"))
        assertFalse(NotifPrefs.canBuzz(context, true, midnight))
    }

    @Test
    fun automaticStressNotificationsAreIndependentOfWristSettings() {
        HapticPrefs.setEnabled(context, HapticPrefs.BREATHING, false)
        HapticPrefs.setEnabled(context, HapticPrefs.INTERVALS, true)
        val id = StressCheckInNotifier.CHANNEL_ID
        BiofeedbackPrefs.setCheckInEnabled(context, true)
        assertTrue(id in NoopWristChannels.hidden(context))
        BiofeedbackPrefs.setAutoNudge(context, true)
        assertFalse(id in NoopWristChannels.hidden(context))
        assertFalse(NotifPrefs.channelEnabled(context, context.packageName, id))
        for (master in listOf(false, true)) {
            NotifPrefs.setBool(context, NotifPrefs.MASTER, master)
            NotifPrefs.setBool(context, NotifPrefs.QUIET, true)
            val config = BiofeedbackPrefs.stressConfig(context)
            assertTrue(config.enabled)
            assertTrue(config.autoNudge)
            assertFalse(config.quietHoursEnabled)
        }
        BiofeedbackPrefs.setCheckInEnabled(context, false)
        assertFalse(BiofeedbackPrefs.autoNudge(context))
        assertTrue(id in NoopWristChannels.hidden(context))
        assertFalse(HapticPrefs.enabled(context, HapticPrefs.BREATHING))
        assertTrue(HapticPrefs.enabled(context, HapticPrefs.INTERVALS))
    }
}
