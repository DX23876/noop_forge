package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.str
import org.json.JSONObject

/** Medals (`medals.*`) and the suggestion for the week (`quests.*`; core-round-b.md, 4). */
object CoreMedals {
    suspend fun seen(context: Context, ids: List<String>): CoreAnswer = CoreAsk.ask(context, "medals.seen", args("ids" to ids))

    /** The growing medals, one per thing that adds up (`MedalCollection` in the core); the words and units are the core's. */
    suspend fun series(context: Context): CoreAnswer = CoreAsk.ask(context, "medals.series", JSONObject(), Needs.Guidance)

    /** [stage] is the look, 1 to 5; [day] is empty for a step still ahead. */
    data class Step(val id: String, val figure: String, val unit: String?, val stage: Int, val glass: Float, val rarity: String, val day: String, val isNew: Boolean)
    /** One best or one reached goal that stands behind a medal. */
    data class Moment(val title: String, val value: String?, val detail: String)
    /** [name] is what the medal is called, [title] what it counts, [progress] "340 of 500 km". */
    data class Series(val id: String, val area: String, val frame: String, val colours: List<String>, val picture: String, val name: String, val title: String, val line: String, val have: String, val progress: String,
                      val next: String?, val share: Double, val steps: List<Step>, val ahead: Step?, val moments: List<Moment>)
    data class Area(val id: String, val title: String, val series: List<Series>)
    /** [near]: the next medals within reach, at most three. [seenIds]: what to mark as seen once the page was open. */
    data class Collection(val areas: List<Area>, val near: List<Series>, val newIds: List<String>, val seenIds: List<String>)

    fun collection(answer: CoreAnswer): Collection? = answer.json?.takeIf { it.has("areas") }?.let { c ->
        Collection(c.optJSONArray("areas").jsonObjects().map { a ->
            Area(a.optString("id"), a.optString("title"), a.optJSONArray("series").jsonObjects().map(::seriesOf))
        }, c.optJSONArray("near").jsonObjects().map(::seriesOf), c.optJSONArray("newIds").jsonStrings(), c.optJSONArray("seenIds").jsonStrings())
    }

    internal fun seriesOf(s: JSONObject) =
        Series(s.optString("id"), s.optString("area"), s.optString("frame"), s.optJSONArray("colours").jsonStrings(), s.optString("picture"), s.optString("name"), s.optString("title"), s.optString("line"), s.optString("have"),
               s.optString("progress"), s.str("next"),
               s.dbl("share") ?: 0.0, s.optJSONArray("steps").jsonObjects().map(::step), s.optJSONObject("ahead")?.let(::step),
               s.optJSONArray("moments").jsonObjects().map { Moment(it.optString("title"), it.str("value"), it.optString("detail")) })

    private fun step(o: JSONObject) =
        Step(o.optString("id"), o.optString("figure"), o.str("unit"), o.optInt("stage", 1).coerceIn(1, 5), o.optDouble("glass", 0.5).toFloat(), o.optString("rarity"), o.optString("day"), o.optBoolean("isNew"))
}

object CoreQuests {
    enum class Choice { accepted, dismissed, open }
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "quests.read", JSONObject(), Needs.Guidance)
    suspend fun choose(context: Context, kind: String, choice: Choice): CoreAnswer =
        CoreAsk.ask(context, "quests.choose", args("kind" to kind, "choice" to choice.name), Needs.Guidance)

    data class Quest(val id: String, val title: String, val value: String, val usual: String, val soFar: String?, val share: Double, val done: Boolean)
    /** The one card on My goals (`WeekSuggestion`); [state] is offer, taken, rest or learning. */
    data class Card(val state: String, val title: String, val quests: List<Quest>, val text: String?, val have: Int, val need: Int, val photo: String)

    fun card(answer: CoreAnswer): Card? = answer.json?.optJSONObject("card")?.let { c ->
        Card(c.optString("state"), c.optString("title"), c.optJSONArray("quests").jsonObjects().map {
            Quest(it.optString("id"), it.optString("title"), it.optString("value"), it.optString("usual"), it.str("soFar"), it.dbl("share") ?: 0.0, it.optBoolean("done"))
        }, c.str("text"), c.optInt("have"), c.optInt("need"), c.optString("photo"))
    }
}
