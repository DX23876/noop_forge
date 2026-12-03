package com.noop.core

import org.json.JSONObject

/** Changes to the stored workouts the shared core makes (`WhoopStore.removeImportedWorkout`). */
object CoreWorkouts {
    /** The sources a row can be removed from; the core refuses every other one. */
    fun canRemove(source: String): Boolean = namespace(source) != null

    fun isHealthConnect(source: String): Boolean = namespace(source) == HEALTH_CONNECT

    /** True when the import is gone from the store and marked so it stays away. */
    fun removeImported(source: String, startTs: Long): Boolean {
        val device = namespace(source) ?: return false
        if (!SwiftCore.available) return false
        val answer = SwiftCore.call("workout.removeImported",
            JSONObject().put("deviceId", device).put("startTs", startTs).toString()) ?: return false
        val done = runCatching { JSONObject(answer).optBoolean("ok") }.getOrDefault(false)
        if (done) CoreShadow.noteDataChanged()
        return done
    }

    private const val HEALTH_CONNECT = "health-connect"

    private fun namespace(source: String): String? = when (source.lowercase()) {
        "apple-health", "apple_health" -> "apple-health"
        HEALTH_CONNECT -> HEALTH_CONNECT
        else -> null
    }
}
