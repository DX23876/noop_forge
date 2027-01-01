package com.noop.ui.forge

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.noop.R
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * What a theme file came to after the core's check (iOS `ThemeCheck`): the canonical file to store, the theme it draws
 * and the issues in plain words. Errors block storing; warnings are shown and the wearer decides.
 */
internal data class ThemeCheck(val json: String?, val theme: Theme?, val errors: List<String>, val warnings: List<String>) {
    val canStore: Boolean get() = errors.isEmpty() && json != null && theme != null

    companion object {
        fun failed(message: String) = ThemeCheck(null, null, listOf(message), emptyList())
    }
}

/**
 * The wearer's own themes (iOS `UserThemeStore` and `UserThemeFiles`): theme files in the app's own `Themes` folder,
 * registered with [ThemeRegistry] at launch, and saved, duplicated, renamed, imported, exported and deleted here.
 * Every file is checked by the core (`theme.validate`, StrandCore's `ThemeDocument`) before it is stored or exported,
 * so both phones refuse, clamp and warn by the same rules. A bundled theme can be copied, or changed in place: its file
 * then holds the changed theme and what was changed (the core's `ThemeAdjustment`), and [resetAdjustment] deletes it, so
 * the theme is the one that ships again.
 *
 * Two small helpers stand in here for core functions the bridge does not offer yet (`ThemeDocument.newID` and
 * `uniqueName`): [newId] and [uniqueName] follow them rule for rule and go once the core answers them.
 *
 * Analysis migration required: no. Themes change how the app looks, never a stored value.
 */
internal object UserThemeStore {
    /** The largest theme file read (StrandCore `ThemeDocument.maxBytes`). */
    const val MAX_BYTES = 256 * 1024
    private const val NAME_MAX = 40
    private const val ID_MAX = 32

    /** The own themes with the text of their file, sorted by name; observed by the library page. */
    var themes by mutableStateOf<List<Pair<Theme, String>>>(emptyList())
        private set

    /** The bundled themes the wearer changed in place, with the text of their file, by id. */
    var adjusted by mutableStateOf<Map<String, Pair<Theme, String>>>(emptyMap())
        private set

    @Volatile private var root: File? = null

    private val folder: File? get() = root?.let { File(it, "Themes").apply { mkdirs() } }

    private fun fileOf(id: String): File? = if (ThemeRegistry.isValidId(id)) folder?.let { File(it, "$id.json") } else null

    /** Registers every theme on disk and lets go of the registered ones whose file is gone. Call at launch. */
    fun registerAll(context: Context) {
        root = context.applicationContext.filesDir
        UserFontStore.init(context)
        reload()
        if (adjusted.isNotEmpty()) rebaseAdjusted()
    }

    /**
     * Lays the wearer's changes onto today's version of each bundled theme they changed, so an app update reaches it.
     * Writes only a file that comes out different.
     */
    private fun rebaseAdjusted() {
        var changed = false
        adjusted.forEach { (id, entry) ->
            val shipped = ThemeRegistry.shipped(id) ?: return@forEach
            val now = adjustCall("theme.adjust.rebase", "file" to entry.second, "base" to shippedText(shipped)) ?: return@forEach
            if (now != entry.second && ThemeFileCodec.decode(now) != null && write(id, now)) changed = true
        }
        if (changed) reload()
    }

    private fun shippedText(theme: Theme): String =
        ThemeFileCodec.encode(theme, ThemeCatalog.all.indexOfFirst { it.id == theme.id } + 1).toString()

    /** One of the core's `theme.adjust.*` ops: the file it answers, null for none or while the core cannot be reached. */
    private fun adjustCall(op: String, vararg files: Pair<String, String>): String? =
        adjustAnswer(op, *files)?.opt("json") as? String

    /** The same call's whole answer: `json` null for none; no `json` for a call the core refused. */
    private fun adjustAnswer(op: String, vararg files: Pair<String, String>): JSONObject? {
        if (!com.noop.core.SwiftCore.available) return null
        val args = JSONObject().put("knownFonts", JSONArray(knownFontFamilies.toList()))
        files.forEach { (key, text) -> args.put(key, text) }
        return com.noop.core.SwiftCore.call(op, args.toString())
            ?.let { runCatching { JSONObject(it) }.getOrNull() }
    }

    private fun write(id: String, json: String): Boolean {
        val file = fileOf(id) ?: return false
        return runCatching {
            val tmp = File(file.parentFile, "$id.json.tmp")
            tmp.writeText(json)
            if (!tmp.renameTo(file)) error("rename")
        }.isSuccess
    }

    private fun reload() {
        val loaded = folder?.listFiles { f -> f.name.endsWith(".json") }?.sortedBy { it.name }?.mapNotNull { f ->
            runCatching { f.readText() }.getOrNull()?.let { text -> ThemeFileCodec.decode(text)?.let { it to text } }
        }.orEmpty().sortedWith(compareBy<Pair<Theme, String>>({ it.first.name.lowercase() }, { it.first.id }))
        val onDisk = loaded.map { it.first.id }.toSet()
        loaded.forEach { (theme, _) ->
            if (ThemeRegistry.isBundled(theme.id)) ThemeRegistry.adjust(theme)
            else if (ThemeRegistry.byId(theme.id) != theme) ThemeRegistry.register(theme)
        }
        ThemeCatalog.all.filter { it.id !in onDisk }.forEach { ThemeRegistry.reset(it.id) }
        ThemeRegistry.all.filter { !ThemeRegistry.isBundled(it.id) && it.id !in onDisk }.forEach { ThemeRegistry.unregister(it.id) }
        adjusted = loaded.filter { ThemeRegistry.isBundled(it.first.id) }.associateBy { it.first.id }
        themes = loaded.filterNot { ThemeRegistry.isBundled(it.first.id) }
    }

    fun isOwn(id: String): Boolean = themes.any { it.first.id == id }

    // MARK: Selection

    /**
     * Chooses a theme, wherever the wearer does (the tiles, the theme list, a saved draft): the stored id, the day sky
     * it brings and, when it brings its own rings, the ring setting back to "from the theme". [isSaved]: it comes from the
     * editor, which changes no sky. Then the wearer's own switch stands, unless the theme before had another sky.
     */
    fun select(context: Context, id: String, adoptsRings: Boolean = true, isSaved: Boolean = false) {
        val profile = ForgeColorProfile.resolve(id)
        val keepsSky = isSaved && ForgeColorProfile.resolve(ForgeColorProfile.selectedId).theme.daySky == profile.theme.daySky
        ForgeColorProfile.set(context, profile)
        if (!keepsSky) ForgeBackground.setDayCycle(context, profile.theme.daySky)
        if (adoptsRings) ScoreRingStyle.adopt(context, profile.theme)
    }

    // MARK: Files

    /** A theme as a theme file's object: an own theme as its file holds it, a bundled one written out in full, as adjusted. */
    fun fileObject(theme: Theme): JSONObject =
        themes.firstOrNull { it.first.id == theme.id }?.let { runCatching { JSONObject(it.second) }.getOrNull() }
            ?: adjusted[theme.id]?.let { runCatching { JSONObject(it.second).apply { remove("adjusted") } }.getOrNull() }
            ?: ThemeFileCodec.encode(theme, ThemeCatalog.all.indexOfFirst { it.id == theme.id }.let { if (it >= 0) it + 1 else 100 })

    /**
     * The text a theme is exported as: the checked file in its canonical form, with the parts of an own theme this app
     * does not know kept (iOS `exportData`); null when it does not pass the check.
     */
    fun exportText(theme: Theme, name: String): String? {
        val source = themes.firstOrNull { it.first.id == theme.id }?.second
            ?: fileObject(theme).apply { if (adjusted[theme.id] != null) put("name", name.take(NAME_MAX)) }.toString()
        return validate(source, emptySet())?.let { (it.opt("kept") as? String) ?: (it.opt("json") as? String) }
    }

    /** Every id a new theme may not take: the bundled ones and the own ones, but [except]. */
    fun takenIds(except: String? = null): Set<String> =
        (ThemeCatalog.all.map { it.id } + themes.map { it.first.id }).toSet() - setOfNotNull(except)

    /** The font families a theme may name here: the system faces, the bundled and the imported ones. */
    private val knownFontFamilies: Set<String> get() =
        setOf(ThemeCatalog.FAMILY_SYSTEM, ThemeCatalog.FAMILY_SYSTEM_ROUNDED, ThemeCatalog.FAMILY_SYSTEM_SERIF) +
            ThemeFontCatalog.families.map { it.family } + UserFontStore.familyNames

    /**
     * The core's check of [text]; null while the core cannot be reached or answers nothing readable. When it passes,
     * `kept` is the checked file with the parts of [text] this app does not know carried into it
     * (`ThemeDocument.carryingUnknownKeys`), so a file written by a newer app keeps them through an edit and an export.
     */
    private fun validate(text: String, reserved: Set<String>): JSONObject? {
        if (!com.noop.core.SwiftCore.available) return null
        val args = JSONObject().put("json", text).put("knownFonts", JSONArray(knownFontFamilies.toList()))
            .put("reservedIds", JSONArray(reserved.toList())).put("carryUnknownKeys", true)
        return com.noop.core.SwiftCore.call("theme.validate", args.toString())
            ?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { !it.has("error") }
    }

    /**
     * Checks a theme file's object meant to be stored under its own id (the editor, a rename). The parts this app does
     * not know are kept quiet: they came from the wearer's own file.
     */
    fun check(context: Context, obj: JSONObject): ThemeCheck {
        val text = obj.toString()
        if (text.toByteArray().size > MAX_BYTES) return ThemeCheck.failed(context.getString(R.string.tl_too_large))
        val answer = validate(text, takenIds(except = obj.optString("id").takeIf { it.isNotEmpty() }))
            ?: return ThemeCheck.failed(context.getString(R.string.tl_not_saved))
        return outcome(context, answer, quietUnknownKeys = true)
    }

    /**
     * Checks a file picked for import. It keeps its own id when that is free, else it gets a fresh one, so an import
     * never replaces a theme already here; a name already in the list takes the next free number.
     */
    fun checkImport(context: Context, raw: String): ThemeCheck {
        if (raw.toByteArray().size > MAX_BYTES) return ThemeCheck.failed(context.getString(R.string.tl_too_large))
        val taken = takenIds()
        var source = raw
        var answer = validate(source, taken) ?: return ThemeCheck.failed(context.getString(R.string.tl_not_saved))
        val errors = answer.issues().filter { it.optString("severity") == "error" }
        val onlyTheId = errors.isNotEmpty() && errors.all { it.optString("path") == "id" }
        if (answer.opt("json") !is String && onlyTheId) {
            val name = (answer.opt("name") as? String)?.takeIf { it.isNotEmpty() } ?: context.getString(R.string.tl_my_theme)
            val renamed = runCatching { JSONObject(source).put("id", newId(name)).toString() }.getOrNull()
                ?: return outcome(context, answer, quietUnknownKeys = false)
            source = renamed
            answer = validate(source, taken) ?: return ThemeCheck.failed(context.getString(R.string.tl_not_saved))
        }
        val name = answer.opt("name") as? String
        if (answer.opt("json") is String && name != null) {
            val unique = uniqueName(name, takenNames(context))
            if (unique != name) {
                val renamed = runCatching { JSONObject(source).put("name", unique).toString() }.getOrNull()
                val second = renamed?.let { validate(it, taken) }
                if (second?.opt("json") is String) answer = second
            }
        }
        return outcome(context, answer, quietUnknownKeys = false)
    }

    /** The names the theme list shows: every bundled theme's, as the app names it and as its file spells it. */
    private fun takenNames(context: Context): List<String> =
        ThemeCatalog.all.flatMap { t -> listOfNotNull(t.name, ForgeColorProfile.resolve(t.id).settingsLabelRes?.let(context::getString)) } +
            themes.map { it.first.name }

    private fun JSONObject.issues(): List<JSONObject> =
        optJSONArray("issues")?.let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it) } } ?: emptyList()

    /**
     * A check's issues in words and, when it passed, the checked file with the parts this app does not know carried
     * into it (`kept`) and the theme it draws.
     */
    private fun outcome(context: Context, answer: JSONObject, quietUnknownKeys: Boolean): ThemeCheck {
        val json = answer.opt("json") as? String
        val obj = json?.let { runCatching { JSONObject(it) }.getOrNull() }
        val all = answer.issues()
        val shown = all.filter { !(quietUnknownKeys && it.optString("code") == "unknownKey") }
        // The light and dark variant of one colour can raise the same issue in the same words: each line once.
        var errors = shown.filter { it.optString("severity") == "error" }.map { ThemeIssueWords.text(context, it, obj) }.distinct()
        var warnings = shown.filter { it.optString("severity") == "warning" }.map { ThemeIssueWords.text(context, it, obj) }.distinct()
        // JSON without the theme's colours and fonts is some other file, not a theme with parts missing.
        val missingTop = all.filter { it.optString("code") == "missingKey" }.map { it.optString("path") }.toSet()
        if (json == null && missingTop.containsAll(listOf("colors", "fonts"))) {
            errors = listOf(context.getString(R.string.tl_iw_not_a_theme))
            warnings = emptyList()
        }
        if (json == null) return ThemeCheck(null, null, errors.ifEmpty { listOf(context.getString(R.string.tl_iw_not_a_theme)) }, warnings)
        val kept = (answer.opt("kept") as? String) ?: json
        val theme = ThemeFileCodec.decode(kept)
            ?: return ThemeCheck(null, null, errors + context.getString(R.string.tl_iw_not_a_theme), warnings)
        return ThemeCheck(kept, theme, errors, warnings)
    }

    /** Stores a checked theme and registers it. Null when it was stored, else what went wrong in words. */
    fun store(context: Context, checked: ThemeCheck): String? {
        val json = checked.json
        val theme = checked.theme
        if (!checked.canStore || json == null || theme == null) return context.getString(R.string.tl_not_saved)
        if (fileOf(theme.id) == null) return context.getString(R.string.tl_no_folder)
        ThemeRegistry.shipped(theme.id)?.let { return adjust(context, it, json) }
        if (!write(theme.id, json)) return context.getString(R.string.tl_not_saved)
        ThemeRegistry.register(theme)
        reload()
        return null
    }

    /**
     * Keeps [edited], a checked file, as the wearer's version of the bundled theme [shipped]; one that no longer differs
     * from it is that theme again.
     */
    private fun adjust(context: Context, shipped: Theme, edited: String): String? {
        if (!com.noop.core.SwiftCore.available) return context.getString(R.string.tl_not_saved)
        val answer = adjustAnswer("theme.adjust.file", "base" to shippedText(shipped), "edited" to edited)
        // Only the core's own "nothing differs" puts the theme back; a call that failed leaves the wearer's file alone.
        if (answer == null || !answer.has("json")) return context.getString(R.string.tl_not_saved)
        val file = answer.opt("json") as? String
        if (file == null) {
            resetAdjustment(context, shipped.id, isSaved = true)
            return null
        }
        if (ThemeFileCodec.decode(file) == null || !write(shipped.id, file)) return context.getString(R.string.tl_not_saved)
        reload()
        return null
    }

    /** Puts the bundled theme [id] back to the one that ships. It stays chosen, with the day sky it brings. */
    fun resetAdjustment(context: Context, id: String, isSaved: Boolean = false) {
        if (!ThemeRegistry.isBundled(id)) return
        fileOf(id)?.delete()
        reload()
        if (ForgeColorProfile.selectedId == id) select(context, id, adoptsRings = !isSaved, isSaved = isSaved)
    }

    /** Renames an own theme; its id stays. Null when it was renamed (or the name was empty), else what went wrong. */
    fun rename(context: Context, id: String, name: String): String? {
        val trimmed = name.trim()
        val own = themes.firstOrNull { it.first.id == id } ?: return null
        if (trimmed.isEmpty()) return null
        val obj = runCatching { JSONObject(own.second) }.getOrNull() ?: return null
        obj.put("name", trimmed)
        val checked = check(context, obj)
        if (!checked.canStore) return checked.errors.firstOrNull() ?: context.getString(R.string.tl_not_saved)
        return store(context, checked)
    }

    /** The file object of a copy of [theme] under a fresh id and name, not yet stored (the editor stores it on save). */
    fun duplicate(context: Context, theme: Theme): JSONObject {
        val obj = fileObject(theme)
        val label = themeName(context, theme)
        // A second copy of the same theme takes the next free number, as an import does, so no two rows read alike.
        val name = uniqueName(context.getString(R.string.tl_copy_name, label).take(NAME_MAX), takenNames(context))
        return obj.put("name", name).put("id", newId(name)).put("order", 100 + themes.size)
    }

    /** Deletes an own theme's file. The chosen theme gives way to Colorful first, so the app never draws one that is gone. */
    fun delete(context: Context, id: String) {
        if (!isOwn(id)) return
        val file = fileOf(id) ?: return
        if (ForgeColorProfile.selectedId == id) select(context, ThemeCatalog.FALLBACK_ID)
        file.delete()
        ThemeRegistry.unregister(id)
        reload()
    }

    // MARK: Stand-ins for core helpers the bridge does not offer yet

    private fun folded(s: String): String =
        java.text.Normalizer.normalize(s, java.text.Normalizer.Form.NFKD).replace(Regex("\\p{Mn}+"), "").lowercase()

    /** A fresh id for a theme called [name] (StrandCore `ThemeDocument.newID`). */
    fun newId(name: String): String {
        val taken = takenIds()
        val slug = StringBuilder()
        for (ch in folded(name)) {
            if (ch in 'a'..'z' || ch in '0'..'9') slug.append(ch)
            else if (slug.isNotEmpty() && slug.last() != '-') slug.append('-')
        }
        var s = slug.toString().trimEnd('-')
        if (s.isNotEmpty() && s.first() !in 'a'..'z') s = "theme-$s"
        if (s.length < 2) s = if (s.isEmpty()) "theme" else "theme-$s"
        fun trimmed(base: String, suffix: String) = base.take(ID_MAX - suffix.length).trimEnd('-') + suffix
        val base = trimmed(s, "")
        if (base !in taken) return base
        var n = 2
        while (n <= taken.size + 2) {
            val candidate = trimmed(base, "-$n")
            if (candidate !in taken) return candidate
            n++
        }
        return trimmed(base, "-$n")
    }

    /** [name], or with the next free number after it when a theme here is already called that (`uniqueName`). */
    fun uniqueName(name: String, taken: List<String>): String {
        fun key(s: String) = folded(s.trim())
        val used = taken.map(::key).toSet()
        val base = name.trim()
        if (key(base) !in used) return base
        var n = 2
        while (true) {
            val suffix = " $n"
            val room = maxOf(NAME_MAX - suffix.length, 1)
            val candidate = base.take(room).trim() + suffix
            if (key(candidate) !in used) return candidate
            n++
        }
    }

    /** The file name a theme is exported as (iOS `ThemeFileDocument.filename`): its name, cleaned, and `.json`. */
    fun exportFileName(context: Context, name: String): String {
        var base = name.filterNot { it in "/\\:?%*|\"<>" || it.isISOControl() || it == '\n' }.trim()
        while (base.startsWith(".")) base = base.drop(1)
        base = base.take(60).trim()
        if (base.lowercase().endsWith(".json")) base = base.dropLast(5)
        if (base.isEmpty()) base = context.getString(R.string.tl_my_theme)
        return "$base.json"
    }
}

/**
 * A theme check's issue in plain words (iOS `ThemeIssueWords`): which part of the theme it is about, by the name the
 * editor gives that part, and what it means for the wearer. The codes are the core's (`ThemeIssue.code`).
 */
internal object ThemeIssueWords {
    fun text(context: Context, issue: JSONObject, obj: JSONObject?): String {
        val path = normalisedPath(issue.optString("path"))
        val part = partName(context, path)
        val args = issue.optJSONArray("args")?.let { a -> (0 until a.length()).map { a.optString(it) } } ?: emptyList()
        val first = args.firstOrNull().orEmpty()
        val error = issue.optString("severity") == "error"
        return when (val code = issue.optString("code")) {
            "notJSON", "tooDeep" -> context.getString(R.string.tl_iw_not_readable)
            "tooLarge" -> context.getString(R.string.tl_too_large)
            "wrongSchema" -> context.getString(R.string.tl_iw_wrong_schema)
            "missingKey" -> context.getString(R.string.tl_iw_missing, part)
            "badHex" -> context.getString(R.string.tl_iw_bad_hex, part)
            "badId" -> context.getString(R.string.tl_iw_bad_id)
            "reservedId" -> context.getString(R.string.tl_iw_reserved_id)
            "nameEmpty" -> context.getString(R.string.tl_iw_name_empty)
            "nameTooLong" -> context.getString(R.string.tl_iw_name_long)
            "familyName" -> context.getString(R.string.tl_iw_family_name)
            "accentPair" -> context.getString(R.string.tl_iw_accent_pair)
            "outOfRange" -> context.getString(R.string.tl_iw_out_of_range, part)
            "unknownKey" -> context.getString(R.string.tl_iw_unknown_key)
            "duplicateKey" -> context.getString(R.string.tl_iw_duplicate_key)
            "unknownFont" -> {
                val family = first.ifEmpty { value(path, obj) as? String ?: "" }
                if (family.isEmpty()) context.getString(R.string.tl_iw_unknown_font_any)
                else context.getString(R.string.tl_iw_unknown_font, family)
            }
            // Args: the appearance, the fill, the measured contrast, the least one wanted and a colour that passes.
            "lowContrast" -> measured(args, when (args.getOrNull(1).orEmpty()) {
                "canvas" -> context.getString(R.string.tl_iw_hard_background, part)
                "surface", "surfaceTop", "surfaceBottom", "inset", "surfaceUnderGlass" -> context.getString(R.string.tl_iw_hard_cards, part)
                "accent" -> context.getString(R.string.tl_iw_hard_accent, part)
                else -> context.getString(R.string.tl_iw_hard, part)
            })
            "stagesTooClose" -> measured(args, context.getString(R.string.tl_iw_check_part, part))
            "scriptFallbackUncovered", "scriptUncovered" -> context.getString(R.string.tl_iw_script, first)
            else -> if (code == "wrongType" && path.isEmpty()) context.getString(R.string.tl_iw_not_a_theme)
                    else if (error) context.getString(R.string.tl_iw_unreadable_part, part)
                    else context.getString(R.string.tl_iw_check_part, part)
        }
    }

    /** [text] with what was measured, the least that is wanted and, when the core knows one, a colour that passes. */
    fun measured(args: List<String>, text: String): String {
        if (args.size < 4) return text
        val fix = args.getOrNull(4).orEmpty().let { if (it.isEmpty()) "" else ", $it" }
        return "$text (${args[2]} < ${args[3]}$fix)"
    }

    /** The part of the theme a path points into, by the names the editor uses. */
    fun partName(context: Context, path: String): String {
        val keys = path.split('.').filter { it.isNotEmpty() && it != "light" && it != "dark" }
        val last = keys.lastOrNull().orEmpty()
        val res = when (keys.firstOrNull().orEmpty()) {
            "name", "id" -> R.string.tl_pn_name
            "scheme" -> R.string.tl_pn_light_dark
            "fonts", "scriptFallbacks" -> R.string.tl_pn_font
            "radii" -> R.string.tl_pn_corners
            "spacing" -> R.string.tl_pn_margin
            "pageGlow" -> R.string.tl_pn_glow
            "sectionLabel" -> R.string.tl_pn_section_labels
            "card" -> R.string.tl_pn_card_edge
            "ring" -> R.string.tl_pn_rings
            "scene" -> R.string.tl_pn_sky
            "typography" -> R.string.tl_pn_text_sizes
            "tabBar" -> R.string.tl_pn_tab_bar
            "washes" -> R.string.tl_pn_page_colours
            "charts" -> R.string.tl_pn_chart
            "sleepStages" -> R.string.forge_sl_stages
            "rating" -> R.string.tl_pn_part
            "header" -> R.string.tl_pn_text_sizes
            "night" -> R.string.tl_pn_sky
            "background" -> R.string.tl_pn_background
            "controls" -> R.string.tl_pn_controls
            "chrome" -> R.string.tl_pn_chrome
            "palette" -> when {
                keys.getOrNull(1) == "areas" -> R.string.tl_pn_areas
                keys.getOrNull(1) == "status" -> R.string.tl_pn_warning
                keys.getOrNull(1) == "chartRange" || last.startsWith("metric") -> R.string.tl_pn_chart
                else -> null
            }
            else -> null
        } ?: when {
            last.startsWith("charge") -> R.string.tl_charge
            last.startsWith("effort") || last == "ringEffort" -> R.string.tl_effort
            last.startsWith("rest") || last == "ringRest" -> R.string.tl_rest
            last == "canvas" -> R.string.tl_pn_background
            last in setOf("surface", "surfaceTop", "surfaceBottom", "inset") -> R.string.tl_pn_card
            last in setOf("border", "borderHighlight", "divider") -> R.string.tl_pn_card_edge
            last in setOf("accent", "onAccent", "onAccentFixed") -> R.string.tl_pn_accent
            last == "primaryText" -> R.string.tl_pn_main_text
            last == "secondaryText" -> R.string.tl_pn_second_text
            last == "tertiaryText" -> R.string.tl_pn_quiet_text
            else -> R.string.tl_pn_part
        }
        return context.getString(res)
    }

    /** A path as dots between keys, without list positions (`scene.sky[2].hour` is `scene.sky.hour`). */
    fun normalisedPath(raw: String): String =
        raw.split('[', ']', '.').filter { it.isNotEmpty() && it.toIntOrNull() == null }.joinToString(".")

    private fun value(path: String, obj: JSONObject?): Any? {
        var current: Any? = obj
        for (key in path.split('.')) current = (current as? JSONObject)?.opt(key)
        return current
    }
}
