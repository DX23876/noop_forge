package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876), Android Settings parity: the decisions behind the alert settings, from the shared core
 * (`CoreAlerts` in NoopCore). The Training Load alert's once-per-hard-stretch rule (`TrainingLoadAlert`) and the
 * heart-rate ceiling's buzz rule (`HRCeilingAlertEngine`) are the ones the Apple Notifications and Strap Actions pages
 * run. Blocking; call off the main thread.
 */
object CoreAlerts {
    /** Whether to post now and the episode state to keep for the next read. */
    data class LoadDecision(val notify: Boolean, val episodeOpen: Boolean)

    /** [tooMuch]: `scale.holdsBack` of the guidance. */
    fun trainingLoad(enabled: Boolean, tooMuch: Boolean, episodeOpen: Boolean): LoadDecision? {
        if (!SwiftCore.available) return null
        val args = JSONObject().put("enabled", enabled).put("tooMuch", tooMuch).put("episodeOpen", episodeOpen)
        return runCatching {
            JSONObject(SwiftCore.call("alerts.trainingLoad", args.toString()) ?: return null).let {
                LoadDecision(it.getBoolean("notify"), it.getBoolean("episodeOpen"))
            }
        }.getOrNull()
    }

    /** The ceiling engine's memory between two samples, kept by the caller as the core hands it back. */
    class CeilingState internal constructor(internal val json: JSONObject?)

    /** What the engine asks of the strap for one sample, and what the screen reads from the ceiling. */
    data class CeilingAnswer(
        /** The ceiling in force (bpm), null when it cannot be resolved. */
        val ceiling: Double?,
        /** The whole-bpm value the wearer crosses, for "Buzz at N BPM". */
        val displayBpm: Int?,
        /** "warning", "recovered" or null. */
        val cue: String?,
        /** How many loops the strap buzzes for the cue. */
        val loops: Int,
        val episodeActive: Boolean,
        val state: CeilingState,
    )

    /**
     * The ceiling of the wearer's setting ([mode] "zone" with [allowedZone] and the five band starts, or "bpm" with
     * [fixedBpm]). With [now] it advances the engine one sample ([bpm] null for no reading) from [state]; without it
     * it only resolves the ceiling.
     */
    fun hrCeiling(
        mode: String, allowedZone: Int, fixedBpm: Int, zoneLowerBpm: List<Double>, maxHr: Int,
        now: Long? = null, bpm: Int? = null, gate: Boolean = false, reminderMode: String = "standard",
        state: CeilingState? = null,
    ): CeilingAnswer? {
        if (!SwiftCore.available) return null
        val args = JSONObject().put("mode", mode).put("allowedZone", allowedZone).put("fixedBpm", fixedBpm)
            .put("zoneLowerBpm", JSONArray(zoneLowerBpm)).put("maxHR", maxHr).put("gate", gate)
            .put("reminderMode", reminderMode)
        if (now != null) args.put("now", now)
        if (bpm != null) args.put("bpm", bpm)
        state?.json?.let { args.put("state", it) }
        val o = runCatching { JSONObject(SwiftCore.call("alerts.hrCeiling", args.toString()) ?: return null) }.getOrNull() ?: return null
        if (o.has("error")) return null
        return CeilingAnswer(
            ceiling = if (o.has("ceiling")) o.getDouble("ceiling") else null,
            displayBpm = if (o.has("displayBpm")) o.getInt("displayBpm") else null,
            cue = if (o.has("cue")) o.getString("cue") else null,
            loops = o.optInt("loops"), episodeActive = o.optBoolean("episodeActive"),
            state = CeilingState(o.optJSONObject("state")),
        )
    }
}
