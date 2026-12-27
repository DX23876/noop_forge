package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876): a Charge driver's usual range from the shared core (`ScoreDay.usualRange`): the one the driver's own
 * page and the Health tab give the night, and the night placed on a 0 to 100 track with that range in its middle third.
 * Null until the usual is known. Blocking; call off the main thread.
 */
object CoreChargeRange {
    data class Range(val low: Double, val high: Double, val position: Double, val bandLow: Double, val bandHigh: Double)

    /** [label] as the core names the driver, [nights] as (day, figure), oldest first and with [day] itself. */
    fun of(label: String, day: String, nights: List<Pair<String, Double>>): Range? {
        if (!SwiftCore.available) return null
        val json = SwiftCore.call("charge.usualRange", JSONObject().put("label", label).put("day", day)
            .put("nights", JSONArray().apply { nights.forEach { (d, v) -> put(JSONArray().put(d).put(v)) } }).toString())
            ?: return null
        return runCatching {
            val o = JSONObject(json)
            Range(o.getDouble("low"), o.getDouble("high"), o.getDouble("position"), o.getDouble("bandLow"), o.getDouble("bandHigh"))
        }.getOrNull()
    }
}
