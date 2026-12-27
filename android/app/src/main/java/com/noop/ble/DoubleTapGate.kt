package com.noop.ble

/**
 * Decides which DOUBLE_TAP events of the strap are a tap to act on, as the iPhone does (`FrameRouter.dispatchDoubleTapOnce`
 * and `AppModel.handleDoubleTap`'s pause).
 *
 * One tap can arrive twice: live, and again with the history the strap hands over seconds later. Both carry the strap's
 * own time of the event, while two real taps carry two. A set of the recent times, not the last one alone, since two taps
 * can come back interleaved. An event without a time counts as a tap: a missing field must never swallow a real one.
 */
internal class DoubleTapGate {
    sealed interface Answer {
        /** A tap to act on. */
        data object Take : Answer
        /** The event was handled before; it came back with the strap's history. */
        data class Replayed(val eventTs: Long) : Answer
        /** Another tap [afterMs] after the last one, too soon to be meant as a second. */
        data class TooSoon(val afterMs: Long) : Answer
    }

    private val handled = ArrayDeque<Long>()
    private var lastTakenAtMs: Long? = null

    /** [nowMs] from a clock that only runs forward. */
    @Synchronized
    fun answer(eventTs: Long?, nowMs: Long): Answer {
        if (eventTs != null) {
            if (eventTs in handled) return Answer.Replayed(eventTs)
            // Before adding, so the event just accepted is always one of those kept.
            handled.removeAll { kotlin.math.abs(eventTs - it) > WINDOW_SECONDS }
            handled.addLast(eventTs)
            while (handled.size > MEMORY) handled.removeFirst()
        }
        lastTakenAtMs?.let { last -> if (nowMs - last <= PAUSE_MS) return Answer.TooSoon(nowMs - last) }
        lastTakenAtMs = nowMs
        return Answer.Take
    }

    companion object {
        /** How old a tap may be to count as live; the client refuses an older one before it asks here. */
        const val WINDOW_SECONDS = 45L
        const val PAUSE_MS = 1_200L
        /** A backstop against a strap clock that jumps, far above the taps 45 seconds can hold. */
        const val MEMORY = 32
    }
}
