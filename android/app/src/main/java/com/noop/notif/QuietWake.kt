package com.noop.notif

import android.content.Context
import com.noop.core.CoreRead
import com.noop.core.CoreShadow
import java.time.ZonedDateTime
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch

/** Android wrist alerts and the app-owned DND rule share one end decision for each sleep window. */
internal object QuietWake {
    const val ENABLED = "notif.quietEndWhenAwake"
    const val EXTENSION = "notif.quietWakeExtension"
    private const val ALARM_WAKE = "notif.quietAlarmWakeSec"
    internal const val LAST_WAKE = "notif.quietConfirmedWakeSec"
    const val STEP = 5
    const val MAX = 240
    private const val CONFIRM_SECONDS = 10 * 60L

    fun enabled(context: Context) = NotifPrefs.getBool(context, ENABLED, false) && WristAlertPolicy.followsSleep(context)

    fun extension(context: Context) = NotifPrefs.getInt(context, EXTENSION, 60).coerceIn(0, MAX) / STEP * STEP

    // Keep a gap before the next bedtime even for an unusually long custom sleep window.
    fun deadline(start: Int, wake: Int, extra: Int): Int {
        if (start == wake) return wake
        val available = (start - wake + 1440) % 1440 - 1
        return (wake + extra.coerceIn(0, minOf(MAX, available))) % 1440
    }

    internal fun windowStart(now: ZonedDateTime, start: Int): Long {
        val date = if (now.hour * 60 + now.minute < start) now.toLocalDate().minusDays(1) else now.toLocalDate()
        return date.atTime(start / 60, start % 60).atZone(now.zone).toEpochSecond()
    }

    fun onSmartAlarm(context: Context, now: ZonedDateTime = ZonedDateTime.now()) {
        if (!NotifPrefs.getBool(context, NotifPrefs.QUIET, false)) return
        val (start, end) = WristAlertPolicy.alertWindow(context)
        if (!active(context, now, start, end)) return
        NotifPrefs.setLong(context, ALARM_WAKE, now.toEpochSecond())
        QuietHoursDnd.refresh(context)
    }

    fun active(context: Context, now: ZonedDateTime, start: Int, end: Int): Boolean {
        if (!WristAlertPolicy.quietAt(now.hour * 60 + now.minute, start, end)) return false
        val elapsedWindow = windowStart(now, start)..now.toEpochSecond()
        if (NotifPrefs.getLong(context, ALARM_WAKE, Long.MIN_VALUE) in elapsedWindow) return false
        if (!enabled(context)) return true
        val wake = NotifPrefs.getLong(context, LAST_WAKE, 0L)
        return wake !in elapsedWindow
    }

    // A sync can stop at the last sleeping sample. Require subsequent sensor coverage, not just
    // elapsed wall time. The main-night reader groups split sleep and excludes naps.
    internal fun confirmedWake(
        start: Long, now: Long, nights: List<CoreRead.Night>,
        heartRate: (Long, Long) -> List<CoreRead.HeartPoint>,
    ): Long? {
        val night = nights.maxByOrNull { it.endTs } ?: return null
        val end = night.endTs
        if (end <= start || end <= night.startTs || now - end < CONFIRM_SECONDS) return null
        val samples = heartRate(end, minOf(now, end + 2 * CONFIRM_SECONDS))
        val early = samples.any { it.bpm > 0 && it.ts in end..(end + CONFIRM_SECONDS / 2) }
        val later = samples.any { it.bpm > 0 && it.ts in (end + CONFIRM_SECONDS)..now }
        return if (early && later) end else null
    }

    private var observer: Job? = null

    /** Called from the DND worker even without policy access. No timer or strap polling. */
    @Synchronized
    fun configure(context: Context) {
        if (!NotifPrefs.getBool(context, NotifPrefs.QUIET, false) || !enabled(context)) {
            observer?.cancel()
            observer = null
            return
        }
        if (observer?.isActive == true) return
        val app = context.applicationContext
        observer = CoroutineScope(Dispatchers.IO).launch {
            CoreShadow.dataRevision.collect {
                try {
                    checkNight(app)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    android.util.Log.w("QuietHours", "Sleep data unavailable, keeping the scheduled limit", e)
                }
                // StateFlow retains the newest revision during a burst of writes.
                delay(30_000)
            }
        }
    }

    private fun checkNight(context: Context) {
        val now = ZonedDateTime.now()
        val (start, end) = WristAlertPolicy.alertWindow(context)
        if (!active(context, now, start, end)) return
        val from = windowStart(now, start)
        val until = now.toEpochSecond()
        if (until - from < CONFIRM_SECONDS) return
        CoreRead.open(context)
        val nights = CoreRead.nights(from - 86400, until)
        val wake = confirmedWake(from, until, nights, CoreRead::heartRate) ?: return
        if (!enabled(context) || !NotifPrefs.getBool(context, NotifPrefs.QUIET, false)) return
        NotifPrefs.setLong(context, LAST_WAKE, wake)
        QuietHoursDnd.refresh(context)
    }
}
