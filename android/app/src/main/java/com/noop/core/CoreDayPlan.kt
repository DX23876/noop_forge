package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** What the wearer plans for a day, from the shared core (`dayplan.*`, `DayPlan`). */
object CoreDayPlan {
    /** A plan on one day. */
    data class Occurrence(val planId: String, val title: String, val day: String, val minute: Int, val at: Long, val durationMin: Int?, val repeats: Boolean, val remindAt: Long?) {
        val id: String get() = "$planId|$day"
    }

    /** What is planned after [today], each plan once. Null: not read. */
    fun upcoming(context: Context, today: String): List<Occurrence>? = CoreAsk.now(context, "dayplan.upcoming", args("today" to today)).list()

    /** The open plans whose reminder comes after [after]. Blocking: the scheduler runs on a thread of its own. */
    fun reminders(context: Context, after: Long): List<Occurrence>? = CoreAsk.now(context, "dayplan.reminders", args("after" to after)).list()

    suspend fun get(context: Context, id: String): JSONObject? = CoreAsk.ask(context, "dayplan.get", args("id" to id)).json

    /** [entry]: `title`, `day`, `minute`, `durationMin`, `weekdays`, `endDay`, `remindBefore`; with `id` and `from` the plan is changed from that day on. */
    suspend fun save(context: Context, entry: JSONObject): CoreAnswer = CoreAsk.ask(context, "dayplan.save", entry)
    suspend fun done(context: Context, id: String, day: String, done: Boolean): CoreAnswer = CoreAsk.ask(context, "dayplan.done", args("id" to id, "day" to day, "done" to done))
    suspend fun remove(context: Context, id: String, day: String, onlyThisDay: Boolean): CoreAnswer =
        CoreAsk.ask(context, "dayplan.remove", args("id" to id, "day" to day, "onlyThisDay" to onlyThisDay))

    private fun CoreAnswer.list(): List<Occurrence>? = rows?.let { a -> (0 until a.length()).map { parse(a.getJSONObject(it)) } }

    internal fun parse(o: JSONObject): Occurrence = Occurrence(
        o.getString("planId"), o.getString("title"), o.getString("day"), o.getInt("minute"), o.getLong("at"),
        if (o.isNull("durationMin")) null else o.optInt("durationMin"), o.optBoolean("repeats"), if (o.isNull("remindAt")) null else o.optLong("remindAt"))
}
