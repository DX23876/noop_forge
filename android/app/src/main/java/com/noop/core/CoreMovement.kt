package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/**
 * The ready programmes and the movement check (`plan.movement.*`). Every word, picture name and value comes finished from the core.
 * [demo] is a state for a photo round.
 *
 * Analysis migration required: no.
 */
object CoreMovement {
    suspend fun page(context: Context, demo: String? = null): CoreAnswer = CoreAsk.ask(context, "plan.movement.page", args("demo" to demo))

    /** The programmes kept for today. */
    suspend fun today(context: Context, demo: String? = null): CoreAnswer = CoreAsk.ask(context, "plan.movement.today", args("demo" to demo))

    /** One programme as `detail`, and its `session` for the guided player. */
    suspend fun detail(context: Context, id: String, demo: String? = null): CoreAnswer =
        CoreAsk.ask(context, "plan.movement.detail", args("id" to id, "demo" to demo))

    /** Keeps the programme on [days] (Monday 1); none lets it go. Answers like [detail]. */
    suspend fun keep(context: Context, id: String, days: List<Int>): CoreAnswer =
        CoreAsk.ask(context, "plan.movement.days", args("id" to id, "days" to days))

    suspend fun check(context: Context, demo: String? = null): CoreAnswer = CoreAsk.ask(context, "plan.movement.check", args("demo" to demo))

    /** Each result names its `test` with `left`, `right` or `hurt`. Answers like [check]. */
    suspend fun keepCheck(context: Context, results: List<JSONObject>): CoreAnswer =
        CoreAsk.ask(context, "plan.movement.keepCheck", args("results" to results))

    suspend fun deleteCheck(context: Context, day: String): CoreAnswer = CoreAsk.ask(context, "plan.movement.deleteCheck", args("day" to day))
}
