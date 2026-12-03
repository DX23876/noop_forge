package com.noop.notif

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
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
import com.noop.data.WhoopRepository
import com.noop.ui.AppLanguagePrefs
import com.noop.ui.JOURNAL_DEVICE_ID
import com.noop.ui.NoopPrefs
import com.noop.ui.appLaunchIntent
import com.noop.ui.journalDayKey
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CancellationException

/**
 * The evening journal reminder, as iOS `JournalReminder`: one notification a day at the chosen time (21:00), quiet on
 * a day that already has an answer. Off by default. It fires once and arms the next. Analysis migration required: no.
 */
object JournalReminder {
    private const val ENABLED = "journal.reminder.enabled"
    private const val MINUTES = "journal.reminder.minutes"
    internal const val ID = "journal-daily"

    fun enabled(c: Context) = NoopPrefs.of(c).getBoolean(ENABLED, false)
    fun minutes(c: Context) = NoopPrefs.of(c).getInt(MINUTES, 21 * 60).coerceIn(0, 24 * 60 - 1)

    fun setMinutes(c: Context, minutes: Int) {
        NoopPrefs.of(c).edit().putInt(MINUTES, minutes.coerceIn(0, 24 * 60 - 1)).apply()
        refresh(c)
    }

    /** False when notifications are off for NOOP: nothing is armed that would never arrive. */
    fun setEnabled(c: Context, on: Boolean): Boolean {
        val allowed = !on || NotificationManagerCompat.from(c).areNotificationsEnabled()
        NoopPrefs.of(c).edit().putBoolean(ENABLED, on && allowed).apply()
        refresh(c)
        return allowed
    }

    /** Arms the next firing, or clears it. Safe on launch and after a change. */
    fun refresh(c: Context, now: ZonedDateTime = ZonedDateTime.now(ZoneId.systemDefault())) {
        val manager = runCatching { WorkManager.getInstance(c.applicationContext) }.getOrNull() ?: return
        val next = if (enabled(c)) BodyMeasurementReminder.fallbackNext(now, minutes(c), emptySet()) else null
        if (next == null) { manager.cancelUniqueWork(ID); return }
        val delay = next.toInstant().toEpochMilli() - now.toInstant().toEpochMilli()
        manager.enqueueUniqueWork(ID, ExistingWorkPolicy.REPLACE, OneTimeWorkRequestBuilder<JournalReminderWorker>()
            .setInitialDelay(delay, TimeUnit.MILLISECONDS).build())
    }
}

class JournalReminderWorker(context: Context, parameters: WorkerParameters) : CoroutineWorker(context, parameters) {
    override suspend fun doWork(): Result {
        val context = applicationContext
        if (JournalReminder.enabled(context)) {
            val today = journalDayKey()
            val logged = try {
                WhoopRepository.from(context).journal(JOURNAL_DEVICE_ID, today, today).isNotEmpty()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                // Unreadable is not "nothing logged": no claim about the day, so no notification.
                true
            }
            if (!logged) post(context)
        }
        // Arms the next one a minute on, so this firing is never picked again.
        JournalReminder.refresh(context, ZonedDateTime.now(ZoneId.systemDefault()).plusMinutes(1))
        return Result.success()
    }

    @SuppressLint("MissingPermission") // permission revocation and disabled channels are checked at delivery
    private fun post(context: Context) {
        runCatching {
            val notifications = NotificationManagerCompat.from(context)
            if (!notifications.areNotificationsEnabled()) return
            val localized = AppLanguagePrefs.wrap(context)
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, localized.getString(R.string.journal_reminder_title), NotificationManager.IMPORTANCE_DEFAULT))
            val pending = PendingIntent.getActivity(context, REQUEST, appLaunchIntent(context).putExtra(JournalNavigation.EXTRA, true),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            notifications.notify(JournalReminder.ID, 0, NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_heart)
                .setContentTitle(localized.getString(R.string.journal_reminder_title))
                .setContentText(localized.getString(R.string.journal_reminder_body))
                .setContentIntent(pending).setAutoCancel(true).setCategory(NotificationCompat.CATEGORY_REMINDER).build())
        }
    }

    private companion object {
        const val CHANNEL = "noop_journal"
        const val REQUEST = 4310
    }
}

/** The reminder's tap opens the journal, once, the way `WeightNavigation` opens the weight page. */
object JournalNavigation {
    const val EXTRA = "noop.openJournal"
    val open = kotlinx.coroutines.flow.MutableStateFlow(false)
    fun accept(intent: android.content.Intent?) {
        if (intent?.getBooleanExtra(EXTRA, false) == true) {
            open.value = true
            intent.removeExtra(EXTRA)
        }
    }
}
