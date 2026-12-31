package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import com.noop.ui.NoopPrefs
import com.noop.ui.UnitPrefs
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Planning a route point by point (`wayplan.*`). A plan is handed back as it came; older ones are kept for undo. Nothing here goes
 * online: ways come from the map data on the phone, else the points are joined by straight lines.
 */
object CoreWayPlan {
    /** The sports a route can be planned for; a list ([CoreAnswer.rows]) of `id` and `text`. */
    suspend fun families(context: Context): CoreAnswer = CoreAsk.ask(context, "wayplan.families")
    /** The wearer's own usual pace, or nothing while it is not known. */
    suspend fun pace(context: Context, family: String): Double? =
        CoreAsk.ask(context, "wayplan.pace", args("family" to family)).json?.optDouble("metersPerSecond")?.takeIf { it > 0 }

    /** [change] names the `action` with what it needs: `add`, `insert`, `move`, `remove`, `shape`, `family`, `reverse`, `avoidSteep` (`on`); null only draws the plan again. */
    suspend fun edit(context: Context, plan: JSONObject?, change: JSONObject?, pace: Double?): CoreAnswer =
        CoreAsk.ask(context, "wayplan.edit", (change?.let { JSONObject(it.toString()) } ?: JSONObject()).with(context, pace).apply { plan?.let { put("plan", it) } })
    suspend fun open(context: Context, id: String, pace: Double? = null): CoreAnswer = CoreAsk.ask(context, "wayplan.open", args("id" to id).with(context, pace))
    suspend fun save(context: Context, plan: JSONObject, name: String, id: String?): CoreAnswer =
        CoreAsk.ask(context, "wayplan.save", args("plan" to plan, "name" to name, "id" to id))
    suspend fun delete(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "wayplan.delete", args("id" to id))

    suspend fun bring(context: Context, file: File, name: String, family: String): CoreAnswer =
        CoreAsk.ask(context, "wayplan.bring", args("file" to file.path, "name" to name, "family" to family))
    /** Several files at once, each copied to the phone with the name it had: the routes (`ids`) and what to say about it (`noteTexts`). */
    suspend fun bringAll(context: Context, files: List<Pair<File, String>>, family: String): CoreAnswer =
        CoreAsk.ask(context, "wayplan.bringAll", args("files" to JSONArray(files.map { (file, name) -> args("file" to file.path, "name" to name) }), "family" to family))
    /** Stores both parts of a plan as routes of their own, cut at the point [index]. */
    suspend fun split(context: Context, plan: JSONObject, index: Int, name: String): CoreAnswer =
        CoreAsk.ask(context, "wayplan.split", args("plan" to plan, "index" to index, "name" to name))
    /** Writes a GPX file into [directory] and names it (`path`). Not [whole]: without start, end and the private places. */
    suspend fun file(context: Context, id: String, whole: Boolean, title: String, directory: File): CoreAnswer =
        CoreAsk.ask(context, "wayplan.file", args("id" to id, "whole" to whole, "title" to title, "directory" to directory.path))

    /** How a way goes: heights, sections, pace (`WayPace`). [way] as pages name it (`session:`, `course:`, `plan:`); null where nothing is known. */
    suspend fun look(context: Context, way: String, family: String?): JSONObject? =
        CoreAsk.ask(context, "wayplan.look", args("way" to way, "family" to family)).json?.takeIf { it.length() > 0 }

    /** A workout's way against even effort (`WayAfter`); null for one without a way that can be followed again. */
    suspend fun after(context: Context, workout: CoreWorkoutKey): JSONObject? =
        CoreAsk.ask(context, "wayplan.after", workout.into(JSONObject())).json?.takeIf { it.length() > 0 }
    /** The best time over a line in its direction: `titleText`, `valueText`; null when all of it was never taken with times. */
    suspend fun best(context: Context, polyline: String, family: String?, sport: String?): JSONObject? =
        CoreAsk.ask(context, "wayplan.best", args("polyline" to polyline, "family" to family, "sport" to sport)).json?.takeIf { it.length() > 0 }

    /** What waits on a way started at a time of day (`WayOutlook`); [startMinute] null for the next quarter of an hour. Null where no pace is known. */
    suspend fun before(context: Context, way: String, family: String?, startMinute: Int?): JSONObject? =
        CoreAsk.ask(context, "wayplan.before", args("way" to way, "family" to family, "startMinute" to startMinute,
            "bodyUnit" to UnitPrefs.system(context).raw, "distanceUnit" to UnitPrefs.distanceSystem(context).raw, "temperatureUnit" to UnitPrefs.temperature(context).raw,
            "effortScale" to UnitPrefs.effortScale(context).raw, "safety" to NoopPrefs.of(context).getString(TrainingGuidancePrefs.SAFETY, null)))
            .json?.takeIf { it.has("lines") }

    /** The streets and paths around a place, out of the map data on the phone. */
    suspend fun ground(context: Context, lat: Double, lon: Double, reachM: Double): CoreAnswer =
        CoreAsk.ask(context, "wayplan.ground", args("lat" to lat, "lon" to lon, "reachM" to reachM, "folder" to CoreLoops.folder(context)))
    /** Whether the files of a workout leave out the private places; [hides] sets it. */
    suspend fun files(context: Context, hides: Boolean? = null): CoreAnswer = CoreAsk.ask(context, "wayplan.files", args("hides" to hides))

    private fun JSONObject.with(context: Context, pace: Double?): JSONObject = put("folder", CoreLoops.folder(context)).apply { pace?.let { put("metersPerSecond", it) } }
}
