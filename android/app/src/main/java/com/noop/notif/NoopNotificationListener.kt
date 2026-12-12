package com.noop.notif

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import com.noop.NoopApplication
import com.noop.ui.NotifPrefs

/** Mirrors selected notification channels using only the posting package and channel metadata. */
class NoopNotificationListener : NotificationListenerService() {

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        WristAlertAccess.reconcile(applicationContext)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = onNotificationPosted(sbn, null)

    override fun onNotificationPosted(sbn: StatusBarNotification, rankingMap: RankingMap?) {
        val ctx = applicationContext
        val n = sbn.notification ?: return

        if (!NotifPrefs.getBool(ctx, NotifPrefs.MASTER, false)) return

        // Discover every post, including calls, alarms, summaries and ongoing notifications.
        val ranking = Ranking()
        val channel = if (rankingMap?.getRanking(sbn.key, ranking) == true) ranking.channel else null
        val channelId = channel?.id ?: n.channelId.orEmpty()
        NotifPrefs.rememberApp(ctx, sbn.packageName, channelId, channel?.name?.toString())
        // Avoid initialising the process-wide BLE client for an unselected channel.
        if (!NotifPrefs.channelEnabled(ctx, sbn.packageName, channelId)) return

        val ble = (application as? NoopApplication)?.ble ?: return
        ble.playChannelAlert(sbn.packageName, channelId)
    }
}
