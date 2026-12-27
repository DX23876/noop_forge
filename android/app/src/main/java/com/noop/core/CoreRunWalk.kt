package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** Run with walking breaks (`studio.runWalk.*`; core-running.md, 1). `studio.load` comes first ([CoreStudio.load]). */
object CoreRunWalk {
    suspend fun offer(context: Context): CoreAnswer = ask(context, "offer", JSONObject())

    /** [now] is the answer to the page's question (null while the older running plan says the step), [days] the weekdays, two to four. */
    suspend fun start(context: Context, now: String?, days: List<Int>): CoreAnswer = ask(context, "start", args("now" to now, "days" to days))
    suspend fun state(context: Context): CoreAnswer = ask(context, "state", JSONObject())

    /** After every session. [answer] is how it went (`managed`, `again`, `painful`), when somebody said so. */
    suspend fun finish(context: Context, week: Int, sessionId: String, seconds: Int, finished: Boolean, answer: String? = null): CoreAnswer =
        ask(context, "finish", args("week" to week, "sessionId" to sessionId, "seconds" to seconds, "finished" to finished, "answer" to answer))

    /** The programme's run a recorded workout stands for (`ask` in the answer, missing for any other), and with [answer] how it went. */
    suspend fun ask(context: Context, startTs: Long, answer: String? = null): CoreAnswer = ask(context, "ask", args("startTs" to startTs, "answer" to answer))

    /** `again`, `easier` or `harder`. */
    suspend fun change(context: Context, change: String): CoreAnswer = ask(context, "change", args("change" to change))

    /** Walking breaks in the easy and long runs of another plan; without [choice] only reads. */
    suspend fun breaks(context: Context, choice: String? = null): CoreAnswer = ask(context, "breaks", args("choice" to choice))

    /** Takes the walking breaks out of the plan again. */
    suspend fun noBreaks(context: Context): CoreAnswer = ask(context, "breaks", JSONObject().put("choice", JSONObject.NULL))

    private suspend fun ask(context: Context, op: String, given: JSONObject): CoreAnswer = CoreAsk.ask(context, "studio.runWalk.$op", given, Needs.Studio)
}
