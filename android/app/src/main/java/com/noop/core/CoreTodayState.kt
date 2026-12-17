package com.noop.core

import android.content.Context
import com.noop.analytics.Baselines
import com.noop.ui.NoopPrefs
import org.json.JSONObject

/**
 * Fork (DX23876), plan "lebendig" step 2.6: the one line under Today's rings from the shared core (`today.stateLine`,
 * `TodayStateLine`), worded by the same `TodayStateLineText` the iPhone's `dayAnswer` reads: ill or injured, last night
 * still being scored, the strap silent, back after days away, or whose night a carried Charge is. This only hands in
 * what the app holds (the strap's link facts as `strap.syncHealth` takes them, whether an offload runs, the
 * recalibration epochs and the score's name) and reads the answer. Blocking; call off the main thread.
 */
object CoreTodayState {
    /** The line, or null on an ordinary day or without a core. */
    fun line(context: Context, linkFactsJson: String, fetching: Boolean, chargeName: String): String? {
        if (!SwiftCore.available) return null
        val prefs = NoopPrefs.of(context)
        val args = runCatching { JSONObject(linkFactsJson) }.getOrDefault(JSONObject())
            .put("fetching", fetching)
            .put("chargeName", chargeName)
            .put("hrvEpoch", prefs.getLong(Baselines.hrvBaselineEpochKey, 0L).toDouble())
            .put("recoveryEpoch", prefs.getLong(Baselines.recoveryBaselineEpochKey, 0L).toDouble())
        return SwiftCore.call("today.stateLine", args.toString())?.let(::parse)
    }

    internal fun parse(json: String): String? = runCatching {
        val o = JSONObject(json)
        if (o.has("line") && !o.isNull("line")) o.getString("line").takeIf { it.isNotEmpty() } else null
    }.getOrNull()
}
