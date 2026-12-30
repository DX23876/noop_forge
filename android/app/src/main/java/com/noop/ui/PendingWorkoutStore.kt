package com.noop.ui

import com.noop.data.HrSample
import com.noop.data.WorkoutRow
import com.noop.location.RoutePoint
import com.noop.location.RoutePointStore
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** A finished recording with all it measured, before the database holds it. [row] is not scored yet. */
data class PendingWorkout(val row: WorkoutRow, val samples: List<HrSample>, val points: List<RoutePoint>, val guidance: String?,
                          /** The lane and the taps of a workout on a running track ([LiveExtras.track]). */
                          val track: String? = null,
                          /** Laps marked by hand ([AppViewModel.ActiveWorkout.marks]). */
                          val marks: String? = null)

/**
 * Finished recordings on their way into the database, one file each (iOS `PendingWorkoutCompletionStore`): written before the running
 * workout is let go, removed only after it was stored, so that neither a failed write nor the end of the app loses one.
 *
 * Analysis migration required: no.
 */
class PendingWorkoutStore(private val dir: File) {
    private fun file(p: PendingWorkout) = File(dir, "${p.row.startTs}.json")

    /** False when the phone could not write it. Whole or not at all: a file cut short by the end of the app is never read as a workout. */
    fun save(p: PendingWorkout): Boolean = runCatching {
        dir.mkdirs()
        val part = File(dir, "${p.row.startTs}.part")
        part.outputStream().use { it.write(encode(p).toByteArray()); it.fd.sync() }
        part.renameTo(file(p))
    }.getOrDefault(false)

    fun holds(p: PendingWorkout): Boolean = file(p).exists()
    fun holds(startTs: Long): Boolean = File(dir, "$startTs.json").exists()
    fun remove(p: PendingWorkout) { file(p).delete() }

    /** Oldest first. One that cannot be read stays where it is and is left out. */
    fun all(): List<PendingWorkout> = dir.listFiles().orEmpty().filter { it.name.endsWith(".json") }.sortedBy { it.name }
        .mapNotNull { f -> runCatching { decode(f.readText()) }.getOrNull() }

    companion object {
        internal fun encode(p: PendingWorkout): String = JSONObject().put("deviceId", p.row.deviceId).put("startTs", p.row.startTs).put("endTs", p.row.endTs)
            .put("sport", p.row.sport).put("source", p.row.source).putOpt("durationS", p.row.durationS).putOpt("avgHr", p.row.avgHr).putOpt("maxHr", p.row.maxHr)
            .putOpt("distanceM", p.row.distanceM).putOpt("routePolyline", p.row.routePolyline).putOpt("guidance", p.guidance).putOpt("track", p.track).putOpt("marks", p.marks)
            .put("ts", JSONArray(p.samples.map { it.ts })).put("bpm", JSONArray(p.samples.map { it.bpm })).put("points", RoutePointStore.encode(p.points))
            .put("accuracyM", JSONArray(p.points.map { it.accuracyM ?: JSONObject.NULL })).toString()

        internal fun decode(text: String): PendingWorkout {
            val o = JSONObject(text)
            fun has(k: String) = o.has(k) && !o.isNull(k)
            val device = o.getString("deviceId"); val ts = o.getJSONArray("ts"); val bpm = o.getJSONArray("bpm")
            val points = RoutePointStore.decode(o.getString("points"))
            val accuracy = o.optJSONArray("accuracyM")?.takeIf { it.length() == points.size }
            return PendingWorkout(
                WorkoutRow(deviceId = device, startTs = o.getLong("startTs"), endTs = o.getLong("endTs"), sport = o.getString("sport"), source = o.getString("source"),
                    durationS = if (has("durationS")) o.getDouble("durationS") else null, avgHr = if (has("avgHr")) o.getInt("avgHr") else null,
                    maxHr = if (has("maxHr")) o.getInt("maxHr") else null, distanceM = if (has("distanceM")) o.getDouble("distanceM") else null,
                    routePolyline = if (has("routePolyline")) o.getString("routePolyline") else null),
                samples = (0 until ts.length()).map { HrSample(deviceId = device, ts = ts.getLong(it), bpm = bpm.getInt(it)) },
                points = if (accuracy == null) points else points.mapIndexed { i, p -> p.copy(accuracyM = if (accuracy.isNull(i)) null else accuracy.getDouble(i)) },
                guidance = if (has("guidance")) o.getString("guidance") else null, track = if (has("track")) o.getString("track") else null,
                marks = if (has("marks")) o.getString("marks") else null)
        }
    }
}
