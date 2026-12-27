package com.noop

import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * The background jobs the app queues when it starts wait until the first page stands. A job that is due begins on the
 * main thread (`SystemJobService.onStartJob`), and on a slow phone, busy with the first page, the system read the
 * missing answer as a hang ("No response to onStartJob", 2026-12-27).
 *
 * Only work whose moment does not matter belongs here: every schedule below keeps its own clock time, and one that is
 * already set runs from the system whether or not the app is open. WorkManager itself starts with the first of them
 * (`NoopApplication.workManagerConfiguration`), because after a forced stop its start hands every overdue job over at
 * once. A process that ends earlier queues them at its next start.
 *
 * Analysis migration required: no.
 */
object LaunchWork {
    /** How long after the start of the process the jobs are queued. */
    internal const val DELAY_MS = 30_000L

    private val startedAt = System.nanoTime()
    private val queue = Executors.newSingleThreadScheduledExecutor { work ->
        Thread(work, "launch-work").apply { isDaemon = true }
    }

    /** What is left of the wait for a process that has run for [elapsedMs]. */
    internal fun remainingMs(elapsedMs: Long): Long = (DELAY_MS - elapsedMs).coerceIn(0, DELAY_MS)

    /** Runs [work] off the main thread once the launch is over; at once, still off the main thread, after that. */
    fun later(work: () -> Unit) {
        val elapsed = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - startedAt)
        queue.schedule({ runCatching(work) }, remainingMs(elapsed), TimeUnit.MILLISECONDS)
    }
}
