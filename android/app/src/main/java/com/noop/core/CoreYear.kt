package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.str
import com.noop.ui.ProfileStore
import org.json.JSONObject

/** The year in sport (`year.*`; core-year-routes.md). Words, units and the shares of every drawing are the core's (`YearSportDeck`). */
object CoreYear {
    /**
     * One year, or without [year] the one the page opens with. For a picture [forSharing]; heart values only with [includeHealth].
     * A map comes from [CoreWays.map] alone.
     */
    suspend fun read(context: Context, year: Int? = null, forSharing: Boolean = false, includeHealth: Boolean = false): CoreAnswer =
        CoreAsk.ask(context, "year.read", args("year" to year, "forSharing" to forSharing, "includeHealth" to includeHealth,
                                               "sex" to enteredSex(context)), Needs.Dismissed)

    /** The way to the page: `door` is missing while no year has enough. */
    suspend fun entry(context: Context): CoreAnswer = CoreAsk.ask(context, "year.entry", args(), Needs.Dismissed)

    /** What the wearer entered, empty when nothing: a default must not choose who stands on a picture. */
    internal fun enteredSex(context: Context): String = ProfileStore.from(context).enteredSex.orEmpty()

    data class Figure(val label: String, val value: String)
    data class Bar(val label: String, val share: Double?, val strong: Boolean)
    data class Chart(val kind: String, val bars: List<Bar>, val axis: List<String>)
    data class Line(val label: String, val cells: String)
    data class Row(val title: String, val detail: String?, val value: String?, val share: Double?, val mark: String?)
    data class Card(val id: String, val photo: String, val title: String, val value: String?, val aside: String?, val line: String?,
                    val before: Figure?, val figures: List<Figure>, val chart: Chart?, val grid: List<Line>, val rows: List<Row>,
                    val spoken: String?, val isHealth: Boolean)
    data class Deck(val year: Int, val title: String, val years: List<Int>, val cards: List<Card>, val undecided: String?, val empty: String?,
                    val have: Int, val need: Int, val shareNote: String, val shareHealth: String)
    data class Door(val year: Int, val title: String, val detail: String, val photo: String, val isPicture: Boolean)

    fun deck(answer: CoreAnswer): Deck? = answer.json?.optJSONObject("deck")?.let { d ->
        Deck(d.optInt("year"), d.optString("title"), d.optJSONArray("years").jsonInts(), d.optJSONArray("cards").jsonObjects().map(::card),
             d.str("undecided"), d.str("empty"), d.optInt("have"), d.optInt("need"), d.optString("shareNote"), d.optString("shareHealth"))
    }

    fun door(answer: CoreAnswer): Door? = answer.json?.optJSONObject("door")?.let {
        Door(it.optInt("year"), it.optString("title"), it.optString("detail"), it.optString("photo"), it.optBoolean("isPicture"))
    }

    private fun figure(o: JSONObject) = Figure(o.optString("label"), o.optString("value"))

    private fun card(o: JSONObject) = Card(
        o.optString("id"), o.optString("photo"), o.optString("title"), o.str("value"), o.str("aside"), o.str("line"),
        o.optJSONObject("before")?.let(::figure), o.optJSONArray("figures").jsonObjects().map(::figure),
        o.optJSONObject("chart")?.let { c ->
            Chart(c.optString("kind"), c.optJSONArray("bars").jsonObjects().map { Bar(it.optString("label"), it.dbl("share"), it.optBoolean("strong")) },
                  c.optJSONArray("axis").jsonStrings())
        },
        o.optJSONArray("grid").jsonObjects().map { Line(it.optString("label"), it.optString("cells")) },
        o.optJSONArray("rows").jsonObjects().map { Row(it.optString("title"), it.str("detail"), it.str("value"), it.dbl("share"), it.str("mark")) },
        o.str("spoken"), o.optBoolean("isHealth"))
}
