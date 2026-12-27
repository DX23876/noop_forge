package com.noop.core

import android.content.Context
import com.noop.core.CoreStudio.int
import com.noop.core.CoreStudio.objects
import com.noop.location.RoutePointStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.yield
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Brings the ways of the workouts up to date (`routes.refresh`, `routes.put`): once after the app has started and after a workout
 * with a way is saved, never when a page opens. Best times, ways on a map and heat read what this leaves behind.
 *
 * One thread below the screens' reads and one run at a time; runs asked for meanwhile become one more. When nothing is new it is
 * one short call. As the iPhone's `RouteRefresh`.
 *
 * Analysis migration required: no. It fills what the core's recipe step rebuilds too.
 */
object CoreRouteRefresh {
    /** Rows of one pass, so that a screen's read never waits long behind it. */
    private const val PASS = 50
    /** After the first screen has read its values. */
    private const val AFTER_LAUNCH_MS = 8_000L

    @OptIn(ExperimentalCoroutinesApi::class)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))
    private val launched = AtomicBoolean(false)
    private val waiting = AtomicBoolean(false)
    private val running = Mutex()

    /** Once per process, when the first screen opens. */
    fun afterLaunch(context: Context) {
        if (launched.compareAndSet(false, true)) start(context, AFTER_LAUNCH_MS)
    }

    /** Returns at once. */
    fun start(context: Context, afterMs: Long = 0) {
        val app = context.applicationContext
        if (!waiting.compareAndSet(false, true)) return
        scope.launch {
            delay(afterMs)
            running.withLock {
                // From here on a new request is a run of its own: this one may already have read past its workout.
                waiting.set(false)
                run(app)
            }
        }
    }

    private suspend fun run(context: Context) {
        // Every workout handed over is off the list; one that will not leave it ends the run.
        val handed = HashSet<CoreWorkoutKey>()
        while (true) {
            val answer = CoreRoutes.refresh(context, PASS).json ?: return
            val due = answer.optJSONArray("due").objects()
                .map { CoreWorkoutKey(it.getString("deviceId"), it.getLong("startTs"), it.getString("sport")) }.filter { handed.add(it) }
            for (workout in due) {
                CoreRoutes.put(context, workout, points(context, workout))
                yield()
            }
            if (due.isEmpty() && (answer.int("left") ?: 0) == 0) return
            yield()
        }
    }

    private fun points(context: Context, workout: CoreWorkoutKey): List<CoreFix> =
        RoutePointStore.load(context, workout.startTs, workout.sport).orEmpty().map { CoreFix(it.lat, it.lon, it.tMs / 1000.0) }
}
