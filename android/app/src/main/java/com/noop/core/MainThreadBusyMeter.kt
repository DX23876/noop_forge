package com.noop.core

import android.os.Handler
import android.os.Looper
import android.view.Choreographer

/**
 * How long the main thread was held during one analysis pass, for the strap log (audit 2026-12-19, Q5).
 *
 * The core's main actor runs on the Android main thread, so a pass can hold the UI. This counts the frames that
 * came late while a pass ran: every gap between two frames over [LONG_FRAME_MS] is time the thread did something
 * other than draw. It only observes; nothing waits on it. With the app in the background no frame is drawn and
 * the line says so, rather than claiming the thread was free.
 */
internal object MainThreadBusyMeter {
    private const val LONG_FRAME_MS = 50L
    private const val FRAME_MS = 16.7
    private val main = Handler(Looper.getMainLooper())

    private class Run(val startedNs: Long) : Choreographer.FrameCallback {
        @Volatile var active = true
        var lastFrameNs = 0L
        var frames = 0
        var longFrames = 0
        var busyMs = 0.0
        var longestMs = 0.0

        override fun doFrame(frameTimeNanos: Long) {
            if (!active) return
            if (lastFrameNs != 0L) {
                val gapMs = (frameTimeNanos - lastFrameNs) / 1_000_000.0
                if (gapMs > LONG_FRAME_MS) {
                    longFrames += 1
                    busyMs += gapMs - FRAME_MS
                    if (gapMs > longestMs) longestMs = gapMs
                }
            }
            lastFrameNs = frameTimeNanos
            frames += 1
            Choreographer.getInstance().postFrameCallback(this)
        }
    }

    @Volatile private var run: Run? = null

    /** Starts counting, unless a pass is already counted. Callable from any thread. */
    fun start() {
        if (run != null) return
        val r = Run(System.nanoTime())
        run = r
        main.post { if (r.active) Choreographer.getInstance().postFrameCallback(r) }
    }

    /** Stops counting and returns the strap-log line, or null when no pass was being counted. */
    fun stop(): String? {
        val r = run ?: return null
        run = null
        r.active = false
        val seconds = (System.nanoTime() - r.startedNs) / 1_000_000_000.0
        return if (r.frames < 2) {
            "analysis main thread: no frames drawn in %.1f s (app not on screen)".format(java.util.Locale.ROOT, seconds)
        } else {
            "analysis main thread: %d long frames, %.0f ms held, longest %.0f ms, %d frames in %.1f s".format(
                java.util.Locale.ROOT, r.longFrames, r.busyMs, r.longestMs, r.frames, seconds)
        }
    }
}
