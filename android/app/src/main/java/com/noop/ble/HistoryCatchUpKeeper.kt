package com.noop.ble

import android.content.Context
import com.noop.core.CoreCatchUp
import com.noop.protocol.DataRange
import com.noop.protocol.DeviceFamily
import com.noop.ui.NoopPrefs
import org.json.JSONObject
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.math.abs

/**
 * Feeds the core's `HistoryCatchUp` with what the offload does and hands on what it says about a longer backlog. It only
 * listens: the client reports a step after it is done and never waits for an answer, because every call to the core runs
 * on this class's own thread, one after another. Twin of the iPhone's `HistoryCatchUpKeeper`.
 *
 * The state is kept over a restart, so a backlog of days goes on at 40 percent after the app was closed.
 */
internal class HistoryCatchUpKeeper(private val context: Context, private val publish: (CoreCatchUp.Progress?) -> Unit) {
    // One thread, gone while no strap is syncing.
    private val steps = ThreadPoolExecutor(1, 1, 30, TimeUnit.SECONDS, LinkedBlockingQueue()) { run ->
        Thread(run, "history-catch-up").apply { isDaemon = true }
    }.apply { allowCoreThreadTimeOut(true) }

    // Only touched on that thread.
    private var state: String? = null
    private var restored = false
    private var savedAt = 0L
    private var shownAt = 0L
    private var shown: CoreCatchUp.Progress? = null

    fun began(strap: String?, family: DeviceFamily) {
        if (strap != null) step("began", true) { of(strap, family) }
    }

    /** A checked GET_DATA_RANGE reply. One whose ring words do not add up is not reported. */
    fun range(frame: ByteArray, cmdOff: Int, strap: String?, family: DeviceFamily) {
        val ring = DataRange.ring(frame, cmdOff) ?: return
        if (strap != null) step("range", true) {
            of(strap, family).put("acked", ring.acked).put("behind", ring.behind).put("capacity", ring.capacity)
        }
    }

    fun chunk(token: Long, newest: Long?) = step("chunk", false) { put("token", token).putOpt("newest", newest) }

    /** [end]: "complete", "quiet" or "broken", as `HistoryCatchUp.End` names them. */
    fun ended(end: String, rows: Int) = step("ended", true) { put("end", end).put("rows", rows) }

    fun linkLost() = step("linkLost", true) { this }

    private fun JSONObject.of(strap: String, family: DeviceFamily): JSONObject =
        put("strap", strap).put("whoop5", family == DeviceFamily.WHOOP5)

    /** [settles]: the start or the end of something, which is kept and shown at once. */
    private fun step(event: String, settles: Boolean, args: JSONObject.() -> JSONObject) {
        val nowMs = System.currentTimeMillis()
        val facts = JSONObject().put("event", event).put("now", nowMs / 1000.0).args()
        // A display may fail, the offload beside it never.
        steps.execute { runCatching { run(facts, nowMs, settles) } }
    }

    private fun run(facts: JSONObject, nowMs: Long, settles: Boolean) {
        val prefs = NoopPrefs.of(context)
        if (!restored) {
            restored = true
            // What an earlier run kept has no link any more.
            state = prefs.getString(STATE_KEY, null)?.let { CoreCatchUp.step(JSONObject().put("event", "linkLost").put("state", it))?.state }
        }
        state?.let { facts.put("state", it) }
        val answer = CoreCatchUp.step(facts) ?: return
        state = answer.state
        if (settles || abs(nowMs - savedAt) >= EVERY_MS) {
            savedAt = nowMs
            prefs.edit().putString(STATE_KEY, answer.state).apply()
        }
        // A new percentage at once, otherwise every few seconds: each publish redraws what shows the strap.
        val next = answer.progress
        if (next == shown) return
        val moved = next?.percent != shown?.percent || (next == null) != (shown == null)
        if (!settles && !moved && abs(nowMs - shownAt) < EVERY_MS) return
        shownAt = nowMs
        shown = next
        publish(next)
    }

    private companion object {
        const val STATE_KEY = "strap.historyCatchUp"
        const val EVERY_MS = 5_000L
    }
}
