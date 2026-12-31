package com.noop.core

import android.content.Context
import android.net.Uri
import com.noop.ui.NoopPrefs
import java.io.ByteArrayOutputStream
import org.json.JSONArray
import org.json.JSONObject

/** Sharing, printing and reading a training plan, and a FitNotes or Strong history. Swift reads, words and stores. Call on IO. */
object CoreTrainingExchange {
    private const val MAX_BYTES = 32 * 1024 * 1024

    data class Exercise(val name: String, val sets: String, val rest: String, val progression: String?, val note: String?)
    data class Routine(val title: String, val count: String, val notes: String?, val exercises: List<Exercise>)
    /** The printed plan in finished words (`TrainingPlanSheet`). */
    data class Sheet(val title: String, val generated: String, val weekTitle: String, val days: List<Pair<String, String>>,
                     val routines: List<Routine>, val empty: String?, val footer: String)
    /** [assumedUnit]: the weight unit's symbol when the file names none. */
    data class History(val token: String, val workouts: Int, val exercises: Int, val sets: Int, val mapped: Int,
                       val skipped: Int, val assumedUnit: String?)

    private fun weekStart(context: Context) = JSONObject()
        .put("weekStartsOn", NoopPrefs.of(context).getString("training.weekStartsOn", null) ?: "monday")

    private fun call(op: String, args: JSONObject): JSONObject? = runCatching {
        SwiftCore.call(op, args.toString())?.let(::JSONObject)?.takeIf { !it.has("error") }
    }.getOrNull()

    /** The plan as a file another phone, iPhone or Android, can read. */
    fun planFile(context: Context): String? = call("training.planFile", weekStart(context))?.optString("text")?.takeIf { it.isNotEmpty() }

    fun planSheet(context: Context, generatedOn: String): Sheet? =
        call("training.planSheet", weekStart(context).put("generatedOn", generatedOn))?.let(::sheet)

    /** "ok", "openGym" for a file the routine review takes, "notSaved" for a good plan the phone could not store, "invalid" for anything else. */
    fun importPlan(text: String): String =
        call("training.importPlan", JSONObject().put("text", text))?.optString("result") ?: "invalid"

    fun previewHistory(text: String): History? = call("training.previewHistory", JSONObject().put("text", text))?.let { o ->
        History(o.getString("token"), o.getInt("workouts"), o.getInt("exercises"), o.getInt("sets"), o.getInt("mapped"),
                o.getInt("skipped"), o.text("assumedUnit"))
    }

    /** Stores the reviewed history; the energy of the days it covers is priced again, as on the iPhone. */
    fun importHistory(context: Context, token: String): Boolean {
        val answer = call("training.importHistory", JSONObject().put("token", token))?.takeIf { it.has("from") } ?: return false
        CoreEnergyDetail.repriceFrom(context, answer.getLong("from"))
        return true
    }

    /** The chosen file's text, null when it cannot be opened or is far too large for one. */
    fun text(context: Context, uri: Uri): String? = runCatching {
        context.contentResolver.openInputStream(uri)?.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                require(output.size() + n <= MAX_BYTES)
                output.write(buffer, 0, n)
            }
            output.toString("UTF-8")
        }
    }.getOrNull()

    internal fun sheet(o: JSONObject): Sheet? = runCatching {
        Sheet(o.getString("title"), o.getString("generated"), o.getString("weekTitle"),
              o.getJSONArray("days").objects { it.getString("name") to it.getString("routines") },
              o.getJSONArray("routines").objects { routine ->
                  Routine(routine.getString("title"), routine.getString("count"), routine.text("notes"),
                          routine.getJSONArray("exercises").objects {
                              Exercise(it.getString("name"), it.getString("sets"), it.getString("rest"), it.text("progression"), it.text("note"))
                          })
              }, o.text("empty"), o.getString("footer"))
    }.getOrNull()

    private fun <T> JSONArray.objects(read: (JSONObject) -> T): List<T> = List(length()) { read(getJSONObject(it)) }
    private fun JSONObject.text(key: String): String? = if (isNull(key)) null else optString(key).takeIf { it.isNotEmpty() }
}
