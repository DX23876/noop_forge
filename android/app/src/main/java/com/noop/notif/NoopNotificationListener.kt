package com.noop.notif

import android.app.Notification
import android.content.Context
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import com.noop.NoopApplication

/** Mirrors selected channels using notification metadata without reading message or caller text. */
class NoopNotificationListener : NotificationListenerService() {

    private var alerts: WristAlertRepeater? = null
    private val ringingKeys = mutableSetOf<String>()

    override fun onListenerConnected() {
        super.onListenerConnected()
        WristNotifications.listenerConnected(true)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (sbn.packageName == packageName) return WristNotifications.removed(sbn)
        ringingKeys.remove(sbn.key)
        alerts?.remove(AlertKey(AlertSource.External, sbn.key))
    }

    override fun onListenerDisconnected() {
        WristNotifications.listenerConnected(false)
        ringingKeys.clear()
        alerts?.clear(AlertSource.External)
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        WristNotifications.listenerConnected(false)
        ringingKeys.clear()
        alerts?.clear(AlertSource.External)
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = onNotificationPosted(sbn, null)

    override fun onNotificationPosted(sbn: StatusBarNotification, rankingMap: RankingMap?) {
        val ctx = applicationContext
        if (sbn.packageName == ctx.packageName) return WristNotifications.observed(sbn)
        val n = sbn.notification ?: return

        if (!NotifPrefs.getBool(ctx, NotifPrefs.MASTER, false)) {
            ringingKeys.clear()
            alerts?.clear(AlertSource.External)
            return
        }

        // Discover every post, including calls, alarms, summaries and ongoing notifications.
        val ranking = Ranking()
        val channel = if (rankingMap?.getRanking(sbn.key, ranking) == true) ranking.channel else null
        val channelId = channel?.id ?: n.channelId.orEmpty()
        val app = sbn.packageName
        val key = AlertKey(AlertSource.External, sbn.key)
        val call = callNotification(n)
        val incoming = call == CallNotification.INCOMING
        // An answered call may reuse the ringing key even on a different channel.
        if (!incoming && ringingKeys.remove(sbn.key)) alerts?.remove(key)
        discoverChannel(ctx, app, channelId, channel?.name?.toString(), n, call)
        val ble = (application as? NoopApplication)?.ble ?: return
        alerts = ble.wristAlerts
        if (incoming) ringingKeys.add(sbn.key)
        ble.playChannelAlert(app, channelId, key = key, dismiss = {
            try {
                cancelNotification(key.id)
            } catch (_: SecurityException) {
                Log.w("WristAlerts", "Android denied notification dismissal")
            }
        })
    }
}

internal fun discoverChannel(
    ctx: Context, app: String, channelId: String, channelName: String?,
    n: Notification, call: CallNotification,
) {
    val legacyPattern = NotificationMigration.inheritedPattern(ctx, app, n, call)
    NotifPrefs.rememberApp(ctx, app, channelId, channelName, legacyPattern)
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
