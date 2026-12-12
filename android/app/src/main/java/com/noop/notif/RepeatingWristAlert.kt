package com.noop.notif

import android.os.Handler

/** One phone-timed pattern at a time, so a lost connection cannot leave a strap looping. */
internal class RepeatingWristAlert(private val handler: Handler, private val buzz: (Int) -> Unit) : Runnable {
    private var allowed: (() -> Boolean)? = null

    // Notification updates replace the source without adding timers or speeding up the pattern.
    @Synchronized
    fun start(eligible: () -> Boolean) {
        if (!eligible()) return
        val running = allowed != null
        allowed = eligible
        if (!running) run()
    }

    @Synchronized
    override fun run() {
        if (allowed?.invoke() != true) {
            allowed = null
            return
        }
        // Until Tapped uses the strap's double buzz so each pair needs only one write.
        buzz(2)
        handler.postDelayed(this, 2_000L)
    }

    @Synchronized
    fun stop(): Boolean {
        if (allowed == null) return false
        allowed = null
        handler.removeCallbacks(this)
        return true
    }
}
