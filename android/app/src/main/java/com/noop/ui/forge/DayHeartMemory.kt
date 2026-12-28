package com.noop.ui.forge

import android.content.Context
import com.noop.core.CoreForgeDisplay
import com.noop.core.CoreRead
import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/**
 * The pulse of the day as it was last drawn (tester wish, 2026-12-27): a card opened after a cold start shows the curve so
 * far at once while the rest is read behind it. One strap and one day only, so a new morning or another strap never starts
 * from it. One small file the system may clear. Presentation only: the values are those the card's own read produced
 * (iOS `ForgeDayHeartMemory`).
 */
internal object DayHeartMemory {
    private fun file(context: Context) = File(context.cacheDir, "today-pulse.json")

    fun last(context: Context, strap: String, dayStart: Long): DayHeartData? =
        runCatching { decode(file(context).readText(), strap, dayStart, System.currentTimeMillis() / 1000L) }.getOrNull()

    /** Blocking; call off the main thread. A reading without a curve is not kept: opened on it, the card would say "no
     *  heart rate" before it knows. */
    @Synchronized
    fun keep(context: Context, strap: String, dayStart: Long, data: DayHeartData) {
        if (data.heart.size < 2) return
        runCatching {
            // Written beside it first, so a file cut short never stands in its place.
            val part = File(context.cacheDir, "today-pulse.part")
            part.writeText(encode(data, strap, dayStart))
            part.renameTo(file(context))
        }
    }

    internal fun encode(d: DayHeartData, strap: String, dayStart: Long): String = JSONObject()
        .put("strap", strap).put("day", dayStart).put("from", d.windowStart).put("to", d.now)
        .put("heart", JSONArray().apply { d.heart.forEach { put(JSONArray().put(it.ts).put(it.bpm)) } })
        .put("lo", d.rangeLo).put("hi", d.rangeHi)
        .put("gaps", JSONArray().apply {
            d.gaps.forEach {
                put(JSONObject().put("from", it.from).put("to", it.to).put("estimated", it.isEstimated).put("note", it.note)
                        .apply { it.step?.let { s -> put("step", s) } })
            }
        })
        .apply {
            d.sleep?.let { put("sleep", JSONArray().put(it.first).put(it.last)) }
            d.brushLevels?.let { put("levels", JSONArray(it)) }
            d.summary?.let { s ->
                put("summary", JSONObject().put("high", s.highStressMinutes).apply {
                    s.restingBpm?.let { put("resting", it) }
                    s.asleepLowBpm?.let { put("low", it) }
                    s.peakBpm?.let { put("peak", it) }
                    s.peakTs?.let { put("peakTs", it) }
                    s.stressNow?.let { put("stress", it) }
                })
            }
        }.toString()

    internal fun decode(json: String, strap: String, dayStart: Long, now: Long): DayHeartData? {
        val o = JSONObject(json)
        if (o.getString("strap") != strap || o.getLong("day") != dayStart || o.getLong("to") > now) return null
        fun JSONObject.number(key: String) = if (has(key)) getDouble(key) else null
        val heart = o.getJSONArray("heart")
        val gaps = o.getJSONArray("gaps")
        // Stress "now" is only said while it still is.
        val fresh = now - o.getLong("to") <= 15 * 60
        return DayHeartData(
            windowStart = o.getLong("from"), now = o.getLong("to"),
            heart = List(heart.length()) { i -> heart.getJSONArray(i).let { CoreRead.HeartPoint(it.getLong(0), it.getDouble(1)) } },
            sleep = o.optJSONArray("sleep")?.let { it.getLong(0)..it.getLong(1) },
            summary = o.optJSONObject("summary")?.let { s ->
                CoreForgeDisplay.DaySummary(s.number("resting"), s.number("low"), s.number("peak"),
                                            if (s.has("peakTs")) s.getLong("peakTs") else null,
                                            if (fresh) s.number("stress") else null, s.getInt("high"))
            },
            rangeLo = o.getDouble("lo"), rangeHi = o.getDouble("hi"),
            brushLevels = o.optJSONArray("levels")?.let { l -> List(l.length()) { l.getDouble(it) } },
            gaps = List(gaps.length()) { i ->
                gaps.getJSONObject(i).let {
                    ChartGapMark(it.getDouble("from"), it.getDouble("to"), it.getBoolean("estimated"), it.getString("note"), it.number("step"))
                }
            },
        )
    }
}
