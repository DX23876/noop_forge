package com.noop.ui

import com.noop.core.StudioText
import android.content.Context
import android.content.Intent
import android.widget.Toast
import androidx.core.content.FileProvider
import com.noop.analytics.RouteMath
import com.noop.core.CoreRead
import com.noop.core.SwiftCore
import com.noop.data.WorkoutRow
import com.noop.ingest.RouteExport
import com.noop.location.RoutePointStore
import org.json.JSONArray
import org.json.JSONObject
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * Share a recorded workout route as a GPX/FIT file. Mirrors
 * [LogExport.shareStrapLog]: write the bytes to a shared cache subdir, then hand a FileProvider URI to a
 * chooser. The Swift twin is `WorkoutDetailView.exportRoute`.
 *
 * The file is built by the shared Swift `RouteExporter` (core op `export.route`), so it carries the measured
 * point times and heights from [RoutePointStore] and, in a FIT, the session's heart-rate curve, as on iOS.
 * It leaves out the wearer's private places; without the core nobody knows them, so there is no file then.
 */
object RouteExportShare {

    suspend fun share(
        context: Context,
        format: RouteExport.Format,
        track: List<RouteMath.LatLng>,
        row: WorkoutRow,
    ) {
        runCatching {
            // Named like iOS `WorkoutFileExport`: a file without a track is a workout, not a route.
            val filename = "${if (track.size >= 2) "noop-route" else "noop-workout"}-${row.startTs}.${format.ext}"
            // A long route is work, and file IO must never block the UI. Only the chooser launch stays on Main.
            val file = withContext(Dispatchers.IO) {
                val out = File(File(context.cacheDir, "exports").apply { mkdirs() }, filename)
                write(context, format, track, row, out)?.let { throw Refused(it) }
                out
            }
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
            val mime = if (format == RouteExport.Format.GPX) "application/gpx+xml" else "application/octet-stream"
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, "Forge workout route")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            context.startActivity(Intent.createChooser(send, null))
        }.onFailure {
            val text = (it as? Refused)?.text?.ifEmpty { null } ?: StudioText.t("The export file could not be created or shared.")
            Toast.makeText(context, text, Toast.LENGTH_LONG).show()
        }
    }

    /** Why there is no file; empty when only the usual sentence fits. */
    private class Refused(val text: String) : Exception()

    /** Asks the core to write the file. Null when it did, else why not. There is no other way to a file: only the core knows the private places. */
    private fun write(
        context: Context,
        format: RouteExport.Format,
        track: List<RouteMath.LatLng>,
        row: WorkoutRow,
        out: File,
    ): String? {
        if (!SwiftCore.available) return ""
        // Measured points only when they are the same fixes as the polyline the map shows.
        val all = RoutePointStore.load(context, row.startTs, row.sport)
        val part = all?.let { RoutePointStore.within(it, row.startTs, row.endTs) }?.takeIf { it.size in 2 until all.size }
        // A shortened workout: its polyline was cut from the core's copy of the way, so the measured part stands in for it.
        val measured = part ?: all?.takeIf { it.size == track.size }
        val line = part?.map { RouteMath.LatLng(it.lat, it.lon) } ?: track
        val args = JSONObject()
            .put("format", if (format == RouteExport.Format.GPX) "gpx" else "fit")
            .put("path", out.absolutePath)
            .put("startTs", row.startTs).put("endTs", row.endTs)
            .put("sport", row.sport).put("source", row.source)
            .put("lat", JSONArray(line.map { it.lat })).put("lon", JSONArray(line.map { it.lon }))
        row.distanceM?.let { args.put("distanceM", it) }
        row.energyKcal?.let { args.put("energyKcal", it) }
        row.avgHr?.let { args.put("avgHr", it) }
        row.maxHr?.let { args.put("maxHr", it) }
        if (measured != null) {
            args.put("timesMs", JSONArray(measured.map { it.tMs }))
            args.put("altitudes", JSONArray(measured.map { it.altitudeM ?: JSONObject.NULL }))
        }
        CoreRead.open(context)
        val answer = runCatching { JSONObject(SwiftCore.call("export.route", args.toString()).orEmpty()) }.getOrNull()
        return if (answer?.optBoolean("ok") == true && out.length() > 0) null else answer?.optString("text").orEmpty()
    }
}
