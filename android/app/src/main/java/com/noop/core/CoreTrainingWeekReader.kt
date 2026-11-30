package com.noop.core

import android.content.Context
import org.json.JSONObject

/**
 * Fork (DX23876), Training Load plan Q76: the one training week (`training.week` in the core), as the load calendar
 * shows it: each day's strength and cardio load, the zone of the wearer's usual day per lane, "enough?" and the
 * words, all from the core. Nothing here computes.
 */
object CoreTrainingWeekReader {
    data class Day(val day: String, val isToday: Boolean, val isFuture: Boolean, val strength: Double?, val cardio: Double?)
    data class Enough(val fraction: Double, val line: String, val source: String)
    data class Texts(val title: String, val previous: String, val next: String, val strength: String, val cardio: String,
                     val usual: String)
    data class Week(val days: List<Day>, val strengthLow: Double?, val strengthHigh: Double?, val cardioLow: Double?,
                    val cardioHigh: Double?, val enough: Enough?, val learning: List<String>, val texts: Texts)

    fun read(context: Context, weekOffset: Int): Week? {
        if (!SwiftCore.available) return null
        val args = CoreTrainingGuidance.hostArgs(context).put("weekOffset", weekOffset)
        val json = SwiftCore.call("training.week", args.toString()) ?: return null
        return runCatching {
            val o = JSONObject(json)
            fun d(x: JSONObject, k: String): Double? = if (x.has(k) && !x.isNull(k)) x.optDouble(k) else null
            val days = o.getJSONArray("days").let { a ->
                (0 until a.length()).map { i ->
                    val x = a.getJSONObject(i)
                    Day(x.optString("day"), x.optBoolean("isToday"), x.optBoolean("isFuture"), d(x, "strengthLoad"),
                        d(x, "cardioLoad"))
                }
            }
            val s = o.getJSONObject("strength")
            val c = o.getJSONObject("cardio")
            val cal = o.getJSONObject("calendar")
            val enough = cal.optJSONObject("enough")?.let {
                Enough(it.optDouble("fraction"), it.optString("line"), it.optString("source"))
            }
            val learning = cal.optJSONArray("learning")?.let { a -> (0 until a.length()).map { a.optString(it) } }.orEmpty()
            Week(days, d(s, "usualLowPerDay"), d(s, "usualHighPerDay"), d(c, "usualLowPerDay"), d(c, "usualHighPerDay"),
                 enough, learning,
                 Texts(cal.optString("title"), cal.optString("previous"), cal.optString("next"), cal.optString("strength"),
                       cal.optString("cardio"), cal.optString("usual")))
        }.getOrNull()
    }
}
