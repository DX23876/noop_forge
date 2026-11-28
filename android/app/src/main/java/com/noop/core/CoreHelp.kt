package com.noop.core

import org.json.JSONObject

/**
 * Fork (DX23876), onboarding round 7: the one help source from the shared core (`HelpCatalog`, op `help.topics`): the
 * same topics, texts and "Show me" targets as the iOS How it works page, in the wearer's language. Blocking; call off
 * the main thread.
 */
object CoreHelp {
    data class Topic(val id: String, val title: String, val body: String, val symbol: String, val target: String)
    data class Section(val id: String, val title: String, val topics: List<Topic>)
    data class Page(val sections: List<Section>, val labels: Map<String, String>)

    fun topics(query: String): Page {
        if (!SwiftCore.available) return Page(emptyList(), emptyMap())
        val json = SwiftCore.call("help.topics", JSONObject().put("query", query).toString())
            ?: return Page(emptyList(), emptyMap())
        val o = runCatching { JSONObject(json) }.getOrNull() ?: return Page(emptyList(), emptyMap())
        val sections = o.optJSONArray("sections")?.let { a ->
            (0 until a.length()).map { i ->
                val s = a.getJSONObject(i)
                val rows = s.getJSONArray("topics")
                Section(s.getString("id"), s.getString("title"), (0 until rows.length()).map { topic(rows.getJSONObject(it)) })
            }
        } ?: emptyList()
        val labels = o.optJSONObject("labels")?.let { l -> l.keys().asSequence().associateWith { l.getString(it) } } ?: emptyMap()
        return Page(sections, labels)
    }

    fun topic(o: JSONObject) = Topic(o.getString("id"), o.getString("title"), o.getString("body"),
                                     o.optString("symbol"), o.optString("target"))
}
