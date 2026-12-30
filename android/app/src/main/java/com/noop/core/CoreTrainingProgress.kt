package com.noop.core

import android.content.Context
import com.noop.ui.NoopPrefs
import com.noop.ui.UnitPrefs
import org.json.JSONArray
import org.json.JSONObject

/** "Your progress" (iOS `TrainingProgressModel`): each lift and sport as a track, read and worded by the core. */
object CoreTrainingProgress {
    /** The wearer's chosen tracks, one id per line. Empty means the app chooses. */
    const val CHOSEN = "trainingProgress.tracks"

    data class Point(val day: String, val startTs: Long, val value: Double, val text: String)

    data class Track(val id: String, val name: String, val isLift: Boolean, val modality: String?, val direction: String,
                     val verdict: String, val detail: String, val measureTitle: String, val explanation: String,
                     val lowerIsBetter: Boolean, val unit: String, val decimals: Int, val curve: List<Double>,
                     val points: List<Point>, val best: Point?)

    data class Page(val tracks: List<Track>, val shown: List<String>)

    fun read(context: Context, dismissedWorkouts: List<String>): Page? {
        val chosen = NoopPrefs.of(context).getString(CHOSEN, "").orEmpty().split("\n").filter { it.isNotEmpty() }
        val args = JSONObject().put("chosen", JSONArray(chosen)).put("dismissedWorkouts", JSONArray(dismissedWorkouts))
            .put("distanceUnit", UnitPrefs.distanceSystem(context).raw)
        return SwiftCore.call("training.progress", args.toString())?.let(::parse)
    }

    /** What is shown first after a tap on the star of [id]; the core holds the rule (never none, never past four). */
    fun toggle(context: Context, id: String, shown: List<String>): List<String> {
        val answer = SwiftCore.call("training.progressToggle", JSONObject().put("id", id).put("shown", JSONArray(shown)).toString())
            ?.let { runCatching { JSONObject(it).getJSONArray("shown") }.getOrNull() } ?: return shown
        val next = List(answer.length()) { answer.getString(it) }
        NoopPrefs.of(context).edit().putString(CHOSEN, next.joinToString("\n")).apply()
        return next
    }

    internal fun parse(json: String): Page? = runCatching {
        val o = JSONObject(json)
        val tracks = o.getJSONArray("tracks")
        val shown = o.getJSONArray("shown")
        Page(List(tracks.length()) { track(tracks.getJSONObject(it)) }, List(shown.length()) { shown.getString(it) })
    }.getOrNull()

    private fun track(o: JSONObject): Track {
        val points = o.getJSONArray("points").let { a ->
            List(a.length()) { i -> a.getJSONObject(i).let { Point(it.getString("day"), it.getLong("startTs"), it.getDouble("value"), it.getString("text")) } }
        }
        return Track(o.getString("id"), o.getString("name"), o.getBoolean("isLift"), o.optString("modality").ifEmpty { null },
                     o.getString("direction"), o.getString("verdict"), o.getString("detail"), o.getString("measureTitle"),
                     o.getString("explanation"), o.getBoolean("lowerIsBetter"), o.getString("unit"), o.getInt("decimals"),
                     o.getJSONArray("curve").let { a -> List(a.length()) { a.getDouble(it) } }, points,
                     points.getOrNull(o.optInt("best", -1)))
    }
}
