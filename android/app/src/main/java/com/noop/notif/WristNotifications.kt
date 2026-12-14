package com.noop.notif

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationManagerCompat
import com.noop.NoopApplication
import com.noop.ui.BuzzPattern
import com.noop.ui.NotifPrefs

/** NOOP knows the channel at post time. Listener access is only needed for other apps. */
internal object WristNotifications {
    private val main = Handler(Looper.getMainLooper())
    private val repeats = DismissalAlerts(main)

    // App-owned posts can reuse a key after dismissal without a listener removal callback.
    fun dismissBuzzing(): Boolean = repeats.dismissBuzzing(silenceUpdates = false)

    fun post(context: Context, id: Int, notification: Notification) = post(context, null, id, notification)

    @SuppressLint("MissingPermission") // Each sender handles permission to post its phone notification.
    fun post(context: Context, tag: String?, id: Int, notification: Notification) {
        NotificationManagerCompat.from(context).notify(tag, id, notification)
        posted(context, id, notification, tag)
    }

    fun posted(context: Context, id: Int, notification: Notification, tag: String? = null) {
        val app = context.applicationContext as? NoopApplication ?: return
        val channel = notification.channelId ?: return
        if (!NotifPrefs.getBool(app, NotifPrefs.MASTER, false) ||
            !NotifPrefs.channelEnabled(app, app.packageName, channel)) return

        // An update may replace a queued post before Android has made it visible.
        main.post {
            val identity = tag to id
            pending.remove(identity)?.let { main.removeCallbacks(it) }
            val manager = app.getSystemService(NotificationManager::class.java) ?: return@post
            val delivery = object : Runnable {
                private var retries = 2

                override fun run() {
                    val key = activeKey(manager, tag, id, channel)
                    if (key == null && retries-- > 0) {
                        main.postDelayed(this, 250L)
                        return
                    }
                    pending.remove(identity)
                    if (key == null) return
                    val ble = app.ble
                    val dismiss = {
                        if (activeKey(manager, tag, id, channel) == key) manager.cancel(tag, id)
                    }
                    if (NotifPrefs.channelPattern(app, app.packageName, channel) == BuzzPattern.UntilDismissed) {
                        repeats.start(key, eligible = {
                            NotifPrefs.playablePattern(app, app.packageName, channel, ble.state.value, test = false) ==
                                BuzzPattern.UntilDismissed && activeKey(manager, tag, id, channel) == key
                        }, onDismiss = dismiss, buzz = { ble.buzzWristAlert(BuzzPattern.UntilDismissed.loops) })
                    } else {
                        repeats.remove(key)
                        ble.playChannelAlert(app.packageName, channel, onDismiss = dismiss)
                    }
                }
            }
            pending[identity] = delivery
            main.postDelayed(delivery, 100L)
        }
    }

    private val pending = mutableMapOf<Pair<String?, Int>, Runnable>()

    internal fun activeKey(manager: NotificationManager, tag: String?, id: Int, channel: String): String? =
        runCatching {
            manager.activeNotifications.firstOrNull {
                it.id == id && it.tag == tag && it.notification.channelId == channel
            }?.key
        }.getOrNull()
}
