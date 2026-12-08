package com.noop.notif

import android.annotation.SuppressLint
import android.content.Context
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import com.noop.R
import com.noop.core.CoreRhythm
import com.noop.ui.UpdateStore
import java.util.concurrent.TimeUnit

/**
 * Raises a message from the app's one list (messages page step A) on Android: it lands on the page, and when its
 * priority allows a notification, the day's one budget (`notify.decide` in the core) decides whether it goes out now,
 * waits for the morning (a one-off worker posts it then) or stays on the page only. Twin of the Swift
 * `AppMessageNotifier`. Blocking; call off the main thread. Analysis migration required: no.
 */
object AppMessageNotifier {
    private const val HELD_TAG = "noop-held-message"

    /**
     * Posts [kind] with [numbers] to the page and, when the budget allows, as notification [notifId]. Returns false
     * when the core could not answer, so the caller may keep its old path.
     */
    fun raise(context: Context, kind: String, numbers: Map<String, Number>, notifId: Int): Boolean {
        val posted = UpdateStore.from(context).postMessage(kind, numbers) ?: return false
        val budgetKind = posted.notifyKind ?: return true
        val decision = CoreRhythm.decide(context, budgetKind, posted.id)
        val now = System.currentTimeMillis()
        when {
            decision == null || decision.sends -> deliver(context, kind, posted.title, posted.body, notifId)
            decision.holds && decision.until != null -> {
                val delay = (decision.until * 1000 - now).coerceAtLeast(60_000L)
                val request = OneTimeWorkRequestBuilder<HeldMessageWorker>()
                    .setInitialDelay(delay, TimeUnit.MILLISECONDS)
                    .setInputData(workDataOf("kind" to kind, "title" to posted.title, "body" to posted.body,
                                             "notifId" to notifId))
                    .addTag(HELD_TAG)
                    .build()
                WorkManager.getInstance(context.applicationContext)
                    .enqueueUniqueWork("$HELD_TAG-$kind", ExistingWorkPolicy.REPLACE, request)
            }
        }
        return true
    }

    /** Takes a notification posted for [kind] back, beside its message on the page. */
    fun withdraw(context: Context, kind: String, notifId: Int) {
        UpdateStore.from(context).removeMessages(kind)
        WorkManager.getInstance(context.applicationContext).cancelUniqueWork("$HELD_TAG-$kind")
        runCatching { NotificationManagerCompat.from(context).cancel(notifId) }
    }

    /** Posts the notification itself, on the channel of the message's topic (only the strap has messages yet). */
    @SuppressLint("MissingPermission") // guarded by areNotificationsEnabled() + runCatching
    internal fun deliver(context: Context, kind: String, title: String, body: String, notifId: Int) {
        runCatching {
            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return
            val channel = BatteryAlertNotifier.channel(context)
            val urgent = kind == "battery-critical" || kind == "battery-bedtime"
            val n = NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_stat_heart)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setContentIntent(BatteryAlertNotifier.openIntent(context))
                .setAutoCancel(true)
                .setCategory(NotificationCompat.CATEGORY_STATUS)
                // The channel is IMPORTANCE_HIGH; an urgent message keeps the heads-up, the rest stay quieter.
                .setPriority(if (urgent) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT)
                .build()
            NotificationManagerCompat.from(context).notify(notifId, n)
        }
    }
}

/** Posts a message the budget held for the morning. */
class HeldMessageWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val kind = inputData.getString("kind") ?: return Result.success()
        // Put away or no longer true in the meantime: the message left the page, so the notification stays unsent.
        if (UpdateStore.from(applicationContext).messages.none { it.kind == kind }) return Result.success()
        AppMessageNotifier.deliver(applicationContext, kind, inputData.getString("title") ?: "",
                                   inputData.getString("body") ?: "", inputData.getInt("notifId", 4299))
        return Result.success()
    }
}
