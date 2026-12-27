package com.noop.core

import org.json.JSONObject

/**
 * How regular the bedtimes were up to one night, in percent, from the shared core (`sleep.nightRegularity`,
 * `NightRegularity`): the one figure the Sleep tab, the Rest page and the sleep cards name "Regularity".
 */
data class CoreNightRegularity(val value: Double?, val usual: Double?, val series: List<Double>) {
    companion object {
        /** The night that ended on [day] (`yyyy-MM-dd`). Blocking; call off the main thread. Null without a core. */
        fun read(day: String): CoreNightRegularity? {
            if (!SwiftCore.available) return null
            return SwiftCore.call("sleep.nightRegularity", JSONObject().put("day", day).toString())?.let(::parse)
        }

        internal fun parse(json: String): CoreNightRegularity? = runCatching {
            val o = JSONObject(json)
            fun number(key: String) = o.optDouble(key).takeIf { !it.isNaN() }
            CoreNightRegularity(number("value"), number("usual"), o.getJSONArray("series").jsonDoubles())
        }.getOrNull()
    }
}
