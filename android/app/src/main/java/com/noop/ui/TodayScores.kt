package com.noop.ui

import android.content.Context
import com.noop.core.CoreLiveEffort
import com.noop.core.CoreTodaySnapshot
import java.time.LocalDate

/**
 * Charge, Effort and Rest as Today's rings show them, read in ONE place: the shared core's `TodaySnapshot`
 * (`today.snapshot`), the block the iPhone's Today page, home screen widget and watch read theirs from. Charge's carry,
 * its calibrating state and the recalibration floor (#94), Rest and the stored Effort are the core's rules; Effort's
 * live score over today's heart rate is the core's too (`read.liveEffort`), floored at the snapshot's stored row.
 * Today's hero and both widget producers (the app and the background service) read it, so the home screen cannot show
 * other figures than the app, and neither can show other figures than the iPhone. Blocking; call off the main thread.
 */
object TodayScores {
    data class Scores(
        val charge: Double?,
        val effort: Double?,
        val rest: Double?,
        /** The night a carried Charge comes from, and whether it is past the freshness cap ("Latest sleep"). */
        val chargeCarriedDay: String? = null,
        val chargeCarriedStale: Boolean = false,
        /** True while the Charge baseline is still learning: the ring is empty, not missing. */
        val chargeCalibrating: Boolean = false,
    )

    /** The rings for [shown], as the core resolves them. Null without a core. */
    fun resolve(context: Context, shown: LocalDate): Scores? =
        CoreTodaySnapshot.read(context, shown.toString())?.let { scores(it, liveEffort(context, it)) }

    /** The live Effort over today's heart rate, floored at the stored row; the core says which day is today. */
    private fun liveEffort(context: Context, snap: CoreTodaySnapshot.Snapshot): Double? =
        if (snap.isToday) CoreLiveEffort.today(context, snap.storedEffort) ?: snap.effort else snap.effort

    private fun scores(snap: CoreTodaySnapshot.Snapshot, effort: Double?): Scores =
        Scores(charge = snap.charge, effort = effort, rest = snap.rest, chargeCarriedDay = snap.carriedDay,
               chargeCarriedStale = snap.carriedStale, chargeCalibrating = snap.chargeState == "calibrating")

    @Volatile private var cachedSnapshot: Pair<String, CoreTodaySnapshot.Snapshot>? = null
    @Volatile private var cached: Pair<String, Scores>? = null

    /**
     * Today's rings for the widget producers, which push at heart-rate cadence. The snapshot is read again only when
     * the logical day, the core's data revision or a recalibration changes; the live Effort once a minute. Null without a core, so a
     * producer keeps its own fallback.
     */
    fun current(context: Context): Scores? {
        if (!com.noop.core.SwiftCore.available) return null
        val today = logicalDayNow()
        // A recalibration moves no stored data but changes what may be carried, so its epochs are part of the key.
        val prefs = NoopPrefs.of(context)
        val epochs = "${prefs.getLong(com.noop.analytics.Baselines.hrvBaselineEpochKey, 0L)}-" +
            "${prefs.getLong(com.noop.analytics.Baselines.recoveryBaselineEpochKey, 0L)}"
        val snapKey = "$today|${com.noop.core.CoreShadow.dataRevision.value}|$epochs"
        val key = "$snapKey|${System.currentTimeMillis() / 60_000}"
        cached?.let { (k, s) -> if (k == key) return s }
        return runCatching {
            com.noop.core.CoreRead.open(context)
            val snap = cachedSnapshot?.takeIf { it.first == snapKey }?.second
                ?: CoreTodaySnapshot.read(context, today.toString())?.also { cachedSnapshot = snapKey to it }
            snap?.let { scores(it, liveEffort(context, it)) }
        }.getOrNull()?.also { cached = key to it }
    }
}
