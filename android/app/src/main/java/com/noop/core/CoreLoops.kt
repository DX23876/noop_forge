package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args
import org.json.JSONObject

/** New loops from here, out of map data that lies on the phone (`loops.*`, `regions.*`; core-training-care.md). Nothing here goes online. */
object CoreLoops {
    /** Private to the app and left out of every backup. */
    fun folder(context: Context): String = java.io.File(context.noBackupFilesDir, "regions").apply { mkdirs() }.path

    /** The list of regions as it was last loaded, for their names without network; null before the first time. */
    fun savedList(context: Context): String? = java.io.File(folder(context), LIST).takeIf { it.isFile }?.let { runCatching { it.readText() }.getOrNull() }
    /** Whole or not at all. */
    fun saveList(context: Context, list: String): Boolean = runCatching {
        val next = java.io.File(folder(context), "$LIST.new").apply { writeText(list) }
        next.renameTo(java.io.File(folder(context), LIST))
    }.getOrDefault(false)
    private const val LIST = "list.json"

    /** Where the list of regions lies; no `address` while nothing is published. */
    suspend fun host(context: Context): CoreAnswer = CoreAsk.ask(context, "regions.host")
    suspend fun choices(context: Context): CoreAnswer = CoreAsk.ask(context, "loops.choices")

    /** For a session of the plan (`StudioSession` as it came). */
    suspend fun find(context: Context, lat: Double, lon: Double, session: JSONObject, longer: Boolean = false, looser: Boolean = false, list: String? = null): CoreAnswer =
        loops(context, lat, lon, args("session" to session), longer, looser, list)

    /** For the wearer's own wish: [sport] with metres or minutes, [ground] and [hills] as [choices] names them. */
    suspend fun find(context: Context, lat: Double, lon: Double, sport: String, meters: Double? = null, minutes: Double? = null, ground: String? = null,
                     hills: String? = null, longer: Boolean = false, looser: Boolean = false, list: String? = null): CoreAnswer =
        loops(context, lat, lon, args("sport" to sport, "meters" to meters, "minutes" to minutes, "ground" to ground, "hills" to hills), longer, looser, list)

    private suspend fun loops(context: Context, lat: Double, lon: Double, ask: JSONObject, longer: Boolean, looser: Boolean, list: String?): CoreAnswer =
        CoreAsk.ask(context, "loops.find", ask.put("folder", folder(context)).put("here", args("lat" to lat, "lon" to lon)).put("longer", longer)
            .put("looser", looser).put("language", language()).apply { list?.let { put("list", it) } })

    /** [list] is the text of the list of regions as it was loaded. */
    suspend fun regions(context: Context, list: String, lat: Double? = null, lon: Double? = null): CoreAnswer =
        CoreAsk.ask(context, "regions.list", args("folder" to folder(context), "list" to list, "language" to language(),
            "here" to if (lat == null || lon == null) null else args("lat" to lat, "lon" to lon)))

    /** Works without network; a list ([CoreAnswer.rows]). */
    suspend fun installed(context: Context): CoreAnswer = CoreAsk.ask(context, "regions.installed", args("folder" to folder(context)))
    suspend fun install(context: Context, list: String, id: String, file: java.io.File): CoreAnswer =
        CoreAsk.ask(context, "regions.install", args("folder" to folder(context), "list" to list, "id" to id, "file" to file.path))
    suspend fun remove(context: Context, id: String): CoreAnswer = CoreAsk.ask(context, "regions.remove", args("folder" to folder(context), "id" to id))
    suspend fun credits(context: Context): CoreAnswer = CoreAsk.ask(context, "regions.credits")

    private fun language(): String = java.util.Locale.getDefault().language
}
