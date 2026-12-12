package com.noop.notif

import android.app.Application
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import com.noop.ui.NotifPrefs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE, application = Application::class)
class WristAlertAccessTest {
    private val context get() = RuntimeEnvironment.getApplication()
    private val listener get() = ComponentName(context, NoopNotificationListener::class.java)
    private val enabled get() = NotifPrefs.getBool(context, NotifPrefs.MASTER, false)

    private fun grant(value: Boolean) {
        shadowOf(context.getSystemService(NotificationManager::class.java)!!)
            .setNotificationListenerAccessGranted(listener, value)
    }

    @Test
    fun absentOrDeniedAccessLeavesMasterOffUntilGrantIsConfirmed() {
        grant(false)
        assertFalse(WristAlertAccess.setEnabled(context, true))
        assertFalse(enabled)
        WristAlertAccess.setEnabled(context, true)
        assertFalse(enabled)
        grant(true)
        assertTrue(WristAlertAccess.setEnabled(context, true))
        assertTrue(enabled)
    }

    @Test
    fun revocationClearsSavedMasterAndUpdatesObserversWithoutErasingChannels() {
        grant(true)
        WristAlertAccess.setEnabled(context, true)
        NotifPrefs.rememberApp(context, "example", "news")
        NotifPrefs.setChannelEnabled(context, "example", "news", true)
        val changes = mutableListOf<Boolean>()
        val stop = NotifPrefs.observeMaster(context) { changes.add(it) }
        try {
            grant(false)
            WristAlertAccess.reconcile(context)
            assertFalse(enabled)
            grant(true)
            WristAlertAccess.reconcile(context)
            assertEquals(listOf(true, false), changes)
            assertFalse(enabled)
            assertTrue(NotifPrefs.channelEnabled(context, "example", "news"))
        } finally {
            stop()
        }
    }

    @Test
    fun listenerDisconnectOnlyDisablesAlertsWhenAccessIsLost() {
        val service = Robolectric.buildService(NoopNotificationListener::class.java).create()
        try {
            grant(true)
            WristAlertAccess.setEnabled(context, true)
            service.get().onListenerDisconnected()
            assertTrue(enabled)
            grant(false)
            service.get().onListenerDisconnected()
            assertFalse(enabled)
        } finally {
            service.destroy()
        }
    }

    @Test
    fun phoneReportNotificationsAndWristAccessAreIndependent() {
        ReportAnswerNotifier.setOn(context, true)
        grant(false)
        assertFalse(WristAlertAccess.setEnabled(context, true))
        assertTrue(ReportAnswerNotifier.isOn(context))
        grant(true)
        WristAlertAccess.setEnabled(context, true)
        ReportAnswerNotifier.setOn(context, false)
        assertTrue(enabled)
        grant(false)
        WristAlertAccess.reconcile(context)
        assertFalse(ReportAnswerNotifier.isOn(context))
    }

    @Test
    fun manualOffStaysOffEvenWhenAccessIsGranted() {
        grant(true)
        WristAlertAccess.setEnabled(context, true)
        WristAlertAccess.setEnabled(context, false)
        WristAlertAccess.reconcile(context)
        assertFalse(enabled)
    }

    @Test
    fun opensTheListenerDetailsAndFallsBackToTheListWhenUnavailable() {
        val intents = mutableListOf<Intent>()
        assertTrue(WristAlertAccess.openSettings(context) {
            intents.add(it)
            if (intents.size == 1) throw ActivityNotFoundException()
        })
        assertEquals(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS, intents.first().action)
        assertEquals(listener.flattenToString(),
            intents.first().getStringExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME))
        assertEquals(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS, intents.last().action)
        assertEquals(2, intents.size)
    }

    @Test
    fun unavailableSettingsLeaveAlertsOff() {
        assertFalse(WristAlertAccess.openSettings(context) { throw SecurityException() })
        assertFalse(enabled)
    }
}
