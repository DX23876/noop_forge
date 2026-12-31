package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876): what an action outside the app does, decided in the core (`QuickWorkoutStart`, `QuickActionRequest`)
 * as on the iPhone. Pure, so it answers before the store is open. Blocking; call off the main thread.
 */
object CoreQuickAction {
    /** "backToRunning", "choose", "strength" or "start" with the activity's catalogue name. */
    data class Workout(val answer: String, val sport: String?)

    fun workout(recent: List<String>, running: Boolean): Workout? =
        call("quickAction.workout", JSONObject().put("recent", JSONArray(recent)).put("running", running))
            ?.let { o -> Workout(o.optString("answer"), if (o.isNull("sport")) null else o.optString("sport")) }

    /** Whether a page asked for at [atMs] may still open. */
    fun fresh(atMs: Long, nowMs: Long = System.currentTimeMillis()): Boolean =
        call("quickAction.fresh", JSONObject().put("at", atMs / 1000.0).put("now", nowMs / 1000.0))?.optBoolean("fresh") == true

    private fun call(op: String, args: JSONObject): JSONObject? {
        if (!SwiftCore.available) return null
        return SwiftCore.call(op, args.toString())?.let { runCatching { JSONObject(it) }.getOrNull() }?.takeIf { !it.has("error") }
    }
}
