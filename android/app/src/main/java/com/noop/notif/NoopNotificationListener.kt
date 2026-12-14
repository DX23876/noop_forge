package com.noop.notif

import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.telecom.TelecomManager
import com.noop.NoopApplication
import com.noop.ui.BuzzPattern
import com.noop.ui.NotifPrefs

/** Mirrors selected channels using notification metadata without reading message or caller text. */
class NoopNotificationListener : NotificationListenerService() {

    private val dismissedAlerts = DismissalAlerts(Handler(Looper.getMainLooper()))

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        dismissedAlerts.remove(sbn.key)
    }

    override fun onListenerDisconnected() {
        dismissedAlerts.clear()
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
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
        val call = n.category == Notification.CATEGORY_CALL
        val incoming = call && n.flags and Notification.FLAG_GROUP_SUMMARY == 0 &&
            (n.fullScreenIntent != null || (!sbn.isOngoing && n.flags and Notification.FLAG_FOREGROUND_SERVICE == 0))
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
        val key = sbn.key
        if (!NotifPrefs.channelEnabled(ctx, app, channelId)) return dismissedAlerts.remove(key)

        val ble = (application as? NoopApplication)?.ble ?: return
        if (NotifPrefs.channelPattern(ctx, app, channelId) == BuzzPattern.UntilDismissed) {
            // A call can reuse the ringing notification for the connected call.
            if (call && !incoming) return dismissedAlerts.remove(key)
            dismissedAlerts.start(key, eligible = {
                NotifPrefs.playablePattern(ctx, app, channelId, ble.state.value, test = false) == BuzzPattern.UntilDismissed
            }, buzz = { ble.buzzWristAlert(BuzzPattern.UntilDismissed.loops) })
        } else {
            dismissedAlerts.remove(key)
            ble.playChannelAlert(app, channelId)
        }
    }
}

/** Callers and the timer run on the main thread. Concurrent posts share one cadence. */
internal class DismissalAlerts(private val handler: Handler) : Runnable {
    private val active = mutableMapOf<String, () -> Boolean>()
    private var emit: (() -> Unit)? = null

    fun start(key: String, eligible: () -> Boolean, buzz: () -> Unit) {
        if (!eligible()) return remove(key)
        val first = active.isEmpty()
        active[key] = eligible
        if (first) {
            emit = buzz
            pulse()
        }
    }

    override fun run() {
        active.entries.removeAll { !it.value() }
        if (active.isEmpty()) clear() else pulse()
    }

    private fun pulse() {
        emit?.invoke()
        handler.postDelayed(this, 8_000L)
    }

    fun remove(key: String) {
        if (active.remove(key) != null && active.isEmpty()) clear()
    }

    fun clear() {
        handler.removeCallbacks(this)
        active.clear()
        emit = null
    }
}
