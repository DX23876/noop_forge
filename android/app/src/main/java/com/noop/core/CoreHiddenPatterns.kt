package com.noop.core

import android.content.Context
import org.json.JSONObject

/**
 * The owner's hidden pattern list (memory coach package 5) from the Swift core (`CoreHiddenPatterns.swift`): the finds
 * the weekly pass stored, worded by the same `HiddenPatternsText` as the iPhone, and the owner's answer to a find.
 * Blocking JNI calls; run them off the main thread.
 */
object CoreHiddenPatterns {
    data class Row(val id: String, val sentence: String, val detail: String, val state: String, val stateLabel: String,
                   val reaction: String?, val note: String?)
    data class Words(val title: String, val toggle: String, val toggleCaption: String, val intro: String,
                     val empty: String, val question: String, val knew: String, val new: String, val footnote: String,
                     val rows: List<Row>)

    fun words(context: Context): Words? =
        parse(SwiftCore.call("coach.patterns", JSONObject().put("lang", CoreShadow.languageTag(context)).toString()))

    fun react(id: String, knew: Boolean): Boolean {
        val raw = SwiftCore.call("coach.patterns.react",
                                 JSONObject().put("id", id).put("reaction", if (knew) "knew" else "new").toString())
        return runCatching { JSONObject(raw ?: "").optBoolean("ok") }.getOrDefault(false)
    }

    /** The core's answer as words; null for a broken answer. */
    fun parse(raw: String?): Words? {
        val o = runCatching { JSONObject(raw ?: return null) }.getOrNull() ?: return null
        val list = o.optJSONArray("rows") ?: return null
        fun JSONObject.optStr(name: String): String? = if (isNull(name) || !has(name)) null else optString(name)
        val rows = (0 until list.length()).mapNotNull { i ->
            val r = list.optJSONObject(i) ?: return@mapNotNull null
            Row(r.optString("id"), r.optString("sentence"), r.optString("detail"), r.optString("state"),
                r.optString("stateLabel"), r.optStr("reaction"), r.optStr("note"))
        }
        return Words(o.optString("title"), o.optString("toggle"), o.optString("toggleCaption"), o.optString("intro"),
                     o.optString("empty"), o.optString("question"), o.optString("knew"), o.optString("new"),
                     o.optString("footnote"), rows)
    }
}
