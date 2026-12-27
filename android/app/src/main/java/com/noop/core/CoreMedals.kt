package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** Medals (`medals.*`) and the suggestion for the week (`quests.*`; core-round-b.md, 4). */
object CoreMedals {
    /** Goes through the whole training history: when the page opens and after a workout was saved or deleted. */
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "medals.read", JSONObject(), Needs.Guidance)
    suspend fun seen(context: Context, ids: List<String>): CoreAnswer = CoreAsk.ask(context, "medals.seen", args("ids" to ids))
}

object CoreQuests {
    enum class Choice { accepted, dismissed, open }
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "quests.read", JSONObject(), Needs.Guidance)
    suspend fun choose(context: Context, kind: String, choice: Choice): CoreAnswer =
        CoreAsk.ask(context, "quests.choose", args("kind" to kind, "choice" to choice.name), Needs.Guidance)
}
