package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONArray
import org.json.JSONObject

/**
 * The first setup (`onboarding.*`, core `CoreSetup`): which pages come in which order, their words, and the answers with the
 * stores they reach. The iPhone asks the same core types directly (`SetupFlow`, `SetupText`, `SetupAnswers`).
 *
 * Analysis migration required: no.
 */
object CoreSetup {
    /** [skip] is "none", "later" (a connection, passed as a whole) or "page". */
    data class Page(val id: String, val skip: String, val progress: Float, val skipsAll: Boolean, val title: String?, val line: String?)
    /** [resume] is where an interrupted setup goes on, [later] where "Set up later" leads. */
    data class Flow(val pages: List<Page>, val resume: String, val later: String)
    data class Choice(val id: String, val title: String, val line: String, val photo: String?)
    data class Value(val id: String, val title: String, val tells: String, val appears: String, val photo: String)
    data class Person(val id: String, val name: String, val greeting: String, val farewell: String, val waving: String, val calm: String, val proud: String)
    data class Words(val labels: Map<String, String>, val leadGoals: List<Choice>, val otherGoals: List<Choice>, val experience: List<Choice>,
                     val days: List<Choice>, val places: List<Choice>, val kit: List<Choice>, val values: List<Value>, val people: List<Person>)
    /** What was answered so far; [equipment] is a selection to store, null when the wearer's own stays. */
    data class Answers(val device: String?, val trains: Boolean?, val experience: String?, val days: Int?, val place: String?,
                       val homeItems: Set<String>, val picked: List<String>, val equipment: List<String>?)
    /** The last page: one next step and, where one fits, a weekly goal. */
    data class End(val title: String, val line: String, val goalTitle: String, val goalText: String?, val goalMetric: String?, val goalTarget: Int?)

    /** The setup without the core, which then has nothing to ask either: only what connects and the profile. */
    private val bare = Flow(listOf("welcome", "device", "bluetooth", "scan", "bonded", "profile", "importData", "notifications", "done").let { ids ->
        ids.mapIndexed { i, id -> Page(id, if (id == "bluetooth" || id == "scan") "later" else "none", i / (ids.size - 1f), i in 1 until ids.lastIndex, null, null) }
    }, "welcome", "profile")

    suspend fun flow(context: Context, device: String, again: Boolean, resume: String?): Flow {
        val o = CoreAsk.ask(context, "onboarding.flow", args("device" to device, "again" to again, "resume" to resume)).json ?: return bare
        val pages = o.items("pages").map {
            Page(it.getString("id"), it.getString("skip"), it.getDouble("progress").toFloat(), it.getBoolean("skipsAll"), it.text("title"), it.text("line"))
        }
        return if (pages.isEmpty()) bare else Flow(pages, o.getString("resume"), o.getString("later"))
    }

    /** The people on the pictures follow the profile's sex, which [CoreAsk] sends along. */
    suspend fun words(context: Context): Words? {
        val o = CoreAsk.ask(context, "onboarding.words").json ?: return null
        fun choices(key: String) = o.items(key).map { Choice(it.getString("id"), it.getString("title"), it.getString("line"), it.text("photo")) }
        val labels = o.getJSONObject("labels")
        return Words(labels.keys().asSequence().associateWith { labels.getString(it) }, choices("leadGoals"), choices("otherGoals"), choices("experience"),
            choices("days"), choices("places"), choices("kit"),
            o.items("values").map { Value(it.getString("id"), it.getString("title"), it.getString("tells"), it.getString("appears"), it.getString("photo")) },
            o.items("people").map {
                Person(it.getString("id"), it.getString("name"), it.getString("greeting"), it.getString("farewell"), it.getString("waving"), it.getString("calm"), it.getString("proud"))
            })
    }

    /** What is kept. */
    suspend fun answers(context: Context): Answers? = answers(context, null, emptyList())

    /** Keeps what was just answered; [equipment] is the selection the app holds now. */
    suspend fun answer(context: Context, set: JSONObject, equipment: List<String>): Answers? = answers(context, set, equipment)

    private suspend fun answers(context: Context, set: JSONObject?, equipment: List<String>): Answers? {
        val asked = JSONObject().put("equipment", JSONArray(equipment))
        if (set != null) asked.put("set", set)
        val o = CoreAsk.ask(context, "onboarding.answers", asked).json ?: return null
        val a = o.getJSONObject("answers")
        return Answers(a.text("device"), if (a.has("trains")) a.getBoolean("trains") else null, a.text("experience"),
            if (a.has("days")) a.getInt("days") else null, a.text("place"), o.strings("homeItems").orEmpty().toSet(), o.strings("picked").orEmpty(),
            o.strings("equipment"))
    }

    suspend fun end(context: Context, device: String, bonded: Boolean, again: Boolean): End? {
        val o = CoreAsk.ask(context, "onboarding.end", args("device" to device, "bonded" to bonded, "again" to again)).json ?: return null
        val goal = o.getJSONObject("goal")
        return End(o.getString("title"), o.getString("line"), o.getString("goalTitle"), goal.text("text"), goal.text("metric"),
            if (goal.has("target")) goal.getInt("target") else null)
    }

    private fun JSONObject.text(key: String): String? = if (has(key) && !isNull(key)) getString(key) else null
    private fun JSONObject.items(key: String): List<JSONObject> = optJSONArray(key)?.let { a -> List(a.length()) { a.getJSONObject(it) } }.orEmpty()
    private fun JSONObject.strings(key: String): List<String>? = optJSONArray(key)?.let { a -> List(a.length()) { a.getString(it) } }
}
