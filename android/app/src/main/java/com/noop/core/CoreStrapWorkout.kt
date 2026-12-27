package com.noop.core

import org.json.JSONArray
import org.json.JSONObject

/** The running workout as the double tap needs it, in epoch milliseconds. */
internal data class StrapWorkoutClock(
    val startMs: Long,
    val pausedAtMs: Long?,
    /** Paused because the wearer stands still, not by their hand. */
    val pausedAutomatically: Boolean,
    val pausedDurationMs: Long,
) {
    fun activeSeconds(atMs: Long): Double =
        (minOf(atMs, pausedAtMs ?: atMs) - startMs - pausedDurationMs).coerceAtLeast(0L) / 1000.0
}

/** A finish that can still be taken back (the core's `StrapWorkoutTap.PendingStop`), kept so it survives the process. */
internal data class StrapPendingStop(val workoutStartMs: Long, val tappedAtMs: Long, val pausedAtMs: Long, val wasPaused: Boolean) {
    fun encoded(): String = JSONObject().put("start", workoutStartMs).put("tapped", tappedAtMs).put("paused", pausedAtMs)
        .put("wasPaused", wasPaused).toString()

    companion object {
        fun decode(raw: String?): StrapPendingStop? = raw?.let {
            runCatching {
                val o = JSONObject(it)
                StrapPendingStop(o.getLong("start"), o.getLong("tapped"), o.getLong("paused"), o.getBoolean("wasPaused"))
            }.getOrNull()
        }
    }
}

/** What a double tap means for workouts. Decided in the core; a test puts its own answers in. All calls block. */
internal interface StrapWorkoutRule {
    enum class Answer(val raw: String) {
        START("start"), FINISH("finish"), GO_ON("goOn"), TAKE_BACK_START("takeBackStart"), NOTHING("nothing")
    }

    enum class Settlement(val raw: String) { WAIT("wait"), FINISH("finish"), DISCARD("discard"), DROP("drop") }

    data class Reply(val answer: Answer, val buzzes: Int)
    data class Limits(val undoMs: Long, val readyMs: Long)

    fun answer(running: Boolean, startedByTapAtMs: Long?, stop: StrapPendingStop?, busy: Boolean, nowMs: Long): Reply?
    fun settle(stop: StrapPendingStop, clock: StrapWorkoutClock?, nowMs: Long): Settlement?
    fun sport(chosen: String, recent: List<String>): String?
    fun limits(): Limits?
}

/** The core's rule (`strapWorkout.*`, `StrapWorkoutTap`), the one the iPhone follows. Null without a core. */
internal object CoreStrapWorkout : StrapWorkoutRule {
    override fun answer(running: Boolean, startedByTapAtMs: Long?, stop: StrapPendingStop?, busy: Boolean,
                        nowMs: Long): StrapWorkoutRule.Reply? {
        val args = JSONObject().put("now", nowMs / 1000.0).put("running", running).put("busy", busy)
        startedByTapAtMs?.let { args.put("startedByTapAt", it / 1000.0) }
        stop?.let { args.put(it) }
        val o = call("strapWorkout.answer", args) ?: return null
        val answer = StrapWorkoutRule.Answer.entries.firstOrNull { it.raw == o.optString("answer") } ?: return null
        return StrapWorkoutRule.Reply(answer, o.optInt("buzzes"))
    }

    override fun settle(stop: StrapPendingStop, clock: StrapWorkoutClock?, nowMs: Long): StrapWorkoutRule.Settlement? {
        val args = JSONObject().put("now", nowMs / 1000.0).put(stop)
            .put("activeSeconds", clock?.activeSeconds(stop.tappedAtMs) ?: 0.0)
        clock?.let { args.put("workoutStart", it.startMs / 1000.0) }
        clock?.pausedAtMs?.let { args.put("pausedAt", it / 1000.0) }
        val raw = call("strapWorkout.settle", args)?.optString("settlement")
        return StrapWorkoutRule.Settlement.entries.firstOrNull { it.raw == raw }
    }

    override fun sport(chosen: String, recent: List<String>): String? =
        call("strapWorkout.sport", JSONObject().put("chosen", chosen).put("recent", JSONArray(recent)))
            ?.optString("sport")?.takeIf { it.isNotEmpty() }

    override fun limits(): StrapWorkoutRule.Limits? = call("strapWorkout.limits", JSONObject())?.let {
        StrapWorkoutRule.Limits(undoMs = (it.getDouble("undoSeconds") * 1000).toLong(),
                                readyMs = (it.getDouble("readySeconds") * 1000).toLong())
    }

    private fun JSONObject.put(stop: StrapPendingStop): JSONObject =
        put("stopTappedAt", stop.tappedAtMs / 1000.0).put("stopWorkoutStart", stop.workoutStartMs / 1000.0)
            .put("stopPausedAt", stop.pausedAtMs / 1000.0).put("stopWasPaused", stop.wasPaused)

    private fun call(op: String, args: JSONObject): JSONObject? {
        if (!SwiftCore.available) return null
        return runCatching { SwiftCore.call(op, args.toString())?.let(::JSONObject)?.takeIf { !it.has("error") } }.getOrNull()
    }
}
