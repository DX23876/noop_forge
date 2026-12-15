package com.noop.notif

import android.os.Handler
import android.os.SystemClock

/** Notification keys can survive channel changes. Direct cues and tests have no Android post. */
internal enum class AlertSource { External, Own, Phone, Direct, Test }
internal data class AlertKey(val source: AlertSource, val id: String, val tag: String? = null)

/** Each active post owns one timer. An update keeps its deadline only on the same channel. */
internal class WristAlertRepeater(
    private val handler: Handler,
    private val buzz: (Int) -> Unit,
    private val watch: ((() -> Unit) -> (() -> Unit))? = null,
) {
    private data class Selection(val channel: String, val pattern: BuzzPattern)
    private val active = mutableMapOf<AlertKey, Alert>()
    // Retain no service references or callbacks after a post has been silenced.
    private val silenced = mutableMapOf<AlertKey, Selection>()
    // A queued dismissal belongs to one instance even if the next post has identical settings.
    private val queuedTaps = mutableMapOf<AlertKey, Alert>()
    private var unsubscribe: (() -> Unit)? = null

    private inner class Alert(
        val key: AlertKey,
        val selection: Selection,
        val resolve: () -> BuzzPattern?,
        val dismiss: (() -> Unit)?,
        val present: () -> Boolean,
        val fresh: Boolean,
    ) : Runnable {
        val pattern = selection.pattern
        val deadline = SystemClock.elapsedRealtime() + pattern.timeoutSeconds * 1000L
        var due = SystemClock.uptimeMillis()

        fun valid(): Boolean {
            if (SystemClock.elapsedRealtime() >= deadline) {
                silence(this)
                return false
            }
            if (resolve() != pattern || !present()) {
                remove(key)
                return false
            }
            return true
        }

        override fun run() {
            synchronized(this@WristAlertRepeater) {
                if (active[key] === this && valid()) emit()
            }
        }

        fun emit() {
            buzz(pattern.loops)
            val now = SystemClock.uptimeMillis()
            due = minOf(nextPulseAt(due, now, pattern.delaySeconds * 1000L),
                now + deadline - SystemClock.elapsedRealtime())
            if (!handler.postAtTime(this, due)) remove(key)
        }
    }

    /** The caller already verified presence for the first pulse. Check again on repeats and taps. */
    @Synchronized
    fun play(
        key: AlertKey, channel: String, fresh: Boolean = false,
        present: () -> Boolean = { true }, dismiss: (() -> Unit)? = null,
        resolve: () -> BuzzPattern?,
    ) {
        val pattern = resolve() ?: return remove(key)
        val selection = Selection(channel, pattern)
        if (!fresh && (silenced[key] == selection || active[key]?.selection == selection)) return
        remove(key)
        val oneShotSource = key.source == AlertSource.Direct || key.source == AlertSource.Test
        if (pattern.type == BuzzType.Once || (oneShotSource && pattern.type == BuzzType.UntilDismissed)) {
            if (key.source == AlertSource.Phone) silenced[key] = selection
            buzz(pattern.loops)
            return
        }
        val alert = Alert(key, selection, resolve, dismiss.takeIf { pattern.dismiss }, present, fresh)
        if (active.isEmpty()) unsubscribe = watch?.invoke(::revalidate)
        active[key] = alert
        alert.emit()
    }

    @Synchronized
    fun remove(key: AlertKey) {
        silenced.remove(key)
        queuedTaps.remove(key)
        active.remove(key)?.let { handler.removeCallbacks(it) }
        if (active.isEmpty()) {
            unsubscribe?.invoke()
            unsubscribe = null
        }
    }

    private fun silence(alert: Alert) {
        remove(alert.key)
        // Only sources with in-place updates need to remember a previous stop.
        if (alert.key.source == AlertSource.External || alert.key.source == AlertSource.Phone ||
            (alert.key.source == AlertSource.Own && !alert.fresh)) {
            silenced[alert.key] = alert.selection
        }
    }

    @Synchronized
    fun revalidate() {
        active.values.toList().forEach { it.valid() }
    }

    @Synchronized
    fun onDoubleTap(): Boolean {
        var handled = false
        val batch = mutableListOf<Alert>()
        for (alert in active.values.toList()) {
            val stop = alert.pattern.type == BuzzType.UntilTapped
            if (!stop && alert.dismiss == null) continue
            if (!alert.valid()) continue
            if (stop) silence(alert)
            if (alert.dismiss != null && alert.key !in queuedTaps) {
                queuedTaps[alert.key] = alert
                batch.add(alert)
            }
            handled = true
        }
        if (batch.isNotEmpty()) handler.post { dismissBatch(batch) }
        return handled
    }

    @Synchronized
    private fun dismissBatch(batch: List<Alert>) {
        for (alert in batch) {
            if (queuedTaps[alert.key] !== alert) continue
            queuedTaps.remove(alert.key)
            if (alert.resolve() == alert.pattern && alert.present()) alert.dismiss?.invoke()
        }
    }

    @Synchronized
    fun clear(source: AlertSource? = null) {
        (active.keys + silenced.keys + queuedTaps.keys).filter { source == null || it.source == source }.forEach(::remove)
    }

    companion object {
        // Round to the closest beat so a late callback never produces an immediate echo.
        internal fun nextPulseAt(due: Long, now: Long, interval: Long): Long {
            val late = (now - due).coerceAtLeast(0L)
            val missed = (late + interval / 2) / interval
            return due + (missed + 1) * interval
        }
    }
}
