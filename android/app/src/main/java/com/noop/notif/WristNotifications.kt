package com.noop.notif

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationManagerCompat
import com.noop.NoopApplication

/** NOOP knows the channel at post time. Listener access is only needed for other apps. */
internal object WristNotifications {
    private val main = Handler(Looper.getMainLooper())

    private val index = OwnNotificationIndex(main)

    fun listenerConnected(connected: Boolean) = index.listenerConnected(connected)

    fun observed(post: StatusBarNotification) = index.posted(post)

    fun removed(post: StatusBarNotification) {
        // A replacement may already be queued while Android reports the older removal.
        // The queued delivery checks presence again before it can buzz.
        if (index.removed(post)) ownAlerts?.remove(post.ownKey())
    }

    private fun onMain(action: () -> Unit) {
        if (Looper.myLooper() == main.looper) action() else main.post { action() }
    }

    /** A denied phone banner must not silence an independently enabled wrist nudge. */
    fun nudge(
        context: Context, id: Int, notification: Notification,
        wristOnly: (String) -> Unit = { channel ->
            val app = context.applicationContext as? NoopApplication
            if (app != null) onMain {
                val key = AlertKey(AlertSource.Own, id.toString())
                forget(key)
                ownAlerts = app.ble.wristAlerts
                app.ble.playChannelAlert(app.packageName, channel, key = key, fresh = true)
            }
        },
    ) {
        val channel = notification.channelId ?: return
        val manager = context.getSystemService(NotificationManager::class.java)
        try {
            if (manager != null && manager.areNotificationsEnabled() &&
                manager.getNotificationChannel(channel)?.importance != NotificationManager.IMPORTANCE_NONE) {
                post(context, id, notification)
                return
            }
        } catch (_: SecurityException) {
            // Permission may change between the check and the Android post.
        }
        wristOnly(channel)
    }

    fun post(context: Context, id: Int, notification: Notification) = post(context, null, id, notification)

    @SuppressLint("MissingPermission") // Each sender handles permission to post its phone notification.
    fun post(context: Context, tag: String?, id: Int, notification: Notification) {
        NotificationManagerCompat.from(context).notify(tag, id, notification)
        posted(context, id, notification, tag)
    }

    fun posted(context: Context, id: Int, notification: Notification, tag: String? = null) {
        val app = context.applicationContext as? NoopApplication ?: return
        val channel = notification.channelId ?: return
        val identity = AlertKey(AlertSource.Own, id.toString(), tag)
        val updating = notification.flags and
            (Notification.FLAG_ONGOING_EVENT or Notification.FLAG_FOREGROUND_SERVICE) != 0
        onMain {
            // Retire the previous reminder before waiting for Android to publish its replacement.
            // Service and progress updates keep their original timer and silenced state.
            if (!WristAlertPolicy.enabled(app, app.packageName, channel)) return@onMain forget(identity)
            if (updating) {
                pending.remove(identity)?.let { main.removeCallbacks(it) }
                index.invalidate(identity, replacing = true)
            } else forget(identity, replacing = true)
            val manager = app.getSystemService(NotificationManager::class.java) ?: return@onMain
            val delivery = object : Runnable {
                private var retries = 2

                override fun run() {
                    val post = index.find(manager, identity)?.takeIf { it.channel == channel }
                    if (post == null && retries-- > 0) {
                        main.postDelayed(this, 250L)
                        return
                    }
                    pending.remove(identity)
                    if (post == null) {
                        ownAlerts?.remove(identity)
                        return
                    }
                    ownAlerts = app.ble.wristAlerts
                    app.ble.playChannelAlert(app.packageName, channel, key = identity, fresh = !updating,
                        present = {
                            val current = index.find(manager, identity)
                            if (updating) current?.key == post.key && current.channel == channel
                            else current == post
                        },
                        dismiss = { cancel(app, id, tag) })
                }
            }
            pending[identity] = delivery
            main.postDelayed(delivery, 100L)
        }
    }

    // Avoid creating the process BLE client just to clear a phone reminder.
    private var ownAlerts: WristAlertRepeater? = null
    private val pending = mutableMapOf<AlertKey, Runnable>()

    fun cancel(context: Context, id: Int, tag: String? = null) {
        NotificationManagerCompat.from(context).cancel(tag, id)
        onMain { forget(AlertKey(AlertSource.Own, id.toString(), tag)) }
    }

    private fun forget(key: AlertKey, replacing: Boolean = false) {
        index.invalidate(key, replacing)
        pending.remove(key)?.let { main.removeCallbacks(it) }
        ownAlerts?.remove(key)
    }

    /** Older builds posted these IDs without tags. Leave unrelated alerts sharing their IDs alone. */
    fun cancelChannel(context: Context, channel: String, vararg ids: Int) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val legacy = runCatching { manager?.activeNotifications }.getOrNull().orEmpty()
        for (id in ids) cancel(context, id, channel)
        for (post in legacy) {
            if (post.tag == null && post.id in ids && post.notification.channelId == channel) {
                cancel(context, post.id)
            }
        }
    }
}
