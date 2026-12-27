package com.noop.core

import android.content.Context
import com.noop.ui.MomentsStore
import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876): the moments marked with a double tap, from the shared core (`CoreMoments.swift` over `MarkedMoments`).
 * When a moment was, its note and the pulse beside it are the core's, so the timeline, the full day and the settings
 * say what the iPhone says. Blocking; call off the main thread.
 */
object CoreMoments {
    /** One marked moment. [pulse] is null where the strap has no reading around it. */
    data class Line(val ts: Long, val note: String?, val pulse: Int?)

    /**
     * Hands the marks waiting in [MomentsStore] to the core and takes them off that list: a mark is written there first,
     * since the core may be closed when the strap is tapped, and so are the marks from before 2026-12-27. One that is in
     * the core already stays as it is, so a list handed over twice adds nothing.
     */
    fun takeOver(context: Context) {
        CoreRead.open(context)
        val waiting = MomentsStore.all(context)
        if (waiting.isEmpty()) return
        val seconds = JSONArray().also { a -> waiting.forEach { a.put(it / 1000.0) } }
        if (ok("moments.add", JSONObject().put("seconds", seconds))) {
            MomentsStore.remove(context, waiting)
            CoreShadow.noteDataChanged()
        }
    }

    /** The moments from [from] to [to] (unix seconds), newest first, at most [limit]. */
    fun lines(context: Context, from: Long, to: Long, limit: Int = 100): List<Line> {
        takeOver(context)
        if (!SwiftCore.available) return emptyList()
        val args = JSONObject().put("from", from).put("to", to).put("limit", limit)
        val array = runCatching { JSONArray(SwiftCore.call("moments.list", args.toString())) }.getOrNull() ?: return emptyList()
        return (0 until array.length()).mapNotNull { array.optJSONObject(it) }.map { o ->
            Line(o.optLong("ts"), if (o.isNull("note")) null else o.optString("note"), if (o.isNull("pulse")) null else o.optInt("pulse"))
        }
    }

    /** Writes a moment's note; an empty one clears it. False when it was not written. */
    fun setNote(context: Context, ts: Long, note: String): Boolean {
        CoreRead.open(context)
        return ok("moments.setNote", JSONObject().put("ts", ts).put("note", note)).also { if (it) CoreShadow.noteDataChanged() }
    }

    /** Removes one moment; the undo bar calls this once it has gone. */
    fun delete(context: Context, ts: Long): Boolean {
        CoreRead.open(context)
        return ok("moments.delete", JSONObject().put("ts", ts)).also { if (it) CoreShadow.noteDataChanged() }
    }

    /** Removes every moment with its note, the waiting ones too. The caller has asked first. */
    fun deleteAll(context: Context): Boolean {
        takeOver(context)
        return ok("moments.deleteAll", JSONObject()).also { if (it) CoreShadow.noteDataChanged() }
    }

    private fun ok(op: String, args: JSONObject): Boolean =
        SwiftCore.available && runCatching { JSONObject(SwiftCore.call(op, args.toString()) ?: "{}").optBoolean("ok") }.getOrDefault(false)
}
