package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * The day page from the shared core (`day.page`, `day.week`): the pulse line, its rows and what stands beside them, the
 * same as on the iPhone (`DayTrail`, `DayPage`). The host hands in what its pages already read; here is only the wire.
 * Blocking; call off the main thread.
 */
object CoreDayPage {
    enum class State { SILENT, AWAKE, ASLEEP, AHEAD }

    data class Entry(
        val id: String,
        /** night, nap, workout, meal, drinks, caffeine, weight, ecg, fast, moment, bedtime, planned or plan. */
        val kind: String,
        val start: Long, val end: Long?, val title: String, val detail: String?, val value: String?, val refs: List<String>,
        /** Planned, not happened. */
        val ahead: Boolean, val sport: String?,
        /** Ticked off or still open; null for what cannot be ticked off. */
        val done: Boolean? = null,
    )

    /** One stretch of the page: an entry's ([entry]), an empty one, or now. */
    data class Row(val id: String, val kind: String, val entry: String?, val from: Long, val to: Long, val ahead: Boolean, val minHeight: Float,
                   /** One plain line, not a card. */
                   val quiet: Boolean = false)

    /** The pulse before, during and after an entry. */
    data class Around(val before: Int?, val during: Int?, val after: Int?)

    data class Page(val from: Long, val to: Long, val now: Long, val step: Long, val levels: List<Double?>, val states: List<State>,
                    val rows: List<Row>, val entries: List<Entry>, val around: Map<String, Around>) {
        /** The colour level at a moment, between its two points where both were measured. */
        fun level(at: Long): Double? {
            val index = ((at - from) / step).toInt()
            val here = levels.getOrNull(index) ?: return null
            val next = levels.getOrNull(index + 1) ?: return here
            return here + (next - here) * ((at - from) % step).toDouble() / step
        }

        fun state(at: Long): State = states.getOrElse(((at - from) / step).toInt().coerceIn(0, (states.size - 1).coerceAtLeast(0))) { State.SILENT }
    }

    fun page(args: JSONObject): Page? = SwiftCore.call("day.page", args.toString())?.let(::parse)

    /** Seven days from [start], each in 24 hours of colour levels; null where nothing was measured. */
    fun week(start: String, zoneLowerBpm: List<Double>, resting: Double?): List<List<Double?>>? = runCatching {
        val args = JSONObject().put("start", start).put("zoneLowerBpm", JSONArray(zoneLowerBpm)).putOpt("restingHR", resting)
        val days = JSONObject(SwiftCore.call("day.week", args.toString())!!).getJSONArray("days")
        (0 until days.length()).map { days.getJSONArray(it).levels() }
    }.getOrNull()

    /** The time a place in a row stands for, [at] from 0 to 1, to the quarter hour as on the iPhone. */
    fun moment(row: Row, at: Float): Long = runCatching {
        JSONObject(SwiftCore.call("day.moment", JSONObject().put("from", row.from).put("to", row.to).put("at", at.toDouble()).toString())!!).getLong("ts")
    }.getOrDefault(row.from)

    internal fun parse(json: String): Page? = runCatching {
        val o = JSONObject(json)
        fun JSONObject.text(key: String) = if (isNull(key)) null else optString(key).takeIf { it.isNotEmpty() }
        fun JSONObject.long(key: String) = if (isNull(key)) null else optLong(key)
        fun JSONObject.int(key: String) = if (isNull(key)) null else optInt(key)
        fun <T> JSONArray.each(read: (JSONObject) -> T) = (0 until length()).map { read(getJSONObject(it)) }
        val states = o.getJSONArray("states")
        val around = o.getJSONObject("around")
        Page(o.getLong("from"), o.getLong("to"), o.getLong("now"), o.getLong("step"), o.getJSONArray("levels").levels(),
             (0 until states.length()).map { State.valueOf(states.getString(it).uppercase()) },
             o.getJSONArray("rows").each { r ->
                 Row(r.getString("id"), r.getString("kind"), r.text("entry"), r.getLong("from"), r.getLong("to"), r.getBoolean("ahead"), r.getDouble("minHeight").toFloat(), r.optBoolean("quiet"))
             },
             o.getJSONArray("entries").each { e ->
                 val refs = e.optJSONArray("refs") ?: JSONArray()
                 Entry(e.getString("id"), e.getString("kind"), e.getLong("start"), e.long("end"), e.getString("title"), e.text("detail"), e.text("value"),
                       (0 until refs.length()).map(refs::getString), e.optBoolean("ahead"), e.text("sport"), if (e.isNull("done")) null else e.optBoolean("done"))
             },
             around.keys().asSequence().associateWith { key -> around.getJSONObject(key).let { Around(it.int("before"), it.int("during"), it.int("after")) } })
    }.getOrNull()

    private fun JSONArray.levels(): List<Double?> = (0 until length()).map { if (isNull(it)) null else getDouble(it) }
}
