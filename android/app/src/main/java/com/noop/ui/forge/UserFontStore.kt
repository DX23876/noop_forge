package com.noop.ui.forge

import android.content.Context
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/** One font file the wearer imported (iOS `UserFont`); the stored file is named after [id], never after their file. */
internal data class UserFont(
    val id: String, val fileExtension: String, val family: String, val style: String?, val postScriptName: String?,
    val weightMin: Int, val weightMax: Int, val variable: Boolean, val tabularFigures: Boolean, val scripts: List<String>,
) {
    /** The stored file's name, or null when the index holds anything but a UUID and one of the two extensions. */
    val fileName: String? get() =
        if (runCatching { UUID.fromString(id) }.isSuccess && (fileExtension == "ttf" || fileExtension == "otf")) "$id.$fileExtension" else null

    fun toJson(): JSONObject = JSONObject().put("id", id).put("fileExtension", fileExtension).put("family", family)
        .put("style", style ?: JSONObject.NULL).put("postScriptName", postScriptName ?: JSONObject.NULL)
        .put("weightMin", weightMin).put("weightMax", weightMax).put("variable", variable)
        .put("tabularFigures", tabularFigures).put("scripts", JSONArray(scripts))

    companion object {
        fun fromJson(o: JSONObject): UserFont? = runCatching {
            UserFont(o.getString("id"), o.getString("fileExtension"), o.getString("family"),
                     o.optString("style").takeIf { o.opt("style") is String }, o.optString("postScriptName").takeIf { o.opt("postScriptName") is String },
                     o.getInt("weightMin"), o.getInt("weightMax"), o.getBoolean("variable"), o.getBoolean("tabularFigures"),
                     o.getJSONArray("scripts").let { a -> (0 until a.length()).map { a.getString(it) } })
        }.getOrNull()
    }
}

/**
 * A font file read by the core and not kept yet (iOS `PendingUserFont`): the review dialog shows what it holds, then
 * keeps or discards it. [info] is the core's `FontFileInfo` (`theme.font.inspect`) as it answered.
 */
internal data class PendingUserFont(val id: String, val info: JSONObject, val family: String, val staged: File, val fileExtension: String) {
    val styleName: String? get() = info.opt("styleName") as? String
    val weightMin: Int get() = info.optInt("weightMin", 400)
    val weightMax: Int get() = info.optInt("weightMax", 400)
    val variable: Boolean get() = info.optBoolean("variable")
    val equalDigits: Boolean get() = info.optBoolean("tabularFigures") || info.optBoolean("fixedPitch")

    /** The sample characters [language] needs that the font lacks, one string per script it does not cover. */
    fun missingCharacters(language: String): List<String> {
        val required = ThemeFontScripts.required(language)
        val missing = info.optJSONArray("missing") ?: return emptyList()
        return (0 until missing.length()).mapNotNull { i ->
            val gap = missing.getJSONObject(i)
            if (gap.optString("script") !in required) return@mapNotNull null
            val points = gap.optJSONArray("codePoints") ?: return@mapNotNull null
            buildString { for (j in 0 until points.length()) appendCodePoint(points.getInt(j)) }
        }
    }
}

/** Why an import was refused (iOS `UserFontImportError`), worded by [message]. */
internal sealed class UserFontImportError : Exception() {
    data class File(val code: String) : UserFontImportError()
    data class AlreadyImported(val family: String) : UserFontImportError()
    data class Bundled(val family: String) : UserFontImportError()
    data class OnDevice(val family: String) : UserFontImportError()
    data class TooMany(val limit: Int) : UserFontImportError()
    object NotSaved : UserFontImportError()
    object NotLoaded : UserFontImportError()

    fun message(context: Context): String = when (this) {
        is File -> when (code) {
            "tooLarge" -> context.getString(com.noop.R.string.tl_fe_too_large, UserFontStore.MAX_FILE_BYTES / (1024 * 1024))
            "collection" -> context.getString(com.noop.R.string.tl_fe_collection)
            "woff", "woff2" -> context.getString(com.noop.R.string.tl_fe_web)
            "notAFont" -> context.getString(com.noop.R.string.tl_fe_not_font)
            "truncated", "malformed", "missingTable" -> context.getString(com.noop.R.string.tl_fe_damaged)
            "noFamilyName" -> context.getString(com.noop.R.string.tl_fe_no_name)
            else -> context.getString(com.noop.R.string.tl_fe_unreadable)
        }
        is AlreadyImported -> context.getString(com.noop.R.string.tl_fe_already, family)
        is Bundled -> context.getString(com.noop.R.string.tl_fe_bundled, family)
        is OnDevice -> context.getString(com.noop.R.string.tl_fe_on_device, family)
        is TooMany -> context.getString(com.noop.R.string.tl_fe_too_many, limit)
        NotSaved -> context.getString(com.noop.R.string.tl_fe_not_saved)
        NotLoaded -> context.getString(com.noop.R.string.tl_fe_not_loaded)
    }
}

/**
 * The fonts the wearer imported (iOS `UserFontStore`): files in the app's own `Fonts/Imported` folder, listed in an
 * index beside them, drawn by Compose straight from the file ([family]). Each file is read by the core first
 * (`theme.font.inspect`, StrandCore's `FontFileInfo`), so both phones see the same name, weights and scripts.
 *
 * Analysis migration required: no. Fonts change how the app looks, never a stored value.
 */
internal object UserFontStore {
    /** The most files kept, so building every family stays cheap (iOS `maxFonts`). */
    const val MAX_FONTS = 100

    /** The largest file read (StrandCore `FontFileInfo.maxFileBytes`). */
    const val MAX_FILE_BYTES = 48 * 1024 * 1024

    @Volatile private var root: File? = null
    @Volatile private var cachedIndex: List<UserFont>? = null
    private val families = java.util.concurrent.ConcurrentHashMap<String, FontFamily>()

    /** Bumped when a font is kept or removed, so a theme's type built while a family was missing is built again. */
    var revision by mutableIntStateOf(0)
        private set

    fun init(context: Context) {
        if (root == null) root = context.applicationContext.filesDir
    }

    private val directory: File? get() = root?.let { File(it, "Fonts/Imported").apply { mkdirs() } }
    private val indexFile: File? get() = directory?.let { File(it, "index.json") }

    fun familyKey(family: String): String = ThemeFontCatalog.familyKey(family)

    /** Every imported file in import order; entries whose file is missing are left out. */
    val index: List<UserFont> get() {
        cachedIndex?.let { return it }
        val read = runCatching {
            val a = JSONArray(indexFile!!.readText())
            (0 until a.length()).mapNotNull { UserFont.fromJson(a.getJSONObject(it)) }
                .filter { f -> fileOf(f)?.exists() == true }
        }.getOrDefault(emptyList())
        cachedIndex = read
        return read
    }

    private fun writeIndex(fonts: List<UserFont>) {
        cachedIndex = fonts
        indexFile?.let { f ->
            val tmp = File(f.parentFile, "index.json.tmp")
            tmp.writeText(JSONArray(fonts.map { it.toJson() }).toString())
            tmp.renameTo(f)
        }
        families.clear()
        revision++
    }

    /** The imported families' names, sorted, each once. */
    val familyNames: List<String> get() =
        index.map { it.family }.distinctBy(::familyKey).sortedWith(String.CASE_INSENSITIVE_ORDER)

    fun fonts(ofFamily: String): List<UserFont> = familyKey(ofFamily).let { key -> index.filter { familyKey(it.family) == key } }

    /** The stored file of [font], inside the store's folder only. */
    private fun fileOf(font: UserFont): File? {
        val dir = directory ?: return null
        val name = font.fileName ?: return null
        return File(dir, name).takeIf { it.canonicalFile.parentFile == dir.canonicalFile }
    }

    /** The Compose family of an imported [name] (case and spaces ignored), null when none is imported under it. */
    @OptIn(ExperimentalTextApi::class)
    fun family(name: String): FontFamily? {
        val key = familyKey(name)
        families[key]?.let { return it }
        val files = index.filter { familyKey(it.family) == key }.mapNotNull { f -> fileOf(f)?.let { f to it } }
        if (files.isEmpty()) return null
        val fonts = files.flatMap { (font, file) ->
            if (font.variable) {
                (100..900 step 100).filter { it in font.weightMin..font.weightMax }.ifEmpty { listOf(font.weightMin.coerceIn(100, 900)) }
                    .map { w -> Font(file, FontWeight(w), variationSettings = FontVariation.Settings(FontVariation.weight(w))) }
            } else listOf(Font(file, FontWeight(font.weightMin.coerceIn(1, 1000))))
        }
        return FontFamily(fonts).also { families[key] = it }
    }

    /** Removes every file of a family. A theme naming it falls back to a bundled face. */
    fun delete(family: String) {
        val key = familyKey(family)
        val doomed = index.filter { familyKey(it.family) == key }
        if (doomed.isEmpty()) return
        writeIndex(index.filter { familyKey(it.family) != key })
        doomed.forEach { fileOf(it)?.delete() }
    }

    /**
     * Copies the picked file into the folder under a new name, has the core read it and checks its family name.
     * Throws a [UserFontImportError] and leaves nothing behind when the file is refused. Call off the main thread.
     */
    fun prepare(context: Context, picked: Uri): PendingUserFont {
        val dir = directory ?: throw UserFontImportError.NotSaved
        if (index.size >= MAX_FONTS) throw UserFontImportError.TooMany(MAX_FONTS)
        // A copy left by an import that never finished.
        dir.listFiles()?.filter { it.name.endsWith(".staged") }?.forEach { it.delete() }
        val id = UUID.randomUUID().toString().uppercase()
        val staged = File(dir, "$id.staged")
        try {
            val input = context.contentResolver.openInputStream(picked) ?: throw UserFontImportError.File("unreadable")
            input.use { src ->
                staged.outputStream().use { out ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val n = src.read(buffer)
                        if (n < 0) break
                        total += n
                        if (total > MAX_FILE_BYTES) throw UserFontImportError.File("tooLarge")
                        out.write(buffer, 0, n)
                    }
                }
            }
            // The copy is read, not the picked file, so what is checked is what is kept.
            val answer = if (com.noop.core.SwiftCore.available) {
                com.noop.core.SwiftCore.call("theme.font.inspect", JSONObject().put("path", staged.absolutePath).toString())
            } else null
            val info = answer?.let { runCatching { JSONObject(it) }.getOrNull() } ?: throw UserFontImportError.File("unreadable")
            if (info.has("error")) throw UserFontImportError.File(info.optString("error"))
            val family = info.optString("familyName").takeIf { it.isNotBlank() } ?: throw UserFontImportError.File("noFamilyName")
            checkName(family, info)
            val ext = if (info.optString("outlines") == "cff") "otf" else "ttf"
            return PendingUserFont(id, info, family, staged, ext)
        } catch (e: UserFontImportError) {
            staged.delete()
            throw e
        } catch (e: Exception) {
            staged.delete()
            throw UserFontImportError.File("unreadable")
        }
    }

    /** Keeps a prepared file: moved to its final name, added to the index and drawable at once. */
    fun keep(pending: PendingUserFont): UserFont {
        val info = pending.info
        val scripts = info.optJSONArray("scripts")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
        val font = UserFont(pending.id, pending.fileExtension, pending.family, pending.styleName,
                            info.opt("postScriptName") as? String, pending.weightMin, pending.weightMax, pending.variable,
                            pending.equalDigits, scripts)
        val target = fileOf(font) ?: run { pending.staged.delete(); throw UserFontImportError.NotSaved }
        if (!pending.staged.renameTo(target)) {
            pending.staged.delete()
            throw UserFontImportError.NotSaved
        }
        // A file Android cannot draw is not kept.
        val loads = runCatching { android.graphics.Typeface.createFromFile(target) }.getOrNull() != null
        if (!loads) {
            target.delete()
            throw UserFontImportError.NotLoaded
        }
        writeIndex(index + font)
        return font
    }

    fun discard(pending: PendingUserFont) {
        pending.staged.delete()
    }

    /**
     * Refuses a system face's name and a bundled family, and a face already imported; a further style of an imported
     * family is welcome. iOS also refuses a family installed on the device, which Android does not list.
     */
    private fun checkName(family: String, info: JSONObject) {
        val key = familyKey(family)
        val system = listOf(ThemeCatalog.FAMILY_SYSTEM, ThemeCatalog.FAMILY_SYSTEM_ROUNDED, ThemeCatalog.FAMILY_SYSTEM_SERIF).map(::familyKey)
        if (key in system) throw UserFontImportError.OnDevice(family)
        if (ThemeFontCatalog.byFamily(family) != null) throw UserFontImportError.Bundled(family)
        val same = fonts(family)
        if (same.isEmpty()) return
        val ps = info.opt("postScriptName") as? String
        val style = info.opt("styleName") as? String
        val duplicate = same.any { f -> if (ps != null && f.postScriptName != null) ps == f.postScriptName else (f.style ?: "") == (style ?: "") }
        if (duplicate) throw UserFontImportError.AlreadyImported(family)
    }
}
