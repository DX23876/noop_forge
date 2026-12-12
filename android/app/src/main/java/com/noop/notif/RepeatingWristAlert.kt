package com.noop.notif

import android.os.Handler

/** One phone-timed pattern at a time, so a lost connection cannot leave a strap looping. */
internal class RepeatingWristAlert(private val handler: Handler, private val buzz: (Int) -> Unit) : Runnable {
    private var remaining: Int? = null

    private var allowed: (() -> Boolean)? = null

    // Notification updates replace the source without adding timers or speeding up the pattern.
    @Synchronized
    fun start(count: Int? = null, eligible: () -> Boolean) {
        require(count == null || count > 0)
        if (!eligible()) return
        val running = allowed != null
        // A finite alert cannot shorten one that still needs a double tap.
        if (running && remaining == null && count != null) return
        remaining = count
        allowed = eligible
        if (!running) run()
    }

    @Synchronized
    override fun run() {
        if (allowed?.invoke() != true) {
            allowed = null
            return
        }
        val count = remaining
        if (count == null) {
            // Until Tapped uses the strap's double buzz so each pair needs only one write.
            buzz(2)
            handler.postDelayed(this, 2_000L)
        } else {
            buzz(1)
            remaining = count - 1
            if (count == 1) allowed = null else handler.postDelayed(this, 1_000L)
        }
    }

    @Synchronized
    fun stop(): Boolean {
        if (allowed == null) return false
        allowed = null
        handler.removeCallbacks(this)
        return true
    }
}
