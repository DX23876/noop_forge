package com.noop.core

import android.os.Looper
import java.util.concurrent.CountDownLatch

/**
 * The thread Swift's main actor lives on in this process: one looper thread of the core's own, never Android's UI
 * thread.
 *
 * About eighty of the core's services and the whole analysis pass are `@MainActor`, and the history rebuild after an
 * analysis update holds that actor for seconds at a time. While it was bound to the UI thread, every one of those
 * stretches kept the phone from answering a touch, also when Kotlin had asked from a background thread: "NOOP isn't
 * responding" several times in an hour (issue #215). Swift only asks that main-actor work runs on ONE thread, so that
 * thread is this one.
 *
 * libdispatch takes the thread that loads it as its main thread, for good, and hands the main queue to any pool
 * thread once that thread ends. So this thread loads the library, hooks the queue into its looper and then runs for
 * as long as the process does.
 */
internal object CoreMainThread {
    const val NAME = "core-main"

    /** What the UI thread has, and what the main actor had while it ran there; a Java thread gets about 1 MB. */
    private const val STACK_BYTES = 8L * 1024 * 1024

    /** What [SwiftCore.installMainActor] answered; null before the core loaded, or when this build has none. */
    @Volatile var installCode: Int? = null
        private set

    /**
     * Runs [load] on the new thread and, when it answers true, [install], then keeps the thread as the main actor's.
     * Returns what [load] answered, once [install] has run. Call once.
     */
    fun start(load: () -> Boolean, install: () -> Int): Boolean {
        val ready = CountDownLatch(1)
        var loaded = false
        Thread(null, {
            try {
                loaded = load()
                if (loaded) {
                    Looper.prepare()
                    installCode = install()
                }
            } finally {
                ready.countDown()
            }
            if (loaded) Looper.loop()
        }, NAME, STACK_BYTES).apply { isDaemon = true }.start()
        ready.awaitThroughInterrupts()
        return loaded
    }

    /** An interrupted caller still waits: giving up here would load the core a second time, on a second thread. */
    private fun CountDownLatch.awaitThroughInterrupts() {
        var interrupted = false
        while (true) {
            try {
                await()
                break
            } catch (_: InterruptedException) {
                interrupted = true
            }
        }
        if (interrupted) Thread.currentThread().interrupt()
    }
}
