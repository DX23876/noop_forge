package com.noop.core

import org.json.JSONObject

/**
 * The app icons to choose from and the words of the choice, from the shared core (`about.icons`, `AppIconCatalog` and
 * `AppIconText`), so Android and the iPhone draw one list. A blocking JNI call; run it off the main thread.
 */
object CoreAppIcons {
    /** [alias] is the launcher entry (`activity-alias`) that carries the icon. */
    data class Icon(val id: String, val name: String, val alias: String)
    data class Table(val title: String, val question: String, val whatHappens: String, val change: String,
                     val cancel: String, val workoutRunning: String, val icons: List<Icon>)

    /** The list, or null when this build has no core. */
    fun read(): Table? = CoreMath.call("about.icons", JSONObject())?.let { runCatching { parse(it) }.getOrNull() }

    internal fun parse(o: JSONObject): Table {
        val rows = o.getJSONArray("icons")
        return Table(o.getString("title"), o.getString("question"), o.getString("whatHappens"), o.getString("change"),
                     o.getString("cancel"), o.getString("workoutRunning"),
                     (0 until rows.length()).map(rows::getJSONObject)
                         .map { Icon(it.getString("id"), it.getString("name"), it.getString("alias")) })
    }
}
