package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * The charts' and metric pages' shared rules and words from the core (`CoreCharts`), the ones the iPhone uses: gaps and
 * why they are there, the spans of the switch, the sentence against one's own usual, what a value means and what is
 * still missing. Pure and quick unless a function says otherwise, so a page may ask while it is drawn, remembered.
 */
object CoreCharts {
    /** What a chart shows, as far as its gaps go (core `ChartGapKind`). */
    enum class Kind(internal val wire: String) {
        PULSE("pulse"), HRV("hrv"), STRESS("stress"), SKIN_TEMPERATURE("skinTemperature"), BREATHING("breathing"),
        BLOOD_OXYGEN("bloodOxygen"), MOVEMENT("movement"), DAILY("daily"), DAILY_TOTAL("dailyTotal"), MEASURE("measure"), SLOW("slow")
    }

    /** A silence between two readings. [estimated]: short, drawn across in dashes. [note] is what touching it says. */
    data class Gap(val from: Long, val to: Long, val estimated: Boolean, val note: String, val step: Long?)

    private fun gapArgs(kind: Kind, times: List<Long>, from: Long?, to: Long?, spacing: Long?) = JSONObject()
        .put("kind", kind.wire).put("times", JSONArray(times)).apply {
            from?.let { put("from", it) }
            to?.let { put("to", it) }
            spacing?.let { put("spacing", it) }
        }

    private fun gaps(json: String?): List<Gap> = runCatching {
        val a = JSONArray(json ?: return emptyList())
        (0 until a.length()).map { i ->
            a.getJSONObject(i).let { Gap(it.getLong("from"), it.getLong("to"), it.getBoolean("estimated"), it.getString("note"),
                                         if (it.has("step") && !it.isNull("step")) it.getLong("step") else null) }
        }
    }.getOrDefault(emptyList())

    /** The gaps of [times] in unix seconds. [from] and [to] close the ends; [spacing] is the readings' distance. */
    fun gaps(kind: Kind, times: List<Long>, from: Long? = null, to: Long? = null, spacing: Long? = null): List<Gap> {
        if (!SwiftCore.available || (times.size < 2 && from == null)) return emptyList()
        return gaps(SwiftCore.call("chart.gaps", gapArgs(kind, times, from, to, spacing).toString()))
    }

    /** The gaps of a stored daily value by its catalogue [key]; the core knows which are totals and which come weeks apart. */
    fun dailyGaps(key: String, times: List<Long>): List<Gap> {
        if (!SwiftCore.available || times.size < 2) return emptyList()
        return gaps(SwiftCore.call("chart.gaps", JSONObject().put("key", key).put("times", JSONArray(times)).toString()))
    }

    /**
     * The blood oxygen readings of a strap in a window, whether it [ever] sent one, and when the [last] was, if asked for
     * (core `StrapOxygen`).
     */
    data class Oxygen(val points: List<com.noop.ui.TimelinePoint>, val ever: Boolean, val last: Long?)

    /** [whoop4]: a 4.0's experimental readings instead of a 5.0's or MG's. Blocking: never on the main thread. Null when
     *  the core cannot be read. */
    fun strapOxygen(deviceId: String, from: Long, to: Long, whoop4: Boolean = false, last: Boolean = false): Oxygen? {
        if (!SwiftCore.available) return null
        val json = SwiftCore.call("timeline.oxygen", JSONObject().put("deviceId", deviceId).put("from", from).put("to", to)
            .put("whoop4", whoop4).put("last", last).toString())
        return runCatching {
            val o = JSONObject(json ?: return null)
            val points = o.getJSONArray("points")
            Oxygen((0 until points.length()).map { i -> points.getJSONObject(i).let { com.noop.ui.TimelinePoint(it.getLong("ts"), it.getDouble("percent")) } },
                   o.getBoolean("ever"), if (o.has("last") && !o.isNull("last")) o.getLong("last") else null)
        }.getOrNull()
    }

    /** [gaps] with why nothing was measured, from the store. Blocking: never on the main thread. */
    fun gapsWithReasons(kind: Kind, times: List<Long>, from: Long, to: Long, spacing: Long? = null): List<Gap> {
        if (!SwiftCore.available) return emptyList()
        return gaps(SwiftCore.call("read.chartGaps", gapArgs(kind, times, from, to, spacing).toString()))
    }

    /** One span of the switch; [days] is null for all there is, [lit] the button lit while it shows, null for a span of the menu. */
    data class Span(val id: String, val name: String, val days: Int?, val lit: String?)

    /** [main]: the buttons. [more]: what lies behind the year. [day] stands before them where a value has a day curve. */
    data class Spans(val main: List<Span>, val more: List<Span>, val day: Span) {
        val all: List<Span> get() = (listOf(day) + main + more).distinctBy { it.id }
        fun of(id: String): Span = all.firstOrNull { it.id == id } ?: main[1]

        /** The next longer span after [id], or the next shorter one; null at either end. */
        fun beside(id: String, longer: Boolean): Span? {
            val byLength = (main + more).distinctBy { it.id }.sortedBy { it.days ?: Int.MAX_VALUE }
            return byLength.getOrNull(byLength.indexOfFirst { it.id == of(id).id } + if (longer) 1 else -1)
        }
    }

    private fun span(o: JSONObject) = Span(o.getString("id"), o.getString("name"), if (o.has("days") && !o.isNull("days")) o.getInt("days") else null,
                                           if (o.has("lit") && !o.isNull("lit")) o.getString("lit") else null)

    /** In the words of the iPhone. Without the core the switch still stands, in English. */
    fun spans(): Spans = runCatching {
        val o = JSONObject(SwiftCore.call("chart.spans", "{}")!!)
        fun list(name: String) = o.getJSONArray(name).let { a -> (0 until a.length()).map { span(a.getJSONObject(it)) } }
        Spans(list("main"), list("more"), span(o.getJSONObject("day")))
    }.getOrElse {
        val year = Span("year", "Year", 365, "year")
        Spans(listOf(Span("week", "Week", 7, "week"), Span("fourWeeks", "4 weeks", 28, "fourWeeks"), year),
              listOf(Span("quarter", "3 months", 90, null), Span("half", "6 months", 180, null), year, Span("all", "All", null, null)),
              Span("day", "Day", 1, "day"))
    }

    /** The days a span covers, as day keys; both null for all there is. */
    data class Window(val from: String?, val to: String?, val hasEarlier: Boolean) {
        operator fun contains(day: String): Boolean = (from == null || day >= from) && (to == null || day <= to)
    }

    fun window(span: String, last: String, oldest: String?, back: Int): Window {
        val args = JSONObject().put("span", span).put("last", last).put("back", back).put("oldest", oldest ?: JSONObject.NULL)
        return runCatching {
            val o = JSONObject(SwiftCore.call("chart.window", args.toString())!!)
            fun key(n: String) = if (o.has(n) && !o.isNull(n)) o.getString(n) else null
            Window(key("from"), key("to"), o.getBoolean("hasEarlier"))
        }.getOrElse { Window(null, null, false) }
    }

    /**
     * Where [latest], from [day], lies against the wearer's usual (core `UsualRange`): the trusted [band] where the page
     * has one, else the spread of the last four weeks of [readings]. [key] is the value's name in the core, which knows
     * what still grows while [today] runs and is not judged then. [format] writes a value with its unit. Null where
     * nothing can be said.
     */
    fun usual(latest: Double, day: String, readings: List<Pair<String, Double>>, key: String, today: String,
              band: ClosedFloatingPointRange<Double>? = null, format: (Double) -> String): String? {
        if (!SwiftCore.available) return null
        val finite = readings.filter { it.second.isFinite() }
        val args = JSONObject().put("latest", latest).put("day", day).put("key", key).put("today", today)
            .put("days", JSONArray(finite.map { it.first })).put("values", JSONArray(finite.map { it.second }))
        band?.let { args.put("low", it.start).put("high", it.endInclusive) }
        return runCatching {
            val o = JSONObject(SwiftCore.call("chart.usual", args.toString())!!)
            if (o.has("text") && !o.isNull("text")) return o.getString("text")
            if (!o.has("verdict") || o.isNull("verdict")) return null
            val said = JSONObject().put("verdict", o.getString("verdict")).put("low", format(o.getDouble("low"))).put("high", format(o.getDouble("high")))
            JSONObject(SwiftCore.call("chart.usualText", said.toString())!!).getString("text")
        }.getOrNull()
    }

    /** What a value waits for (core `MissingValue.Need`). */
    enum class Need(internal val wire: String) { NIGHTS("nights"), DAYS("days"), ENTRIES("entries"), READING("reading") }

    /** What is missing and what one can do; [action] is "wear", "sync", "connect", "enter" or "none". */
    data class Missing(val text: String, val hint: String?, val action: String)

    /** Null when nothing is missing. */
    fun missing(need: Need, have: Int = 0, needed: Int = 0, hasSource: Boolean = true, syncPending: Boolean = false): Missing? {
        val args = JSONObject().put("kind", need.wire).put("have", have).put("need", needed)
            .put("hasSource", hasSource).put("syncPending", syncPending)
        return runCatching {
            val o = JSONObject(SwiftCore.call("chart.missing", args.toString()) ?: return null)
            Missing(o.getString("text"), if (o.has("hint") && !o.isNull("hint")) o.getString("hint") else null, o.optString("action"))
        }.getOrNull()
    }

    /**
     * Why today has no value of [metric] (a core `MetricStates.Metric`: "charge", "sleep", "hrv", "stress" and so on), with
     * what to do about it, from what is stored. [connected] is whether the strap is connected right now, null where nobody
     * asked: without it no more minutes of wear are promised. Null when there is a value. Blocking: never on the main thread.
     */
    fun state(context: android.content.Context, metric: String, connected: Boolean? = null): Missing? {
        if (!SwiftCore.available) return null
        CoreRead.open(context)
        val prefs = com.noop.ui.NoopPrefs.of(context)
        val args = JSONObject().put("metrics", JSONArray(listOf(metric)))
            .put("hrvEpoch", prefs.getLong(com.noop.analytics.Baselines.hrvBaselineEpochKey, 0L).toDouble())
            .put("recoveryEpoch", prefs.getLong(com.noop.analytics.Baselines.recoveryBaselineEpochKey, 0L).toDouble())
            .put("personalBaseline", com.noop.ui.NoopPrefs.stressPersonalBaseline(context))
        connected?.let { args.put("connected", it) }
        val window = CoreRhythm.notificationArgs(context)
        for (key in listOf("alarmWakeMinute", "sleepNeedMinutes")) window.opt(key)?.let { args.put(key, it) }
        return runCatching {
            val o = JSONObject(SwiftCore.call("values.states", args.toString())!!).getJSONObject(metric)
            val id = o.getJSONObject("state").getString("id")
            if (id == "measured" || id == "estimated" || o.isNull("text")) return null
            Missing(o.getString("text"), if (o.has("nextText") && !o.isNull("nextText")) o.getString("nextText") else null,
                    if (id == "notLoaded" || id == "notConnected") "sync" else "wear")
        }.getOrNull()
    }

    /** How far apart two readings of a curve laid over another one may lie and still be joined, in seconds. */
    fun joins(kind: Kind, times: List<Long>): Long = runCatching {
        JSONObject(SwiftCore.call("chart.joins", JSONObject().put("kind", kind.wire).put("times", JSONArray(times)).toString())!!).getLong("joins")
    }.getOrDefault(0L)

    /** What the value [key] means and how it is made; null for a value that only has a number to say. */
    fun meaning(key: String): Pair<String, String>? = runCatching {
        val o = JSONObject(SwiftCore.call("chart.meaning", JSONObject().put("key", key).toString()) ?: return null)
        o.getString("means") to o.getString("made")
    }.getOrNull()
}
