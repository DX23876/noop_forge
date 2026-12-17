package com.noop.notif

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import com.noop.alarm.SmartAlarmReceiver
import com.noop.ble.LiveState
import com.noop.ui.HapticPrefs
import com.noop.ui.NoopPrefs
import java.time.ZonedDateTime
import java.util.Calendar

internal object WristAlertPolicy {
    /** Watch eligibility only while there is a repeat timer, including long delays between pulses. */
    fun observeEligibility(context: Context, invalidate: () -> Unit): () -> Unit {
        val app = context.applicationContext
        val prefs = NotifPrefs.prefs(app)
        val settings = NoopPrefs.of(app)
        val handler = Handler(Looper.getMainLooper())
        var watching = true
        val boundary = object : Runnable {
            fun schedule() {
                handler.removeCallbacks(this)
                if (!watching || !prefs.getBoolean(NotifPrefs.QUIET, false)) return
                val (start, end) = alertWindow(app)
                val next = QuietHoursDnd.nextBoundary(ZonedDateTime.now(), start, end) ?: return
                handler.postDelayed(this, (next - System.currentTimeMillis()).coerceAtLeast(1L))
            }
            override fun run() {
                if (!watching) return
                invalidate()
                schedule()
            }
        }
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { store, key ->
            when {
                key == null -> boundary.run()
                store == settings -> if (key == com.noop.core.CoreRhythm.KEY_QUIET_TIMES) boundary.run()
                key.startsWith(NotifPrefs.CHOICES) || key.startsWith(NotifPrefs.PATTERNS) ||
                    key == NotifPrefs.PHONE_CALLS || key == NotifPrefs.PHONE_PATTERN ||
                    key == NotifPrefs.MASTER || key == NotifPrefs.WORN -> invalidate()
                key.startsWith("notif.quiet") || key == NotifPrefs.FOLLOW_DND -> boundary.run()
            }
        }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = boundary.run()
        }
        val filter = IntentFilter(NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED).apply {
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }
        ContextCompat.registerReceiver(app, receiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
        prefs.registerOnSharedPreferenceChangeListener(listener)
        settings.registerOnSharedPreferenceChangeListener(listener)
        val stopSources = NoopWristChannels.observeSources(app, prefs, invalidate)
        boundary.schedule()
        return {
            watching = false
            handler.removeCallbacks(boundary)
            stopSources()
            settings.unregisterOnSharedPreferenceChangeListener(listener)
            prefs.unregisterOnSharedPreferenceChangeListener(listener)
            app.unregisterReceiver(receiver)
        }
    }

    /** Cheap check before discovery queues a delayed delivery. Recheck when the post is visible. */
    fun enabled(ctx: Context, appId: String, channelId: String): Boolean {
        val prefs = NotifPrefs.prefs(ctx)
        return prefs.getBoolean(NotifPrefs.MASTER, false) && NotifPrefs.channelEnabled(prefs, appId, channelId)
    }

    private fun followsActiveDnd(ctx: Context): Boolean {
        if (!NotifPrefs.getBool(ctx, NotifPrefs.FOLLOW_DND, false)) return false
        return when (ctx.getSystemService(NotificationManager::class.java)?.currentInterruptionFilter) {
            NotificationManager.INTERRUPTION_FILTER_PRIORITY,
            NotificationManager.INTERRUPTION_FILTER_ALARMS,
            NotificationManager.INTERRUPTION_FILTER_NONE -> true
            else -> false
        }
    }

    /** Channel tests ignore Quiet Hours, DND and wear, but still require an enabled, visible channel. */
    fun playablePattern(ctx: Context, appId: String, channelId: String, live: LiveState, test: Boolean): BuzzPattern? {
        if (!live.connected || !live.bonded) return null
        val prefs = NotifPrefs.prefs(ctx)
        if (!NotifPrefs.channelEnabled(prefs, appId, channelId)) return null
        if (test) {
            if (!prefs.getBoolean(NotifPrefs.MASTER, false)) return null
        } else {
            // Android may still report DND while the automatic rule is turning off.
            val smartAlarm = appId == ctx.packageName && channelId == SmartAlarmReceiver.CHANNEL_ID
            if (!canBuzz(ctx, live.worn, gate = if (smartAlarm) channelId else null, prefs = prefs)) return null
        }
        if (appId == ctx.packageName && NoopWristChannels.isHidden(ctx, channelId)) return null
        return NotifPrefs.channelPattern(prefs, appId, channelId)
    }

    /** Read at delivery time so queued cues follow changes to wrist settings and wear state. */
    fun canBuzz(
        ctx: Context, worn: Boolean, at: Calendar? = null, gate: String? = null,
        prefs: SharedPreferences = NotifPrefs.prefs(ctx),
    ): Boolean {
        if (!prefs.getBoolean(NotifPrefs.MASTER, false) || (!worn && prefs.getBoolean(NotifPrefs.WORN, true))) return false
        return when (gate) {
            HapticPrefs.BREATHING, HapticPrefs.INTERVALS, HapticPrefs.LIVE_SESSION,
            HapticPrefs.WORKOUT, HapticPrefs.TARGET_ZONE, SmartAlarmReceiver.CHANNEL_ID -> true
            else -> !inQuietHours(ctx, at)
        }
    }

    fun followsSleep(ctx: Context): Boolean =
        when (NoopPrefs.of(ctx).getString(com.noop.core.CoreRhythm.KEY_QUIET_TIMES, null)) {
            "sleep" -> true
            "custom" -> false
            // Match the core for custom windows saved before the schedule picker existed.
            else -> !NotifPrefs.prefs(ctx).contains(NotifPrefs.QUIET_START) && !NotifPrefs.prefs(ctx).contains(NotifPrefs.QUIET_END)
        }

    const val LEAD_STEP = 5
    const val MAX_LEAD = 240
    fun bedtimeLead(ctx: Context): Int = NotifPrefs.getInt(ctx, NotifPrefs.QUIET_LEAD, 0).coerceIn(0, MAX_LEAD) / LEAD_STEP * LEAD_STEP

    /** The reminder lead only affects alerts. Overnight HRV recording keeps the original sleep window. */
    fun alertWindow(ctx: Context): Pair<Int, Int> {
        if (!followsSleep(ctx)) return customTimes(ctx)
        val (start, end) = sleepWindow(ctx)
        return sleepAlertWindow(start, end, bedtimeLead(ctx), QuietWake.enabled(ctx), QuietWake.extension(ctx))
    }

    fun sleepAlertWindow(start: Int, end: Int, lead: Int, detectWake: Boolean, extra: Int): Pair<Int, Int> {
        val (bedtime, wake) = withBedtimeLead(start, end, lead)
        return bedtime to if (detectWake) QuietWake.deadline(bedtime, wake, extra) else wake
    }

    fun sleepWindow(ctx: Context) =
        runCatching { com.noop.core.CoreRhythm.quietTimes(ctx) }.getOrNull() ?: (23 * 60 to 7 * 60)

    internal fun withBedtimeLead(start: Int, end: Int, lead: Int): Pair<Int, Int> =
        (start - lead + 1440) % 1440 to end

    private fun customTimes(ctx: Context) =
        NotifPrefs.getInt(ctx, NotifPrefs.QUIET_START, 22 * 60) to NotifPrefs.getInt(ctx, NotifPrefs.QUIET_END, 7 * 60)

    /** Quiet Hours can follow the live Android DND state or the schedule evaluated at [at]. */
    fun inQuietHours(ctx: Context, at: Calendar? = null): Boolean {
        if (!NotifPrefs.getBool(ctx, NotifPrefs.QUIET, false)) return false
        if (followsActiveDnd(ctx)) return true
        val (start, end) = alertWindow(ctx)
        val now = at?.let { it.toInstant().atZone(it.timeZone.toZoneId()) } ?: ZonedDateTime.now()
        return QuietWake.active(ctx, now, start, end)
    }

    /**
     * The quiet hours' times from the core's one resolver (`QuietHours`): the sleep window's unless the wearer set
     * their own; the stored times when the core cannot answer.
     */
    fun quietWindow(ctx: Context): Pair<Int, Int> =
        runCatching { com.noop.core.CoreRhythm.quietTimes(ctx) }.getOrNull()
            ?: customTimes(ctx)

    /** The quiet window may wrap midnight (e.g. 22:00 -> 07:00); [minute] is the minute of the day. */
    internal fun quietAt(minute: Int, start: Int, end: Int): Boolean =
        if (start <= end) minute in start until end else (minute >= start || minute < end)
}
