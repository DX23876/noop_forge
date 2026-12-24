package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

// Analysis migration required: no. Reads for the Lumen Today set; nothing is stored or rescored.

/**
 * Fork (DX23876): the reads the Lumen Today set needs beyond the other Today widgets, from the shared core: the steps
 * and weight tiles' facts (`LumenTileFacts`) and heart-rate means finer than [CoreRead.heartRate]'s five minutes
 * (`read.hrBuckets`). Blocking; call off the main thread.
 */
object CoreLumen {
    data class TileFacts(val todaySteps: Double?, val usualSteps: Double?, val weightChange: Double?)

    /**
     * Today's steps and the usual day from the steps history, and the weight's change against the last weigh-in
     * between [floor] and [monthAgo], from the weight history in its own unit. Histories as [CoreTile.history].
     */
    fun tileFacts(steps: CoreTile.History, today: String, weight: CoreTile.History, monthAgo: String,
                  floor: String): TileFacts? {
        if (!SwiftCore.available) return null
        val args = JSONObject().put("stepsDays", JSONArray(steps.days)).put("stepsValues", JSONArray(steps.values))
            .put("today", today).put("weightDays", JSONArray(weight.days)).put("weightValues", JSONArray(weight.values))
            .put("monthAgo", monthAgo).put("floor", floor)
        val json = SwiftCore.call("forge.lumenTileFacts", args.toString()) ?: return null
        return runCatching {
            val o = JSONObject(json)
            fun opt(k: String) = if (o.has(k) && !o.isNull(k)) o.getDouble(k) else null
            TileFacts(opt("todaySteps"), opt("usualSteps"), opt("weightChange"))
        }.getOrNull()
    }

    /** Heart-rate means over [bucketSeconds] between [from] and [to] (unix seconds), across every strap. */
    fun heartRate(from: Long, to: Long, bucketSeconds: Int): List<CoreRead.HeartPoint> {
        if (!SwiftCore.available) return emptyList()
        val args = JSONObject().put("from", from).put("to", to).put("bucket", bucketSeconds)
        val json = SwiftCore.call("read.hrBuckets", args.toString()) ?: return emptyList()
        return runCatching { CoreRead.parseHeartRate(json) }.getOrDefault(emptyList())
    }
}
