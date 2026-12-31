package com.noop.core

import android.content.Context
import android.net.Uri
import android.util.Log
import java.io.File
import java.time.LocalDate
import org.json.JSONObject

/**
 * The page about a store that does not open, as the core words it (`storage.*`, the Swift `CoreStoreRescue`). Every
 * call blocks; none needs an open store.
 */
object CoreStoreRescue {
    data class Action(val step: String, val title: String, val detail: String?)
    data class Page(val title: String, val lines: List<String>, val actions: List<Action>, val code: String,
                    val question: String, val reportDraft: String)
    data class Row(val name: String, val value: String)
    data class Result(val title: String, val text: String, val carried: List<Row>, val left: List<Row>)

    /** What to show now. [opened]: a store is open, so nothing more can come after this. */
    data class State(val page: Page?, val result: Result?, val opened: Boolean)

    /** How a rebuild ended: [error] null when it went through, `nothingReadable` when it needs a second word. */
    data class Rebuilt(val error: String?, val message: String)

    private fun args(context: Context) = JSONObject().put("path", CoreShadow.storeFile(context).path)

    private fun call(op: String, args: JSONObject): JSONObject? =
        if (!SwiftCore.available) null
        else runCatching { SwiftCore.call(op, args.toString())?.let(::JSONObject) }.getOrNull()

    /** [seen]: seconds the app has been in front, for a problem that can pass by itself. */
    fun state(context: Context, seen: Int, demo: String?): State? {
        val answer = call("storage.problem", args(context).put("seen", seen).putOpt("demo", demo)) ?: return null
        if (answer.has("error")) return null
        return parse(answer)
    }

    internal fun parse(answer: JSONObject): State {
        val page = answer.optJSONObject("page")?.let { page ->
            Page(title = page.getString("title"),
                 lines = page.getJSONArray("lines").let { a -> List(a.length()) { a.getString(it) } },
                 actions = page.getJSONArray("actions").let { a ->
                     List(a.length()) { i ->
                         val o = a.getJSONObject(i)
                         Action(o.getString("step"), o.getString("title"), o.optString("detail").takeIf { it.isNotEmpty() })
                     }
                 },
                 code = page.getString("code"), question = answer.optString("question"),
                 reportDraft = answer.optString("reportDraft"))
        }
        val result = answer.optJSONObject("result")?.let {
            Result(it.getString("title"), it.getString("text"), rows(it, "carried"), rows(it, "left"))
        }
        return State(page, result, answer.optBoolean("opened"))
    }

    private fun rows(o: JSONObject, key: String): List<Row> = o.getJSONArray(key).let { a ->
        List(a.length()) { i -> a.getJSONObject(i).let { Row(it.getString("name"), it.getString("value")) } }
    }

    /** Tries the file once more; true when the store is open now. */
    fun retry(context: Context): Boolean {
        call("storage.allowRetry", args(context))
        return CoreShadow.openStore(context)
    }

    fun rebuild(context: Context, allowEmpty: Boolean): Rebuilt {
        val answer = call("storage.rebuild", args(context).put("allowEmpty", allowEmpty))
        answer?.optString("log")?.takeIf { it.isNotEmpty() }?.let { Log.i("CoreStoreRescue", it) }
        if (answer?.optBoolean("ok") == true) return Rebuilt(null, "")
        val error = answer?.optString("error").orEmpty().ifEmpty { "failed" }
        Log.w("CoreStoreRescue", "rebuild stopped: $error")
        return Rebuilt(error, answer?.optString("message").orEmpty()
            .ifEmpty { StudioText.t("The rebuild did not work. Your file is as it was before.") })
    }

    fun progress(context: Context): Int = call("storage.rebuildProgress", args(context))?.optInt("percent") ?: 0

    fun seen(context: Context) { call("storage.rebuildSeen", args(context)) }

    fun copyName(): String = "Forge-data-file-${LocalDate.now()}.zip"

    /** Writes the store's files as one ZIP to [uri]; the sentence to show when that fails, null when it is saved. */
    fun saveCopy(context: Context, uri: Uri): String? = saveZip(context, "storage.copy", args(context), uri)

    /** An old file a rebuild set aside. [at]: milliseconds since 1970. */
    data class Kept(val name: String, val at: Long, val bytes: Long)

    /** The old files beside the store, newest first; empty when there is none. */
    fun kept(context: Context): List<Kept> = parseKept(call("storage.kept", args(context)))

    internal fun parseKept(answer: JSONObject?): List<Kept> {
        val files = answer?.optJSONArray("files") ?: return emptyList()
        return List(files.length()) { i -> files.getJSONObject(i).let { Kept(it.getString("name"), it.getLong("at"), it.getLong("bytes")) } }
    }

    /** As [saveCopy], for one kept file. */
    fun saveKept(context: Context, name: String, uri: Uri): String? =
        saveZip(context, "storage.keptCopy", args(context).put("name", name), uri)

    /** Deletes one kept file for good; false when the core refused or could not. */
    fun deleteKept(context: Context, name: String): Boolean =
        call("storage.keptDelete", args(context).put("name", name))?.optBoolean("ok") == true

    private fun saveZip(context: Context, op: String, args: JSONObject, uri: Uri): String? {
        val file = File(context.cacheDir, "store-copy.zip")
        try {
            val answer = call(op, args.put("dest", file.path))
            if (answer?.optBoolean("ok") != true) {
                return answer?.optString("message")?.takeIf { it.isNotEmpty() }
                    ?: BackupFailures.say(context, "write", restoring = false)
            }
            val out = context.contentResolver.openOutputStream(uri, "wt")
                ?: return BackupFailures.say(context, "openOutput", restoring = false)
            out.use { target -> file.inputStream().use { it.copyTo(target) } }
            return null
        } catch (e: Exception) {
            return BackupFailures.say(context, BackupFailures.code(e), restoring = false)
        } finally {
            file.delete()
        }
    }
}
