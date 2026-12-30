package com.noop.notif

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.noop.R
import com.noop.alarm.SmartAlarmBootReceiver
import com.noop.core.CoreDayPlan
import com.noop.core.StudioText
import com.noop.notif.NotificationOpen.opensIdentifier
import com.noop.ui.NoopPrefs
import com.noop.ui.appLaunchIntent
import com.noop.ui.forge.PrivateFormat
import kotlin.concurrent.thread

/**
 * The reminders of what the wearer planned for a day, as iOS `DayPlanReminder`: in their own words at the time they chose, and no
 * voice (`NotificationExemption.dayPlanReminder`). Only the next one is armed; when it comes, the one after it is. Up to when
 * reminders were said is kept, so one the phone was off for still comes while the core finds it of use (`DayPlan.reminders`).
 *
 * Analysis migration required: no.
 */
object DayPlanReminder {
    const val DUE = "com.noop.dayplan.DUE"
    private const val SAID = "dayplan.reminder.said"
    private const val CHANNEL = "noop_day_plan"
    private const val REQUEST = 4_330

    /** Off the main thread: the core opens its store and answers there. */
    fun refreshSoon(context: Context, changed: Boolean = false, done: () -> Unit = {}) {
        val app = context.applicationContext
        thread(name = "day-plan-reminder", isDaemon = true) { try { runCatching { refresh(app, changed) } } finally { done() } }
    }

    /**
     * Says what has come due and arms the next one. [changed]: the wearer has just entered or changed a plan, and a reminder
     * whose time is already over then is not said at once, as on iOS. Blocking.
     */
    @Synchronized
    fun refresh(context: Context, changed: Boolean = false) {
        val prefs = NoopPrefs.of(context)
        val now = System.currentTimeMillis() / 1000
        // The first time there is nothing to catch up on.
        // A clock that ran ahead and was put right must not swallow what lies between.
        val said = if (changed) now else minOf(prefs.getLong(SAID, now), now)
        // Unreadable is not "nothing planned": what is armed stays armed.
        val list = CoreDayPlan.reminders(context, said) ?: return
        val (due, ahead) = split(list, now)
        due.forEach { post(context, it) }
        prefs.edit().putLong(SAID, now).apply()
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val next = ahead.firstOrNull()?.remindAt ?: run { alarms.cancel(pending(context)); return }
        runCatching {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next * 1000, pending(context))
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next * 1000, pending(context))
            }
        }
    }

    /** What is due by [now], and what is still to come. */
    internal fun split(list: List<CoreDayPlan.Occurrence>, now: Long): Pair<List<CoreDayPlan.Occurrence>, List<CoreDayPlan.Occurrence>> =
        list.partition { (it.remindAt ?: Long.MAX_VALUE) <= now }

    private fun pending(context: Context): PendingIntent = PendingIntent.getBroadcast(context, REQUEST,
        Intent(context, SmartAlarmBootReceiver::class.java).setAction(DUE), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    @SuppressLint("MissingPermission") // a revoked permission or a channel that is off is checked at delivery
    private fun post(context: Context, plan: CoreDayPlan.Occurrence) {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel(CHANNEL, StudioText.t("Planned"), NotificationManager.IMPORTANCE_HIGH))
        val tag = "dayplan-${plan.id}"
        val open = PendingIntent.getActivity(context, tag.hashCode(), appLaunchIntent(context).opensIdentifier(tag),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        WristNotifications.post(context, tag, 0, NotificationCompat.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_stat_heart)
            .setContentTitle(plan.title).setContentText(PrivateFormat.time(context, plan.minute)).setContentIntent(open).setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH).setCategory(NotificationCompat.CATEGORY_REMINDER).build())
    }
}
