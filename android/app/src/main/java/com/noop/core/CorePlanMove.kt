package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** Moving a day of the plan, with what follows from it (`studio.plan.moveDay*`, `plan.day.move*`; core-training-care.md, 3). */
object CorePlanMove {
    /** Every way to move it, with its steps and warnings. Writes nothing. [plan] is the followed Studio plan as it came. */
    suspend fun studioPreview(context: Context, plan: JSONObject, from: String, to: String, sessionId: String? = null, raceDays: List<String>? = null): CoreAnswer =
        CoreAsk.ask(context, "studio.plan.moveDayPreview", args("plan" to plan, "from" to from, "to" to to, "sessionId" to sessionId, "raceDays" to raceDays), Needs.Studio)
    suspend fun studioMove(context: Context, plan: JSONObject, from: String, to: String, way: String, sessionId: String? = null, raceDays: List<String>? = null): CoreAnswer =
        CoreAsk.ask(context, "studio.plan.moveDay",
            args("plan" to plan, "from" to from, "to" to to, "way" to way, "sessionId" to sessionId, "raceDays" to raceDays), Needs.Studio)

    /** The same for the run and walk plan. [weekStart] is `monday` or `sunday`. */
    suspend fun preview(context: Context, from: String, to: String, weekStart: String, raceDays: List<String>? = null): CoreAnswer =
        CoreAsk.ask(context, "plan.day.movePreview", args("from" to from, "to" to to, "weekStart" to weekStart, "raceDays" to raceDays))
    suspend fun move(context: Context, from: String, to: String, way: String, weekStart: String, raceDays: List<String>? = null): CoreAnswer =
        CoreAsk.ask(context, "plan.day.move", args("from" to from, "to" to to, "way" to way, "weekStart" to weekStart, "raceDays" to raceDays))
}

/** A break from the plan and the way back (`plan.pause.*`; core-training-care.md, 4). */
object CorePlanPause {
    /** [reason]: `ill`, `injured`, `travelling` or `other`. Without [from] it starts today, without [back] the end is open. [parts] only with an injury. */
    data class Pause(val reason: String, val from: String? = null, val back: String? = null, val parts: List<String>? = null, val seeDoctor: Boolean? = null)

    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "plan.pause.read")
    /** What follows from it. Writes nothing. */
    suspend fun preview(context: Context, pause: Pause): CoreAnswer = CoreAsk.ask(context, "plan.pause.preview", given(pause))
    /** [id] changes or extends one. */
    suspend fun set(context: Context, pause: Pause, id: String? = null): CoreAnswer = CoreAsk.ask(context, "plan.pause.set", given(pause).apply { id?.let { put("id", it) } })
    suspend fun end(context: Context, id: String, back: String? = null, cleared: Boolean? = null): CoreAnswer =
        CoreAsk.ask(context, "plan.pause.end", args("id" to id, "back" to back, "cleared" to cleared))
    suspend fun undo(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "plan.pause.undo", args("id" to id))

    private fun given(p: Pause): JSONObject = args("reason" to p.reason, "from" to p.from, "back" to p.back, "parts" to p.parts, "seeDoctor" to p.seeDoctor)
}
