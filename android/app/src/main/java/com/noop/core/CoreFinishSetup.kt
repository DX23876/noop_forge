package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * "Finish setting up" and the notes about what moved, from the shared core (`setup.*`, `moved.*`; rules `FinishSetup` and
 * `MovedNotes`), which the iPhone reads itself. Blocking; call off the main thread.
 */
object CoreFinishSetup {
    /** [status] is "open", "done" or "declined"; [asks] when declining needs a second word. */
    class Row(val id: String, val title: String, val reason: String, val target: String, val status: String, val asks: Boolean)
    /** [progress] is "2 of 5 done", or empty once nothing is open. */
    class Page(val title: String, val progress: String, val withoutBackup: String, val rows: List<Row>)

    /** [demo]: a photo of the page, which demo data has no finished setup for (`ForgeDemoStart`). */
    fun page(coachOn: Boolean, done: List<String>, demo: Boolean = false): Page? {
        val o = call("setup.finish", JSONObject().put("coachOn", coachOn).put("done", JSONArray(done)).put("demo", demo)) ?: return null
        val rows = o.optJSONArray("rows") ?: return null
        return Page(o.optString("title"), o.optString("progress"), o.optString("withoutBackup"), (0 until rows.length()).map(rows::getJSONObject).map {
            Row(it.getString("id"), it.getString("title"), it.getString("reason"), it.getString("target"), it.getString("status"), it.optBoolean("asks"))
        })
    }

    /** The setup ended: from now on the list is there. Nobody who set the app up before gets it. */
    fun start() { call("setup.finishStart") }
    fun done(id: String) { call("setup.finishDone", JSONObject().put("id", id)) }
    fun decline(id: String) { call("setup.finishDecline", JSONObject().put("id", id)) }
    fun undo(id: String) { call("setup.finishUndo", JSONObject().put("id", id)) }

    /** Whether this person knew the app as it was; the first answer counts. */
    fun begin(usedBefore: Boolean) { call("moved.begin", JSONObject().put("usedBefore", usedBefore)) }
    /** The note for a place ("today", "health", "settings"), said once and then never again. */
    fun movedNote(place: String): String? = call("moved.take", JSONObject().put("place", place))?.optString("text")?.takeIf { it.isNotEmpty() }

    private fun call(op: String, args: JSONObject = JSONObject()): JSONObject? {
        if (!SwiftCore.available) return null
        return SwiftCore.call(op, args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() }
    }
}
