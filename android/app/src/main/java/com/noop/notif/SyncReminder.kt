package com.noop.notif

import com.noop.notif.NotificationOpen.opensVoice
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.noop.R
import com.noop.core.CoreMath
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import com.noop.ui.appLaunchIntent
import java.util.concurrent.TimeUnit
import org.json.JSONObject

/**
 * The silent "strap not synced" reminder, as iOS `SyncReminder`: one pending notification, moved ahead at every
 * finished sync and whenever the app comes to the front or leaves it, so it shows only once syncing has stopped. When
 * it is due is the core's (`sync.reminder`, `SyncReminderPolicy`). Off by default. Analysis migration required: no.
 */
object SyncReminder {
    internal const val ENABLED = "behavior.syncReminder"
    internal const val ID = "sync-reminder"
    /** Its identifier in the core's plan (`SyncReminderPolicy.identifier`). */
    private const val NOTICE = "noop.syncReminder"

    fun enabled(context: Context): Boolean = NoopPrefs.of(context).getBoolean(ENABLED, false)

    fun setEnabled(context: Context, on: Boolean) {
        NoopPrefs.of(context).edit().putBoolean(ENABLED, on).apply()
        rearmSoon(context)
    }

    /** Off the main thread: the core answers and WorkManager writes. */
    fun rearmSoon(context: Context) {
        val app = context.applicationContext
        kotlin.concurrent.thread(name = "sync-reminder", isDaemon = true) { runCatching { rearm(app) } }
    }

    /** Moves the one pending reminder ahead, or withdraws it. Blocking. */
    fun rearm(context: Context, nowMs: Long = System.currentTimeMillis()) {
        val manager = runCatching { WorkManager.getInstance(context.applicationContext) }.getOrNull() ?: return
        val args = JSONObject().put("enabled", enabled(context)).put("now", nowMs / 1000L)
        // Never synced: nothing to remind about.
        lastSync(context)?.let { args.put("lastSyncedAt", it) }
        // No answer (the core is not up yet) is no reason to withdraw a reminder that stands.
        val fireAt = (CoreMath.call("sync.reminder", args) ?: return).optLong("fireAt", 0L)
        if (fireAt <= 0L) {
            manager.cancelUniqueWork(ID)
            NoticeSpacing.forget(context, NOTICE)
            return
        }
        val comesAt = NoticeSpacing.place(context, NOTICE, fireAt, nowMs / 1000L)
        manager.enqueueUniqueWork(ID, ExistingWorkPolicy.REPLACE, OneTimeWorkRequestBuilder<SyncReminderWorker>()
            .setInitialDelay((comesAt * 1000L - nowMs).coerceAtLeast(0L), TimeUnit.MILLISECONDS).build())
    }

    /** The app is in front: a reminder already shown describes a gap that is over. */
    fun clearShown(context: Context) {
        runCatching { NotificationManagerCompat.from(context).cancel(ID, 0) }
    }

    private fun lastSync(context: Context): Long? {
        val own = NoopPrefs.lastSyncAtFor(context, NoopPrefs.lastDevice(context)?.first)
        return own.takeIf { it > 0L } ?: NoopPrefs.lastSyncAt(context).takeIf { it > 0L }
    }
}

class SyncReminderWorker(context: Context, parameters: WorkerParameters) : CoroutineWorker(context, parameters) {
    override suspend fun doWork(): Result {
        if (SyncReminder.enabled(applicationContext)) post(applicationContext)
        return Result.success()
    }

    @SuppressLint("MissingPermission") // permission revocation and disabled channels are checked at delivery
    private fun post(context: Context) {
        runCatching {
            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return
            // The dial, a pause and its own switch govern it (`ConversationGate`), asked when it fires.
            val answer = ConversationGate.voice("sync-reminder", "sync.${System.currentTimeMillis() / 1000L}")
            if (!answer.speak) return
            val title = StudioText.t("Strap not synced")
            val body = StudioText.t("Forge hasn't synced your strap in the last 3 hours. Open Forge to resume syncing.")
            val channel = ConversationGate.stageChannel(context, CHANNEL, title, answer)
            val open = PendingIntent.getActivity(context, REQUEST, appLaunchIntent(context).opensVoice("sync-reminder"),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            // Straight to the phone, never to the wrist: the strap it speaks about is the one out of reach.
            NotificationManagerCompat.from(context).notify(SyncReminder.ID, 0, NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_stat_heart).setContentTitle(title).setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setContentIntent(open).setAutoCancel(true).setCategory(NotificationCompat.CATEGORY_REMINDER)
                .stage(answer).build())
        }
    }

    private companion object {
        const val CHANNEL = "noop_sync_reminder"
        const val REQUEST = 4311
    }
}
