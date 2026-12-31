package com.noop.core

import org.json.JSONObject

/**
 * How far a longer strap backlog is while it loads (`strap.catchUp`, core `HistoryCatchUp`), counted and worded by the
 * shared core as on the iPhone. Blocking; call off the main thread.
 */
object CoreCatchUp {
    /** What the pages say of it. Null in its place for the short everyday syncs. */
    data class Progress(
        /** 0 to 99, null while nothing trustworthy says how far it is. */
        val percent: Int?,
        /** "40 % loaded", or that it is syncing when there is no figure. */
        val status: String,
        /** "Loaded up to 3:10 AM · About 25 minutes to go", as far as it is known. */
        val detail: String?,
        /** For TalkBack. */
        val spoken: String,
    ) {
        /** Status and detail in one line, without repeating beside "Syncing" that it is syncing. */
        val line: String? get() = listOfNotNull(status.takeIf { percent != null }, detail).joinToString(" · ").ifEmpty { null }
    }

    data class Step(val state: String, val progress: Progress?)

    fun step(args: JSONObject): Step? {
        if (!SwiftCore.available) return null
        return SwiftCore.call("strap.catchUp", args.toString())?.let(::parse)
    }

    /** A download at 40 percent, for a photo of the pages (iOS `--demo-catchup`). */
    fun demo(): Progress? = step(JSONObject().put("event", "demo").put("now", System.currentTimeMillis() / 1000.0))?.progress

    internal fun parse(json: String): Step? = runCatching {
        val o = JSONObject(json)
        if (!o.has("state")) return@runCatching null
        Step(o.getString("state"), o.optJSONObject("progress")?.let { p ->
            Progress(if (p.has("percent")) p.getInt("percent") else null, p.getString("status"),
                     if (p.has("detail")) p.getString("detail") else null, p.getString("spoken"))
        })
    }.getOrNull()

    /** [line] with the figure behind it, for a row that names the sync itself: "Syncing · 40 % loaded". */
    fun line(line: String, progress: Progress?): String =
        if (progress?.percent == null) line else line + " · " + progress.status
}
