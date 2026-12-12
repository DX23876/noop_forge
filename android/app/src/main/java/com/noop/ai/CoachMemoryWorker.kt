package com.noop.ai

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.noop.core.CoreCoach
import com.noop.core.CoreCoachMemory
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import java.util.concurrent.TimeUnit

/**
 * The coach memory's night run on Android (2026-12-12), the twin of iOS's `SemanticMemoryBackgroundTask`: while the
 * phone charges and rests, the core works the whole backlog at the charger pace (`IndexingPace`). Android gives one
 * run about ten minutes, so a run that ends with rows left and the phone still charging queues the next one.
 */
class CoachMemoryWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = coroutineScope {
        val context = applicationContext
        runCatching { CoreCoach.configureFromStores(context) }
        if (!CoachMemoryModel.installIfPresent(context)) return@coroutineScope Result.success()
        var status: CoreCoachMemory.Status? = null
        val job = launch(Dispatchers.IO) { status = CoreCoachMemory.run(context, "night") }
        try {
            job.join()
        } catch (e: CancellationException) {
            // The window closed: the core stops between rows; every committed row stays.
            CoreCoachMemory.stop()
            throw e
        }
        val left = status?.pending ?: 0
        val charging = CoreCoachMemory.conditions(context).optBoolean("charging")
        if (left > 0 && charging && status?.pausedText == null) CoachMemoryScheduler.continueTonight(context)
        Result.success()
    }
}

object CoachMemoryScheduler {
    private const val NIGHTLY = "noop_coach_memory_nightly"
    private const val CONTINUE = "noop_coach_memory_continue"

    private fun constraints() = Constraints.Builder()
        .setRequiresCharging(true)
        .setRequiresDeviceIdle(true)
        .setRequiresBatteryNotLow(true)
        .build()

    /** Once a day while the phone charges and rests. KEEP, so app starts do not reset the period. */
    fun reschedule(context: Context) {
        val request = PeriodicWorkRequestBuilder<CoachMemoryWorker>(1, TimeUnit.DAYS)
            .setConstraints(constraints())
            .build()
        WorkManager.getInstance(context.applicationContext)
            .enqueueUniquePeriodicWork(NIGHTLY, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    /** One more run under the same conditions, for a backlog the last window did not finish. */
    fun continueTonight(context: Context) {
        val request = OneTimeWorkRequestBuilder<CoachMemoryWorker>()
            .setConstraints(constraints())
            .setInitialDelay(1, TimeUnit.MINUTES)
            .build()
        WorkManager.getInstance(context.applicationContext)
            .enqueueUniqueWork(CONTINUE, ExistingWorkPolicy.REPLACE, request)
    }
}
