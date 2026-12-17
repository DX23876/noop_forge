package com.noop.core

import android.content.Context
import com.noop.analytics.Baselines
import com.noop.ui.NoopPrefs
import org.json.JSONObject

/**
 * Today's rings from the shared core (`today.snapshot`, `TodaySnapshot`): the block the iPhone's Today page, home
 * screen widget and watch read theirs from. Charge with its carried night, its calibrating state and the
 * recalibration floor, Rest and the stored Effort are resolved there; this only passes the wearer's recalibration
 * epochs, which live in Android's preferences, and reads the answer. Blocking; call off the main thread.
 */
object CoreTodaySnapshot {
    data class Snapshot(
        val day: String,
        val isToday: Boolean,
        val charge: Double?,
        /** scored, carried, calibrating or noData. */
        val chargeState: String,
        val carriedDay: String?,
        val carriedStale: Boolean,
        val calibratingNights: Int?,
        val rest: Double?,
        val storedEffort: Double?,
        val effort: Double?,
    )

    /** The rings for [day] (`yyyy-MM-dd`), or today's when null. Null without a core. */
    fun read(context: Context, day: String? = null): Snapshot? {
        if (!SwiftCore.available) return null
        val prefs = NoopPrefs.of(context)
        val args = JSONObject()
            .put("hrvEpoch", prefs.getLong(Baselines.hrvBaselineEpochKey, 0L).toDouble())
            .put("recoveryEpoch", prefs.getLong(Baselines.recoveryBaselineEpochKey, 0L).toDouble())
        if (day != null) args.put("day", day)
        return SwiftCore.call("today.snapshot", args.toString())?.let(::parse)
    }

    internal fun parse(json: String): Snapshot? = runCatching {
        val o = JSONObject(json)
        if (o.has("error")) return@runCatching null
        fun double(k: String): Double? = if (o.has(k) && !o.isNull(k)) o.getDouble(k) else null
        Snapshot(
            day = o.getString("day"),
            isToday = o.getBoolean("isToday"),
            charge = double("charge"),
            chargeState = o.getString("chargeState"),
            carriedDay = if (o.has("carriedDay") && !o.isNull("carriedDay")) o.getString("carriedDay") else null,
            carriedStale = o.optBoolean("carriedStale", false),
            calibratingNights = if (o.has("calibratingNights") && !o.isNull("calibratingNights"))
                o.getInt("calibratingNights") else null,
            rest = double("rest"),
            storedEffort = double("storedEffort"),
            effort = double("effort"),
        )
    }.getOrNull()
}
