package com.noop.ble

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import com.noop.NoopApplication
import com.noop.notif.SmartAlarmNotifier
import com.noop.ui.NoopPrefs
import com.noop.ui.reconcileStrapAlarmFromSettings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * "Keep connected in the background" after the phone restarted or the app was updated (DX23876/noop_forge#192). Both end
 * the process and [WhoopConnectionService] with it, and until the wearer opened the app nothing brought them back.
 */
object BackgroundReconnect {

    enum class Decision {
        /** Start the service; it waits for the strap, and for Bluetooth when that is still off. */
        RECONNECT,
        /** The wearer switched the background connection off. */
        SWITCHED_OFF,
        /** No strap has connected on this phone yet. */
        NO_STRAP,
        /** The wearer tapped Disconnect and has not connected since. */
        DISCONNECTED_BY_WEARER,
        /** Android would refuse both the service and the connection. */
        NOT_ALLOWED,
    }

    /** Whether the connection comes back with no page open. Bluetooth being off is no reason against it. */
    fun decide(keepConnected: Boolean, hasSavedStrap: Boolean, disconnectedByWearer: Boolean, mayConnect: Boolean): Decision =
        when {
            !keepConnected -> Decision.SWITCHED_OFF
            !hasSavedStrap -> Decision.NO_STRAP
            disconnectedByWearer -> Decision.DISCONNECTED_BY_WEARER
            !mayConnect -> Decision.NOT_ALLOWED
            else -> Decision.RECONNECT
        }

    fun decide(context: Context): Decision = decide(
        keepConnected = NoopPrefs.backgroundConnection(context),
        hasSavedStrap = NoopPrefs.lastDevice(context) != null,
        disconnectedByWearer = NoopPrefs.disconnectedByWearer(context),
        mayConnect = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED,
    )

    /** Whether [action] is one of the broadcasts after which the connection has to be brought back. */
    fun follows(action: String?): Boolean = action in RESTARTS

    private val RESTARTS = setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                                 "android.intent.action.QUICKBOOT_POWERON", "com.htc.intent.action.QUICKBOOT_POWERON")

    /** Hands the client what the wearer chose for the link: the stream that stays on for heart rate variability and the
     *  power saving switches. The app does the same when it opens. */
    fun applyStoredLinkSettings(context: Context, ble: WhoopBleClient) {
        ble.setKeepStreamForData(NoopPrefs.continuousHrv(context) && NoopPrefs.backgroundConnection(context))
        applyPowerSaving(context, ble)
    }

    /** Push the persisted BLE-behaviour prefs to the client. The #477 Power-saving levers: the
     *  offload-cadence stretch uses the battery-% threshold (0 = off when the master is off); the HRV pause
     *  is its own Battery-Saver toggle. Also pushes the independent #533 "Faster history sync" experiment
     *  (its own toggle, NOT gated on the Power-saving master: it is a sync-speed lever, not a power-saving one). */
    fun applyPowerSaving(context: Context, ble: WhoopBleClient) {
        val on = NoopPrefs.powerSaving(context)
        // #533: behind the experimental toggle the priority rises to HIGH for the bounded offload burst (faster
        // backlog drain). Live HR does not raise it (see WhoopBleClient.escalateForLiveHr): realtimeArmed covers the
        // overnight capture window, which would otherwise hold HIGH for hours.
        // #477/#1005: the idle LOW_POWER half reads its pref; 0 by default, so nothing changes for anyone who has
        // not deliberately set it.
        ble.setConnectionPriorityManagement(
            enabled = NoopPrefs.fastHistorySync(context),
            idleThrottleBatteryPct = NoopPrefs.idleThrottleBatteryPct(context),
        )
        // #533: the second, orthogonal sync-speed lever — prefer LE 2M around the offload burst. Also
        // independent of the Power-saving master, and its own toggle so a field report can tell the two
        // apart (they have opposite battery profiles). No-op unless on.
        ble.setFastLinkPhy(NoopPrefs.fastLinkPhy(context))
        // Low refresh is a sub-option too: only in effect while the master is on. Unlike the levers
        // around it, it is NOT battery-gated once chosen — it moves the BASE cadence to hourly.
        ble.setLowRefreshMode(on && NoopPrefs.lowRefresh(context))
        ble.setLowBatteryOffloadThrottle(if (on) NoopPrefs.powerSavingBatteryPct(context) else 0)
        // HRV pause is a sub-option: only effective while the master is on (defaults on when it is), and
        // now battery-%-aware like the offload lever — pass the same threshold.
        ble.setPauseCaptureOnPowerSave(
            on && NoopPrefs.pauseHrvOnPowerSave(context),
            NoopPrefs.powerSavingBatteryPct(context),
        )
    }

    /**
     * The strap's alarm without a page open. It holds one moment, so once it rang the next day's has to go out, and a
     * write Bluetooth dropped goes out again; the app wires both when it opens and then takes these over.
     */
    fun wireAlarm(app: NoopApplication) {
        val ble = app.ble
        val again = {
            CoroutineScope(SupervisorJob() + Dispatchers.Main).launch {
                runCatching { reconcileStrapAlarmFromSettings(app, ble) }
            }
            Unit
        }
        if (ble.onSmartAlarmFired == null) {
            ble.onSmartAlarmFired = {
                SmartAlarmNotifier.onFired(app)
                again()
            }
        }
        if (ble.onAlarmWriteDropped == null) ble.onAlarmWriteDropped = again
    }
}

/**
 * The phone restarted (after the first unlock, when Android delivers it) or the app was updated. Android allows a service
 * of the connected device kind to start from exactly these broadcasts, for a few seconds, so it starts right here and
 * asks the stored values afterwards ([WhoopConnectionService.resume]).
 */
class StrapReconnectReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (!BackgroundReconnect.follows(intent?.action)) return
        if (BackgroundReconnect.decide(context) == BackgroundReconnect.Decision.RECONNECT) {
            WhoopConnectionService.resume(context)
        }
    }
}
