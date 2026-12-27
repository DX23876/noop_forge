package com.noop.ble

import android.Manifest
import android.app.Application
import android.content.Intent
import com.noop.ble.BackgroundReconnect.Decision
import com.noop.ui.NoopPrefs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import java.io.File

/** The strap comes back after a phone restart or an app update without the app being opened (DX23876/noop_forge#192). */
@RunWith(RobolectricTestRunner::class)
class BackgroundReconnectTest {
    private val app: Application get() = RuntimeEnvironment.getApplication()

    @Before fun aConnectedWearer() {
        NoopPrefs.of(app).edit().clear().commit()
        shadowOf(app).grantPermissions(Manifest.permission.BLUETOOTH_CONNECT)
        NoopPrefs.setLastDevice(app, "AA:BB:CC:DD:EE:FF", WhoopModel.WHOOP5_MG)
    }

    @Test fun eachReasonStandsAlone() {
        fun decide(keep: Boolean = true, saved: Boolean = true, gone: Boolean = false, may: Boolean = true) =
            BackgroundReconnect.decide(keep, saved, gone, may)
        assertEquals(Decision.RECONNECT, decide())
        assertEquals(Decision.SWITCHED_OFF, decide(keep = false))
        assertEquals(Decision.NO_STRAP, decide(saved = false))
        assertEquals(Decision.DISCONNECTED_BY_WEARER, decide(gone = true))
        assertEquals(Decision.NOT_ALLOWED, decide(may = false))
    }

    @Test fun aDisconnectHoldsUntilTheNextConnection() {
        assertEquals(Decision.RECONNECT, BackgroundReconnect.decide(app))
        NoopPrefs.setDisconnectedByWearer(app)
        assertEquals(Decision.DISCONNECTED_BY_WEARER, BackgroundReconnect.decide(app))
        NoopPrefs.setLastDevice(app, "AA:BB:CC:DD:EE:FF", WhoopModel.WHOOP5_MG)
        assertEquals(Decision.RECONNECT, BackgroundReconnect.decide(app))
    }

    @Test fun aRestartAndAnUpdateStartTheService() {
        for (action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)) {
            StrapReconnectReceiver().onReceive(app, Intent(action))
            val started = shadowOf(app).nextStartedService
            assertEquals(action, WhoopConnectionService::class.java.name, started?.component?.className)
            assertEquals(action, WhoopConnectionService.ACTION_RESUME, started?.action)
        }
    }

    @Test fun nothingStartsWhenItIsNotWanted() {
        StrapReconnectReceiver().onReceive(app, Intent(Intent.ACTION_TIME_CHANGED))
        assertNull(shadowOf(app).nextStartedService)
        NoopPrefs.setBackgroundConnection(app, false)
        StrapReconnectReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertNull(shadowOf(app).nextStartedService)
    }

    /** The manifest has to name both broadcasts, or the receiver is never asked. */
    @Test fun theReceiverIsRegisteredForBoth() {
        var root = File(System.getProperty("user.dir") ?: ".").canonicalFile
        var manifest: String? = null
        repeat(4) {
            val candidate = File(root, "android/app/src/main/AndroidManifest.xml")
            if (candidate.isFile && manifest == null) manifest = candidate.readText()
            root = root.parentFile ?: root
        }
        val receiver = (manifest ?: error("AndroidManifest.xml not found, this test must not pass by default"))
            .substringAfter("com.noop.ble.StrapReconnectReceiver", "").substringBefore("</receiver>")
        for (action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)) {
            assertTrue(action, BackgroundReconnect.follows(action))
            assertTrue(action, receiver.contains("\"$action\""))
        }
        assertFalse(BackgroundReconnect.follows(null))
    }
}
