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

    /** The first-week line for Today (`today.firstWeek`) and whether it can be put away (the look back), or null. */
    fun firstWeek(): Pair<String, Boolean>? {
        if (!SwiftCore.available) return null
        val o = SwiftCore.call("today.firstWeek", "{}")?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
        val line = o.optString("line").takeIf { it.isNotEmpty() } ?: return null
        return line to o.optString("dismissible").isNotEmpty()
    }

    /** The line of a running history download; [later] for one after the first week, which is a message of its own. */
    data class SyncLine(val text: String, val later: Boolean)

    /**
     * The strap's first history download on Today ("Loading strap history: 40 %"), as iOS's `ForgeFirstSync`: the same
     * resolver as the first-week line, asked while the download runs. After the first week only a longer backlog says
     * something here ([catchUp]), so the everyday syncs stay quiet.
     */
    fun firstSyncLine(catchUp: CoreCatchUp.Progress?): SyncLine? {
        if (!SwiftCore.available) return null
        val args = JSONObject().put("loading", true).put("long", catchUp != null).putOpt("percent", catchUp?.percent)
        val o = SwiftCore.call("today.firstWeek", args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
        if (o.optString("loading").isEmpty()) return null
        return o.optString("line").takeIf { it.isNotEmpty() }?.let { SyncLine(it, o.optString("later").isNotEmpty()) }
    }

    fun dismissFirstWeek() { if (SwiftCore.available) SwiftCore.call("today.firstWeekDismiss", "{}") }

    /** Setup finished: the first week starts today, so an import of older nights later does not end it. */
    fun markFirstWeekStart() { if (SwiftCore.available) SwiftCore.call("today.firstWeekStart", "{}") }
}

/**
 * The tour on Today and the tips with a brake, from the shared core (`HelpTour`, `HelpTips`; ops `tour.*`, `tips.*`),
 * so both apps walk the same steps and give the same one tip a day. Blocking; call off the main thread.
 */
object CoreHelpTour {
    data class Step(val topic: CoreHelp.Topic, val progress: String, val skip: String)

    fun current(coach: Boolean): Step? {
        if (!SwiftCore.available) return null
        val o = SwiftCore.call("tour.current", JSONObject().put("coach", coach).toString())
            ?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
        val s = o.optJSONObject("step") ?: return null
        return Step(CoreHelp.topic(s.getJSONObject("topic")), s.optString("progress"), s.optString("skip"))
    }

    fun mark(topic: String, coach: Boolean) {
        if (SwiftCore.available) SwiftCore.call("tour.mark", JSONObject().put("topic", topic).put("coach", coach).toString())
    }

    /** "Undo" right after a step was put away. */
    fun unmark(topic: String) { if (SwiftCore.available) SwiftCore.call("tour.unmark", JSONObject().put("topic", topic).toString()) }

    fun start() { if (SwiftCore.available) SwiftCore.call("tour.start", "{}") }
    fun skip() { if (SwiftCore.available) SwiftCore.call("tour.skip", "{}") }

    fun tipsEnabled(set: Boolean? = null): Boolean {
        if (!SwiftCore.available) return true
        val args = JSONObject().apply { if (set != null) put("set", set) }.toString()
        return SwiftCore.call("tips.enabled", args)?.let { runCatching { JSONObject(it).optBoolean("enabled", true) }.getOrNull() } ?: true
    }
}
