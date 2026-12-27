package com.noop.core

import android.content.Context
import com.noop.ui.NoopPrefs
import org.json.JSONObject

/**
 * What Today's header says beside the three scores (`today.header`, core `TodayHeaderText`): the wearer's usual range of
 * each score on the stored 0 to 100 axis, and last night in whole sentences. Read only for the kinds that show it.
 */
data class CoreTodayHeader(val sentences: List<String>, val charge: Usual?, val effort: Usual?, val rest: Usual?) {
    data class Usual(val low: Double, val high: Double)

    companion object {
        /** The header as it was last read, kept with its day so a cold start does not begin empty. */
        private const val LAST_KEY = "today.header.last"

        /** Blocking; call off the main thread. [asleepMin] and [wakeDay] are the newest night as its card shows it,
         *  [ownCharge] today's own Charge. Null without a core. */
        fun read(context: Context, day: String, asleepMin: Int?, wakeDay: String?, ownCharge: Double?): CoreTodayHeader? {
            if (!SwiftCore.available) return null
            val args = JSONObject()
            asleepMin?.let { args.put("asleepMin", it) }
            wakeDay?.let { args.put("wakeDay", it) }
            ownCharge?.let { args.put("charge", it) }
            val json = SwiftCore.call("today.header", args.toString()) ?: return null
            return parse(json)?.also {
                NoopPrefs.of(context).edit().putString(LAST_KEY, JSONObject().put("day", day).put("header", json).toString()).apply()
            }
        }

        fun lastKnown(context: Context, day: String): CoreTodayHeader? = runCatching {
            val o = JSONObject(NoopPrefs.of(context).getString(LAST_KEY, null) ?: return null)
            if (o.getString("day") == day) parse(o.getString("header")) else null
        }.getOrNull()

        internal fun parse(json: String): CoreTodayHeader? = runCatching {
            val o = JSONObject(json)
            fun usual(k: String) = o.optJSONObject(k)?.let { Usual(it.getDouble("low"), it.getDouble("high")) }
            val s = o.getJSONArray("sentences")
            CoreTodayHeader((0 until s.length()).map(s::getString), usual("charge"), usual("effort"), usual("rest"))
        }.getOrNull()
    }
}
