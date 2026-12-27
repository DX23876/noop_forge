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
    /** What the state of the day says on the message card (`TodayStateLineText.Message`), handed on as it came. */
    data class Reading(val line: String?, val messages: org.json.JSONArray?)

    /**
     * The line, and what speaks on the message card; null without a core.
     * [nowSec] is the strap clock's tick (`StrapClock`), so the line reads the strap at the moment the strap's warning
     * did; 0 reads it now. [restName] names Rest in the stamp of a carried Rest ("Rest · Last night · 16 Dec").
     */
    fun read(context: Context, linkFactsJson: String, fetching: Boolean, chargeName: String,
             restName: String = "Rest", nowSec: Long = 0L, coachOn: Boolean = false): Reading? {
        if (!SwiftCore.available) return null
        val prefs = NoopPrefs.of(context)
        val args = runCatching { JSONObject(linkFactsJson) }.getOrDefault(JSONObject())
            .put("fetching", fetching)
            .put("chargeName", chargeName)
            .put("restName", restName)
            .put("coachOn", coachOn)
        if (nowSec > 0) args.put("nowSec", nowSec.toDouble())
        args
            .put("hrvEpoch", prefs.getLong(Baselines.hrvBaselineEpochKey, 0L).toDouble())
            .put("recoveryEpoch", prefs.getLong(Baselines.recoveryBaselineEpochKey, 0L).toDouble())
        return SwiftCore.call("today.stateLine", args.toString())?.let(::parse)
    }

    /** Last night while it is still waited for, as Today's card says it, with the button that says its wake time is right. */
    data class PendingNight(val title: String, val line: String, val button: String)

    /** Null once the night is in, or without a core. Blocking. */
    fun pendingNight(fetching: Boolean): PendingNight? {
        if (!SwiftCore.available) return null
        val json = SwiftCore.call("today.nightPending", JSONObject().put("fetching", fetching).toString()) ?: return null
        return runCatching {
            JSONObject(json).optJSONObject("night")?.let { PendingNight(it.getString("title"), it.getString("line"), it.getString("button")) }
        }.getOrNull()
    }

    internal fun parse(json: String): Reading? = runCatching {
        val o = JSONObject(json)
        if (o.has("error")) null
        else Reading(if (o.has("line") && !o.isNull("line")) o.getString("line").takeIf { it.isNotEmpty() } else null,
                     o.optJSONArray("messages"))
    }.getOrNull()
}
