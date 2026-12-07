package com.noop.ui

import android.content.Context
import com.noop.core.CoreRead
import java.time.LocalDate

/**
 * Charge, Effort and Rest as Today's rings show them, resolved in ONE place: the day's own scores from the shared
 * core, Charge and Rest carried from the latest scored day while the day has none yet, and Effort live over today's
 * heart rate. Today's hero and both widget producers (the app and the background service) read it, so the home
 * screen can no longer show other figures than the app: the widgets used to rebuild Rest in Kotlin from the old daily
 * row and to fall back to yesterday's Effort (found 2026-11-28, Rest 94 and Effort 44 beside Today's 92 and "–").
 * Blocking; call off the main thread.
 */
object TodayScores {
    data class Scores(val charge: Double?, val effort: Double?, val rest: Double?, val chargeCarriedDay: String? = null)

    /** The rings for [shown], given that day's core row [day] (null when the store has none). */
    fun resolve(context: Context, shown: LocalDate, day: CoreRead.Day?, isToday: Boolean): Scores {
        val from = shown.minusDays(14).toString(); val to = shown.toString()
        // A Charge scored before a recalibration belongs to the old baseline: while the new one builds up, Today and the
        // widgets show none rather than the old figure (#94), as iOS's `CarriedRecovery.lastScored` does while calibrating.
        val floor = recalibrationFloor(NoopPrefs.of(context).getLong(com.noop.analytics.Baselines.hrvBaselineEpochKey, 0L),
                                       NoopPrefs.of(context).getLong(com.noop.analytics.Baselines.recoveryBaselineEpochKey, 0L))
        val carried = if (day?.charge == null) CoreRead.series(CoreRead.Metric.Charge, from, to)
            .lastOrNull { floor == null || it.day >= floor } else null
        val charge = day?.charge ?: carried?.value
        val rest = day?.rest ?: CoreRead.series(CoreRead.Metric.Rest, from, to).lastOrNull()?.value
        val effort = (if (isToday) com.noop.core.CoreLiveEffort.today(context, day?.effort) else null) ?: day?.effort
        return Scores(charge, effort, rest, chargeCarriedDay = carried?.day?.takeIf { it != shown.toString() })
    }

    /**
     * The first day a carried Charge may come from after a recalibration, or null when the wearer never recalibrated:
     * the later of the two epochs, as the first night `Baselines.firstNightAfterRecalibration` (StrandAnalytics) names
     * for it (the UTC day after the epoch, or the epoch's own day when it falls on midnight). Pure.
     */
    internal fun recalibrationFloor(hrvEpochSeconds: Long, recoveryEpochSeconds: Long): String? {
        val epoch = maxOf(hrvEpochSeconds, recoveryEpochSeconds)
        if (epoch <= 0L) return null
        val dayStart = Math.floorDiv(epoch, 86_400L) * 86_400L
        val first = if (dayStart == epoch) dayStart else dayStart + 86_400L
        return LocalDate.ofEpochDay(first / 86_400L).toString()
    }

    @Volatile private var cached: Pair<String, Scores>? = null

    /**
     * Today's rings for the widget producers, which push at heart-rate cadence: read again only when the logical day,
     * the core's data revision or the minute changes. Null without a core, so a producer keeps its own fallback.
     */
    fun current(context: Context): Scores? {
        if (!com.noop.core.SwiftCore.available) return null
        val today = logicalDayNow()
        val key = "$today|${com.noop.core.CoreShadow.dataRevision.value}|${System.currentTimeMillis() / 60_000}"
        cached?.let { (k, s) -> if (k == key) return s }
        return runCatching {
            CoreRead.open(context)
            resolve(context, today, CoreRead.day(today.toString()), isToday = true)
        }.getOrNull()?.also { cached = key to it }
    }
}
