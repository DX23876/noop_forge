package com.noop.notif

import android.app.Notification
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.telecom.TelecomManager
import android.util.Log
import com.noop.NoopApplication
import com.noop.ui.BuzzPattern
import com.noop.ui.NotifPrefs

/** Mirrors selected channels using notification metadata without reading message or caller text. */
class NoopNotificationListener : NotificationListenerService() {

    private val ringingSince = mutableMapOf<String, Long>()

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        ringingSince.remove(sbn.key)
        dismissedAlerts.remove(sbn.key)
    }

    override fun onListenerDisconnected() {
        ringingSince.clear()
        dismissedAlerts.clear()
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        ringingSince.clear()
        dismissedAlerts.clear()
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = onNotificationPosted(sbn, null)

    override fun onNotificationPosted(sbn: StatusBarNotification, rankingMap: RankingMap?) {
        val ctx = applicationContext
        if (sbn.packageName == ctx.packageName) return
        val n = sbn.notification ?: return

        if (!NotifPrefs.getBool(ctx, NotifPrefs.MASTER, false)) return dismissedAlerts.clear()

        // Discover every post, including calls, alarms, summaries and ongoing notifications.
        val ranking = Ranking()
        val channel = if (rankingMap?.getRanking(sbn.key, ranking) == true) ranking.channel else null
        val channelId = channel?.id ?: n.channelId.orEmpty()
        val app = sbn.packageName
        val key = sbn.key
        val call = callNotification(n)
        val incoming = call == CallNotification.INCOMING
        val migrateCall = if (incoming) {
            val dialler = runCatching { ctx.getSystemService(TelecomManager::class.java)?.defaultDialerPackage }.getOrNull()
            // If Android cannot identify the dialler, only migrate an unambiguous opt-in.
            if (dialler == null) {
                NotifPrefs.legacyCallsEnabled(ctx, phone = true) && NotifPrefs.legacyCallsEnabled(ctx, phone = false)
            } else NotifPrefs.legacyCallsEnabled(ctx, phone = app == dialler)
        } else false
        val legacyPattern = when {
            migrateCall -> BuzzPattern.UntilDismissed
            n.category == Notification.CATEGORY_ALARM && NotifPrefs.getBool(ctx, "notif.alarmTimer", false) ->
                BuzzPattern.Triple
            else -> null
        }
        NotifPrefs.rememberApp(ctx, app, channelId, channel?.name?.toString(), legacyPattern)
        if (!incoming) {
            val wasRinging = ringingSince.remove(key) != null
            if (call == CallNotification.OTHER_CALL || wasRinging) return dismissedAlerts.remove(key)
        }
        if (!NotifPrefs.channelEnabled(ctx, app, channelId)) return dismissedAlerts.remove(key)

        val ble = (application as? NoopApplication)?.ble ?: return
        val pattern = NotifPrefs.channelPattern(ctx, app, channelId)
        val ringStarted = if (incoming) ringingSince.getOrPut(key, SystemClock::elapsedRealtime) else null
        val dismiss: () -> Unit = {
            try {
                cancelNotification(key)
            } catch (_: SecurityException) {
                Log.w("WristAlerts", "Android denied notification dismissal")
            }
        }
        if (pattern == BuzzPattern.UntilDismissed || (incoming && pattern == BuzzPattern.UntilTapped)) {
            dismissedAlerts.start(key, eligible = {
                (ringStarted == null || SystemClock.elapsedRealtime() - ringStarted < MAX_RING_MS) &&
                    NotifPrefs.playablePattern(ctx, app, channelId, ble.state.value, test = false) == pattern
            }, onDismiss = dismiss, stopOnTap = pattern == BuzzPattern.UntilTapped,
                buzz = { ble.buzzWristAlert(BuzzPattern.UntilDismissed.loops) })
        } else {
            dismissedAlerts.remove(key)
            ble.playChannelAlert(app, channelId, onDismiss = dismiss)
        }
    }

    companion object {
        private const val MAX_RING_MS = 60_000L
        private val dismissedAlerts = DismissalAlerts(Handler(Looper.getMainLooper()))

        internal fun onDoubleTap(dismissAndroidNotification: Boolean): Boolean =
            dismissedAlerts.onDoubleTap(dismissAndroidNotification)
    }
}

internal enum class CallNotification { INCOMING, OTHER_CALL, NON_CALL }

internal fun callNotification(notification: Notification): CallNotification {
    val callType = if (Build.VERSION.SDK_INT >= 34) {
        notification.extras?.getInt(Notification.EXTRA_CALL_TYPE) ?: Notification.CallStyle.CALL_TYPE_UNKNOWN
    } else 0
    if (Build.VERSION.SDK_INT >= 34 && callType == Notification.CallStyle.CALL_TYPE_INCOMING &&
        notification.flags and Notification.FLAG_GROUP_SUMMARY == 0
    ) return CallNotification.INCOMING
    return if (callType != 0 || notification.category == Notification.CATEGORY_CALL) CallNotification.OTHER_CALL
    else CallNotification.NON_CALL
}

/** Concurrent posts share one cadence. The strap callback can dismiss from another thread. */
internal class DismissalAlerts(private val handler: Handler) : Runnable {
    private data class Alert(
        val eligible: () -> Boolean,
        val onDismiss: (() -> Unit)?,
        val stopOnTap: Boolean,
    )

    private val active = mutableMapOf<String, Alert>()
    private val silenced = mutableMapOf<String, () -> Boolean>()
    private var emit: (() -> Unit)? = null

    @Synchronized
    fun start(
        key: String, eligible: () -> Boolean, onDismiss: (() -> Unit)? = null,
        stopOnTap: Boolean = false, buzz: () -> Unit,
    ) {
        silenced.entries.removeAll { !it.value() }
        if (key in silenced) return
        if (!eligible()) return remove(key)
        val first = active.isEmpty()
        active[key] = Alert(eligible, onDismiss, stopOnTap)
        if (first) {
            emit = buzz
            pulse()
        }
    }

    @Synchronized
    override fun run() {
        active.entries.removeAll { !it.value.eligible() }
        if (active.isEmpty()) stopRepeating() else pulse()
    }

    private fun pulse() {
        emit?.invoke()
        handler.postDelayed(this, 8_000L)
    }

    @Synchronized
    fun remove(key: String) {
        silenced.remove(key)
        if (active.remove(key) != null && active.isEmpty()) stopRepeating()
    }

    @Synchronized
    fun onDoubleTap(dismissAndroidNotification: Boolean): Boolean {
        if (active.isEmpty()) return false
        val callbacks = if (dismissAndroidNotification) active.values.mapNotNull { it.onDismiss } else emptyList()
        // Until Dismissed stays active until the listener or the next eligibility check observes removal.
        val stopped = active.entries.removeAll { (key, alert) ->
            if (!alert.stopOnTap) return@removeAll false
            silenced[key] = alert.eligible
            true
        }
        if (active.isEmpty()) stopRepeating()
        if (callbacks.isNotEmpty()) handler.post { callbacks.forEach { it() } }
        return stopped || callbacks.isNotEmpty()
    }

    @Synchronized
    fun clear() {
        silenced.clear()
        stopRepeating()
    }

    private fun stopRepeating() {
        handler.removeCallbacks(this)
        active.clear()
        emit = null
    }
}
