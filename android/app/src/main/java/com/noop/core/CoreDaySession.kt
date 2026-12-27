package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** The session of a day without a plan (`studio.day.*`; core-running.md, 5). `studio.load` comes first ([CoreStudio.load]). */
object CoreDaySession {
    suspend fun today(context: Context, minutes: Int? = null, place: String? = null): CoreAnswer =
        CoreAsk.ask(context, "studio.day.today", args("minutes" to minutes, "place" to place), Needs.Studio)

    /** [session] as [today] gave it. Answers how it starts: `routine` with its id, or `guided`. */
    suspend fun start(context: Context, session: JSONObject): CoreAnswer = CoreAsk.ask(context, "studio.day.start", args("session" to session), Needs.Studio)
}
