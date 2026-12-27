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
import com.noop.core.CoreMedications
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.notif.NotificationOpen.opensIdentifier
import com.noop.ui.NoopPrefs
import com.noop.ui.appLaunchIntent
import kotlin.concurrent.thread
import org.json.JSONArray

/**
 * The reminder of the medication plan, as iOS `MedicationReminder`: one notification for every moment something is open, planned from
 * the core's one list. Its words never name a medicine, and it is no voice (`NotificationExemption.medicationReminder`): the wearer set
 * the time, so the dial never silences it. An open dose is said once and not repeated.
 *
 * Only the next one is armed, as an exact alarm where the phone allows it; when it comes, the one after it is armed. What was armed
 * stays noted until it was said, so one the phone slept through or was off for comes late instead of never.
 *
 * Analysis migration required: no.
 */
object MedicationReminder {
    const val DUE = "com.noop.medication.DUE"
    private const val SWITCH = "extras.medication"
    private const val AT = "medication.reminder.at"
    private const val DAY = "medication.reminder.day"
    private const val MINUTE = "medication.reminder.minute"
    private const val TITLE = "medication.reminder.title"
    private const val BODY = "medication.reminder.body"
    private const val CHANNEL = "noop_medication"
    private const val TAG = "medication-0"
    private const val REQUEST = 4_320

    /** Off the main thread: the core opens its store and answers there. */
    fun refreshSoon(context: Context, done: () -> Unit = {}) {
        val app = context.applicationContext
        thread(name = "medication-reminder", isDaemon = true) { try { runCatching { refresh(app) } } finally { done() } }
    }

    /** Says what has come due and arms the next one. Blocking. */
    @Synchronized
    fun refresh(context: Context) {
        val prefs = NoopPrefs.of(context)
        val on = prefs.getBoolean(SWITCH, false)
        // The core hears what the switch says: off, the journal asks for its medicines again. Nobody who never used it wakes the store.
        if (!on && !prefs.contains(SWITCH)) return
        CoreMedications.setOn(context, on)
        // Unreadable is not "nothing planned": what is armed stays armed.
        val days = CoreMedications.daysNow(context, 2).rows ?: return
        val list = CoreMedications.reminders(context).rows ?: return
        val now = System.currentTimeMillis() / 1000

        val at = prefs.getLong(AT, 0L)
        if (on && at in 1..now && isDue(days, prefs.getString(DAY, null), prefs.getInt(MINUTE, -1))) {
            post(context, prefs.getString(TITLE, null), prefs.getString(BODY, null))
        } else if (!on || !anyDue(days)) {
            // A notification that asks for nothing any more goes.
            NotificationManagerCompat.from(context).cancel(TAG, 0)
        }

        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val next = list.optJSONObject(0)?.takeIf { on }
        val reminder = next?.optJSONObject("reminder")
        if (next == null || reminder == null) {
            prefs.edit().remove(AT).remove(DAY).remove(MINUTE).remove(TITLE).remove(BODY).apply()
            alarms.cancel(pending(context))
            return
        }
        val then = reminder.getLong("at")
        prefs.edit().putLong(AT, then).putString(DAY, reminder.str("day")).putInt(MINUTE, reminder.getInt("minute"))
            .putString(TITLE, next.str("title")).putString(BODY, next.str("body")).apply()
        runCatching {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, then * 1000, pending(context))
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, then * 1000, pending(context))
            }
        }
    }

    internal fun isDue(days: JSONArray, day: String?, minute: Int): Boolean = open(days) { d, dose -> d == day && dose == minute }

    internal fun anyDue(days: JSONArray): Boolean = open(days) { _, _ -> true }

    private fun open(days: JSONArray, matches: (String, Int) -> Boolean): Boolean = (0 until days.length()).any { i ->
        val day = days.getJSONObject(i)
        val doses = day.getJSONArray("doses")
        (0 until doses.length()).any { doses.getJSONObject(it).run { getBoolean("isDue") && matches(day.getString("day"), getInt("minute")) } }
    }

    private fun pending(context: Context): PendingIntent = PendingIntent.getBroadcast(context, REQUEST,
        Intent(context, SmartAlarmBootReceiver::class.java).setAction(DUE), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    @SuppressLint("MissingPermission") // a revoked permission or a channel that is off is checked at delivery
    private fun post(context: Context, title: String?, body: String?) {
        if (title == null || body == null || !NotificationManagerCompat.from(context).areNotificationsEnabled()) return
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel(CHANNEL, StudioText.t("Medication"), NotificationManager.IMPORTANCE_HIGH))
        val open = PendingIntent.getActivity(context, REQUEST, appLaunchIntent(context).opensIdentifier(TAG),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        WristNotifications.post(context, TAG, 0, NotificationCompat.Builder(context, CHANNEL).setSmallIcon(R.drawable.ic_stat_heart)
            .setContentTitle(title).setContentText(body).setContentIntent(open).setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH).setCategory(NotificationCompat.CATEGORY_REMINDER).build())
    }
}
