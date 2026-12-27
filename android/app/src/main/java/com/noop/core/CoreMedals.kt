package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.str
import org.json.JSONObject

/** Medals (`medals.*`) and the suggestion for the week (`quests.*`; core-round-b.md, 4). */
object CoreMedals {
    /** Goes through the whole training history: when the page opens and after a workout was saved or deleted. */
    suspend fun read(context: Context): CoreAnswer = CoreAsk.ask(context, "medals.read", args("sex" to CoreYear.enteredSex(context)), Needs.Guidance)
    suspend fun seen(context: Context, ids: List<String>): CoreAnswer = CoreAsk.ask(context, "medals.seen", args("ids" to ids))

    data class Entry(val id: String, val title: String, val value: String?, val detail: String, val line: String, val isNew: Boolean)
    data class Next(val id: String, val title: String, val progress: String, val have: Int, val need: Int)
    data class Shelf(val id: String, val title: String, val empty: String, val medals: List<Entry>, val ahead: List<Next>)
    /** What the page draws, words and units written by the core (`MedalShelf`). */
    data class Shelves(val shelves: List<Shelf>, val newest: Entry?, val countText: String, val newIds: List<String>, val photo: String)

    fun shelves(answer: CoreAnswer): Shelves? = answer.json?.optJSONObject("shelf")?.let { s ->
        Shelves(s.optJSONArray("shelves").jsonObjects().map { o ->
            Shelf(o.optString("id"), o.optString("title"), o.optString("empty"), o.optJSONArray("medals").jsonObjects().map(::entry),
                  o.optJSONArray("ahead").jsonObjects().map { Next(it.optString("id"), it.optString("title"), it.optString("progress"), it.optInt("have"), it.optInt("need")) })
        }, s.optJSONObject("newest")?.let(::entry), s.optString("countText"), s.optJSONArray("newIds").jsonStrings(), s.optString("photo"))
    }

    private fun entry(o: JSONObject) =
        Entry(o.optString("id"), o.optString("title"), o.str("value"), o.optString("detail"), o.optString("line"), o.optBoolean("isNew"))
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
