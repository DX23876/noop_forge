package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONArray
import org.json.JSONObject

/** Best times and stretches walked or run again (`routes.*`; core-endurance.md, 1). [CoreRouteRefresh] keeps what they read up to date. */
object CoreRoutes {
    /** One pass over workouts whose way is new. Blocking: only [CoreRouteRefresh] calls it. */
    internal fun refresh(context: Context, limit: Int): CoreAnswer = CoreAsk.now(context, "routes.refresh", args("limit" to limit))
    /** The points of a workout `refresh` asked for; an empty list when there are none. Blocking. */
    internal fun put(context: Context, workout: CoreWorkoutKey, points: List<CoreFix>): CoreAnswer =
        CoreAsk.now(context, "routes.put", workout.into(args("points" to points.wire())))

    /** [family] is a `PlannedDay.Family`: `running`, `cycling`, `walking`, `hiking` and so on. */
    suspend fun best(context: Context, family: String): CoreAnswer = CoreAsk.ask(context, "routes.best", args("family" to family))
    /** A list ([CoreAnswer.rows]). */
    suspend fun session(context: Context, workout: CoreWorkoutKey): CoreAnswer = CoreAsk.ask(context, "routes.session", workout.into(JSONObject()))
    /** The way of a session with its metres, to mark a stretch: `meters` and `points` (`lat`, `lon`, `m`); no `json` when it holds none. */
    suspend fun way(context: Context, workout: CoreWorkoutKey): CoreAnswer = CoreAsk.ask(context, "routes.way", workout.into(JSONObject()))
    suspend fun stretches(context: Context, family: String): CoreAnswer = CoreAsk.ask(context, "routes.stretches", args("family" to family))

    /** [stretch] as it came; also renames. */
    suspend fun nameStretch(context: Context, stretch: JSONObject, name: String): CoreAnswer =
        CoreAsk.ask(context, "routes.nameStretch", args("stretch" to stretch, "name" to name))
    suspend fun markStretch(context: Context, workout: CoreWorkoutKey, fromM: Double, toM: Double, name: String): CoreAnswer =
        CoreAsk.ask(context, "routes.markStretch", workout.into(args("fromM" to fromM, "toM" to toM, "name" to name)))
    suspend fun forgetStretch(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "routes.forgetStretch", args("id" to id))

    /** Every own way once and the courses of the wearer's races, with the words of their sports. */
    suspend fun own(context: Context): CoreAnswer = CoreAsk.ask(context, "routes.own")
    /** The routes of [own] that fit a search and a sport, in an [order] of its `orders`; [items] as they came. `rows` of `id`, `isFavourite` and, with a place, `awayM`. */
    suspend fun shelf(context: Context, items: JSONArray, search: String, family: String, order: String, lat: Double? = null, lon: Double? = null): CoreAnswer =
        CoreAsk.ask(context, "routes.shelf", args("items" to items, "search" to search, "family" to family, "order" to order, "lat" to lat, "lon" to lon))
    /** Whether a route is a favourite (`isFavourite`); [on] marks it or takes the mark away. [way] as pages name it. */
    suspend fun favourite(context: Context, way: String, polyline: String, on: Boolean? = null): CoreAnswer =
        CoreAsk.ask(context, "routes.favourite", args("way" to way, "polyline" to polyline, "on" to on))

    /** Own ways that fit a session of the plan (`StudioSession` as it came). */
    suspend fun suggest(context: Context, session: JSONObject, nearLat: Double? = null, nearLon: Double? = null): CoreAnswer =
        CoreAsk.ask(context, "routes.suggest", args("session" to session, "near" to near(nearLat, nearLon)))
    /** The same for a [kind] of session with its length in metres or minutes. */
    suspend fun suggest(context: Context, kind: String, family: String, meters: Double? = null, minutes: Double? = null,
                        nearLat: Double? = null, nearLon: Double? = null): CoreAnswer =
        CoreAsk.ask(context, "routes.suggest", args("kind" to kind, "family" to family, "meters" to meters, "minutes" to minutes, "near" to near(nearLat, nearLon)))

    private fun near(lat: Double?, lon: Double?): JSONObject? = if (lat == null || lon == null) null else args("lat" to lat, "lon" to lon)
}
