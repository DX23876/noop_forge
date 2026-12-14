package com.noop.notif

import android.os.Handler
import android.os.SystemClock
import com.noop.ui.BuzzPattern

/** Strap double taps stop this timer. Dismissal-based patterns use DismissalAlerts. */
internal class RepeatingWristAlert(private val handler: Handler, private val buzz: (Int) -> Unit) : Runnable {
    private var repeating: (() -> BuzzPattern?)? = null
    private var dismissNotification: (() -> Unit)? = null
    private var dueAt = 0L

    // Notification updates replace the source without adding timers or speeding up the pattern.
    @Synchronized
    fun play(onDismiss: (() -> Unit)? = null, resolve: () -> BuzzPattern?) {
        val pattern = resolve() ?: return
        if (pattern != BuzzPattern.UntilTapped) {
            buzz(pattern.loops)
            return
        }
        val running = repeating != null
        repeating = resolve
        dismissNotification = onDismiss
        if (!running) {
            dueAt = SystemClock.uptimeMillis()
            emit()
        }
    }

    @Synchronized
    override fun run() {
        if (repeating?.invoke() != BuzzPattern.UntilTapped) {
            stop()
            return
        }
        emit()
    }

    private fun emit() {
        buzz(1)
        // Handler uses uptime. Keep the original cadence even if the callback or write runs late.
        dueAt = nextPulseAt(dueAt, SystemClock.uptimeMillis())
        if (!handler.postAtTime(this, dueAt)) stop()
    }

    @Synchronized
    fun onDoubleTap(dismissAndroidNotification: Boolean): Boolean {
        val dismiss = dismissNotification.takeIf { dismissAndroidNotification }
        if (!stop()) return false
        if (dismiss != null) handler.post { dismiss() }
        return true
    }

    @Synchronized
    fun stop(): Boolean {
        if (repeating == null) return false
        repeating = null
        dismissNotification = null
        handler.removeCallbacks(this)
        return true
    }

    companion object {
        private const val INTERVAL_MS = 2_000L

        // Skip missed slots and round to the nearest beat so a late pulse never has an immediate echo.
        internal fun nextPulseAt(due: Long, now: Long): Long {
            val late = (now - due).coerceAtLeast(0L)
            val missed = (late + INTERVAL_MS / 2) / INTERVAL_MS
            return due + (missed + 1) * INTERVAL_MS
        }
    }
}
