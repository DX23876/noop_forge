package com.noop.core

import android.content.Context
import com.noop.ui.NoopPrefs
import org.json.JSONArray
import org.json.JSONObject

/**
 * The Training tab's arrangement (#96), as iOS's `ForgeTrainingLayoutStore`: the order and the hidden sections are
 * kept in this phone's preferences, and every rule (a new section lands after its default neighbour, unknown names
 * are dropped, moving and hiding) is the core's `TrainingTabLayout`, reached through `training.layout.*`.
 */
object CoreTrainingLayout {
    /** The six sections iOS names, in the core's spelling. */
    const val ADVICE = "advice"
    const val PLANS = "plans"
    const val LIBRARY = "library"
    const val MUSCLES = "muscles"
    const val BODY = "body"
    const val WEEK = "week"

    data class Layout(val order: List<String>, val hidden: Set<String>, val visible: List<String>, val isDefault: Boolean)

    /** The layout before the core answers, and when it cannot: every section, in iOS's default order. */
    val standard = Layout(listOf(ADVICE, PLANS, LIBRARY, MUSCLES, BODY, WEEK), emptySet(),
                          listOf(ADVICE, PLANS, LIBRARY, MUSCLES, BODY, WEEK), true)

    private const val ORDER_KEY = "forge.training.sectionOrder"
    private const val HIDDEN_KEY = "forge.training.hiddenSections"

    fun load(context: Context): Layout = call(context, "training.layout.resolve", JSONObject())

    /** Moves the section on row [from] so it ends up on row [to]. */
    fun move(context: Context, from: Int, to: Int): Layout =
        call(context, "training.layout.move", JSONObject().put("from", from).put("to", to))

    fun setHidden(context: Context, section: String, hidden: Boolean): Layout =
        call(context, "training.layout.hide", JSONObject().put("section", section).put("hidden_", hidden))

    fun reset(context: Context): Layout {
        NoopPrefs.of(context).edit().remove(ORDER_KEY).remove(HIDDEN_KEY).apply()
        return load(context)
    }

    private fun call(context: Context, op: String, args: JSONObject): Layout {
        if (!SwiftCore.available) return standard
        val prefs = NoopPrefs.of(context)
        prefs.getString(ORDER_KEY, null)?.let { runCatching { args.put("order", JSONArray(it)) } }
        prefs.getString(HIDDEN_KEY, null)?.let { runCatching { args.put("hidden", JSONArray(it)) } }
        val o = SwiftCore.call(op, args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return standard
        fun list(k: String) = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.optString(it) } }.orEmpty()
        val layout = Layout(list("order"), list("hidden").toSet(), list("visible"), o.optBoolean("isDefault", true))
        // As iOS: a layout that is the default keeps nothing, so a later default change reaches it.
        val edit = prefs.edit()
        if (layout.isDefault) edit.remove(ORDER_KEY).remove(HIDDEN_KEY)
        else edit.putString(ORDER_KEY, JSONArray(layout.order).toString()).putString(HIDDEN_KEY, JSONArray(layout.hidden.toList()).toString())
        edit.apply()
        return layout
    }
}
