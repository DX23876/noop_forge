package com.noop.ui.forge

import com.noop.analytics.RouteMath
import com.noop.analytics.RouteMath.LatLng
import com.noop.core.CoreStudio.dbl
import com.noop.core.CoreStudio.objects
import com.noop.core.CoreStudio.str
import com.noop.core.CoreStudio.strings
import com.noop.core.StudioText
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitSystem
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * One way as its page shows it, whatever it comes from: a route the wearer took, the course of a race, a suggestion for a session
 * or a new loop. The iPhone's `ShownWay`.
 *
 * [id] is how the way is named when a workout follows it: `session:<device|start|sport>`, `course:<id>` or `line:<polyline>`.
 *
 * Analysis migration required: no. Presentation only.
 */
internal class ShownWay(val id: String, val title: String, val polyline: String, val facts: List<Fact>, val notes: List<String> = emptyList(),
                        /** "Used 12 times", for a row. */ val taken: String? = null, /** The last workout on it. */ val workout: Workout? = null,
                        /** Set when the way comes out of map data. */ val credit: String? = null,
                        /** For a session: why it fits and how far off it starts. */ val fits: List<String> = emptyList(),
                        /** Set for a route the wearer planned: it can be changed, deleted and given on as a file. */ val plannedId: String? = null,
                        /** What a file or a picture of it leaves out. */ val exportNote: String? = null,
                        /** The sport it is meant for (`PlannedDay.Family`). */ val family: String? = null, /** Following asks for a line of some length. */ val canBeFollowed: Boolean = true) {
    class Fact(val label: String, val value: String)

    class Workout(val startTs: Long, val sport: String) {
        companion object {
            /** "device|start|sport", as the core names a session. */
            fun of(sessionId: String): Workout? = sessionId.split("|", limit = 3).takeIf { it.size == 3 }?.let { p -> p[1].toLongOrNull()?.let { Workout(it, p[2]) } }
        }
    }

    val line: List<LatLng> by lazy { runCatching { RouteMath.decode(polyline) }.getOrDefault(emptyList()) }
    /** The two figures that tell it from the others, for a row. A name of the wearer's own does not say how far it is. */
    val summary: String get() = facts.drop(if (plannedId == null) 1 else 0).take(2).joinToString(" · ") { it.value }

    /** As the core names it; a planned route by its own id, because its line does not hold the heights. */
    val ref: String get() = plannedId?.let { "plan:$it" } ?: id
    /** The figures with the time that came out section by section, where there is one. */
    fun facts(seconds: Double?): List<Fact> {
        val own = time(seconds, null) ?: return facts
        return facts.map { if (it.label == own.label) own else it }
    }

    companion object {
        /** Of `routes.own`. */
        fun own(wire: JSONObject, families: Map<String, String>, units: UnitSystem): ShownWay? {
            val r = wire.optJSONObject("route") ?: return null
            val far = distance(r, units)
            return ShownWay("session:${r.optString("sessionId")}", listOfNotNull(families[r.optString("family")], far).joinToString(", "), wire.optString("polyline"),
                listOf(Fact(StudioText.t("Distance"), far), climb(r, wire, units), shape(r), Fact(StudioText.t("Times taken"), wire.optString("usesText")), last(r)),
                taken = wire.str("usesText"), workout = Workout.of(r.optString("sessionId")))
        }

        /** A planned route of `routes.own`; [seconds] at the wearer's own pace, where it is known. */
        fun planned(wire: JSONObject, families: Map<String, String>, units: UnitSystem, seconds: Double? = null): ShownWay {
            val far = distance(wire, units)
            val family = wire.optString("family")
            val sport = families[family] ?: wire.optString("title")
            return ShownWay("line:${wire.optString("polyline")}", wire.optString("name").ifEmpty { "$sport, $far" }, wire.optString("polyline"),
                listOfNotNull(Fact(StudioText.t("Distance"), far), Fact(StudioText.t("Climb"), climbWords(wire, units)), time(seconds, null), Fact(StudioText.t("Sport"), sport), shape(wire)),
                listOfNotNull(wire.str("bareText")), exportNote = wire.str("exportText"),
                taken = StudioText.t("Planned by you"), credit = wire.str("creditText"), plannedId = wire.optString("id"), family = family, canBeFollowed = wire.optBoolean("canBeFollowed"))
        }

        /** Climb out of map data or a file, rounded, in the wearer's unit. */
        fun climbWords(wire: JSONObject, units: UnitSystem): String =
            wire.dbl("climbAboutM")?.takeIf { it > 0 }?.let { StudioText.t("About %@", UnitFormatter.elevationFromMeters(it, units)) } ?: wire.optString("climbText")

        fun course(wire: JSONObject, units: UnitSystem): ShownWay? {
            val c = wire.optJSONObject("course") ?: return null
            return ShownWay("course:${c.optString("id")}", c.optString("name"), wire.optString("polyline"),
                listOf(Fact(StudioText.t("Distance"), distance(c, units)), climb(c, wire, units)), listOf(StudioText.t("The course of your race, from the file you loaded.")))
        }

        /** Of `routes.suggest`. */
        fun suggestion(wire: JSONObject, units: UnitSystem): ShownWay? {
            val s = wire.optJSONObject("suggestion") ?: return null
            val far = distance(s, units)
            return ShownWay("session:${s.optString("sessionId")}", far, wire.optString("polyline"),
                listOfNotNull(Fact(StudioText.t("Distance"), far), climb(s, wire, units), time(s.dbl("fromSeconds"), s.dbl("toSeconds")), shape(s),
                              Fact(StudioText.t("Times taken"), wire.optString("usesText")), last(s)),
                listOfNotNull(wire.str("whyText")), workout = Workout.of(s.optString("sessionId")),
                fits = listOfNotNull(wire.str("whyText"), s.dbl("awayM")?.let { StudioText.t("Starts %@ from you", UnitFormatter.distanceFromMeters(it, units)) }))
        }

        /** Of `loops.find`. */
        fun loop(wire: JSONObject, credit: String?, units: UnitSystem): ShownWay? {
            val l = wire.optJSONObject("loop") ?: return null
            val far = UnitFormatter.distanceFromMeters(l.optDouble("meters"), units)
            return ShownWay("line:${wire.optString("polyline")}", far, wire.optString("polyline"),
                listOfNotNull(Fact(StudioText.t("Distance"), far),
                              Fact(StudioText.t("Climb"), StudioText.t("About %@", UnitFormatter.elevationFromMeters(l.optDouble("climbAboutM"), units))),
                              time(l.dbl("seconds"), null), Fact(StudioText.t("Up and down"), wire.optString("terrainText")), Fact(StudioText.t("Surface"), wire.optString("groundText")),
                              wire.str("knownText")?.let { Fact(StudioText.t("Known ways"), it) }),
                wire.optJSONArray("noteTexts").strings(), taken = wire.str("knownText"), credit = credit)
        }

        /** The beginning of an own way there and back; [own] is `own` of `loops.find`. */
        fun turned(wire: JSONObject, own: JSONObject, units: UnitSystem): ShownWay? {
            val t = wire.optJSONObject("turned") ?: return null
            val far = distance(t, units)
            val turn = UnitFormatter.distanceFromMeters(t.optDouble("turnsAtM"), units)
            val after = own.optString("turnsAfterText")
            return ShownWay("line:${wire.optString("polyline")}", far, wire.optString("polyline"),
                listOfNotNull(Fact(StudioText.t("Distance"), far), Fact(StudioText.t("Shape"), own.optString("shapeText")), Fact(after, turn), time(t.dbl("seconds"), null),
                              Fact(StudioText.t("Times taken"), wire.optString("usesText"))),
                listOf(own.optString("whyTurnedText")), taken = listOf(after, turn).joinToString(" "), workout = Workout.of(t.optString("sessionId")),
                family = wire.str("family"))
        }

        private fun distance(json: JSONObject, units: UnitSystem) = UnitFormatter.distanceFromMeters(json.optDouble("distanceM"), units)

        private fun climb(json: JSONObject, wire: JSONObject, units: UnitSystem) = Fact(StudioText.t("Climb"),
            json.dbl("climbM")?.let { UnitFormatter.elevationFromMeters(it, units) } ?: wire.str("climbUnknownText").orEmpty())

        private fun shape(json: JSONObject) = Fact(StudioText.t("Shape"), StudioText.t(if (json.optBoolean("isLoop")) "Loop" else "One way"))
        private fun last(json: JSONObject) = Fact(StudioText.t("Last time"), dayAndMonth(json.optString("lastDay")))

        private fun time(from: Double?, to: Double?): Fact? {
            val first = durationWords((from ?: return null) / 60)
            val last = to?.let { durationWords(it / 60) }?.takeIf { it != first }
            return Fact(StudioText.t("Time"), last?.let { StudioText.t("%@ to %@", first, it) } ?: first)
        }

        /** "2026-05-14" as "14 May". */
        private fun dayAndMonth(day: String): String = runCatching {
            val locale = Locale.getDefault()
            LocalDate.parse(day).format(DateTimeFormatter.ofPattern(android.text.format.DateFormat.getBestDateTimePattern(locale, "dMMM"), locale))
        }.getOrDefault(day)
    }
}

/** What `routes.own` answered, ready to draw. */
internal class OwnWays(val planned: List<ShownWay>, val courses: List<ShownWay>, val routes: List<Pair<String, ShownWay>>, val families: List<Pair<String, String>>, val emptyText: String,
                       /** For `routes.shelf`, as they came. */ val items: JSONArray, val few: Int, /** The orders the list can stand in. */ val orders: List<Pair<String, String>>) {
    /** Every route by the name the core gives it. */
    val byRef: Map<String, ShownWay> = (planned + courses + routes.map { it.second }).associateBy { it.ref }

    /** One route of a sorted list. */
    class Row(val way: ShownWay, val isFavourite: Boolean, val awayM: Double?)

    /** What `routes.shelf` answered. */
    fun rows(json: JSONObject): List<Row> = json.optJSONArray("rows").objects().mapNotNull { r -> byRef[r.optString("id")]?.let { Row(it, r.optBoolean("isFavourite"), r.dbl("awayM")) } }

    companion object {
        fun of(json: JSONObject, units: UnitSystem): OwnWays {
            val families = json.optJSONArray("families").objects().map { it.optString("id") to it.optString("text") }
            val words = families.toMap()
            return OwnWays(json.optJSONArray("planned").objects().map { ShownWay.planned(it, words, units) }, json.optJSONArray("courses").objects().mapNotNull { ShownWay.course(it, units) },
                           json.optJSONArray("routes").objects().mapNotNull { r -> ShownWay.own(r, words, units)?.let { (r.optJSONObject("route")?.optString("family") ?: "") to it } }, families, json.optString("emptyText"),
                           json.optJSONArray("items") ?: JSONArray(), json.optInt("few", 6), json.optJSONArray("orders").objects().map { it.optString("id") to it.optString("text") })
        }
    }
}
