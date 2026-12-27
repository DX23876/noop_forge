package com.noop

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** The jobs of a launch wait for the first page, and nothing starts WorkManager before them. */
class LaunchWorkTest {
    @Test fun theWaitCountsFromTheStartOfTheProcess() {
        assertEquals(30_000L, LaunchWork.remainingMs(0))
        assertEquals(10_000L, LaunchWork.remainingMs(20_000))
        assertEquals(0L, LaunchWork.remainingMs(90_000))
    }

    @Test fun theLaunchQueuesNoJobItself() {
        val app = File("src/main/java/com/noop/NoopApplication.kt").readText()
        val activity = File("src/main/java/com/noop/ui/MainActivity.kt").readText()
        for (name in listOf("StressWidgetRefresh.ensureScheduled", "StaleBatteryWorker.ensureScheduled",
                            "StoreCompactionWorker.ensureScheduled", "CoreExerciseMedia.enqueueInstall")) {
            val line = app.lines().first { name in it }
            assertTrue("$name waits for the launch", "LaunchWork.later" in line)
        }
        for (name in listOf("DebugExportScheduler.reschedule", "CoachBriefScheduler.reschedule",
                            "CoachMemoryScheduler.reschedule", "BackupSync.reschedule",
                            "SelfHostedPushScheduler.enqueueLaunchCatchUp", "StudioReminderScheduler.replan")) {
            val line = activity.lines().first { "$name(applicationContext)" in it }
            assertTrue("$name waits for the launch", "LaunchWork.later" in line)
        }
        val manifest = File("src/main/AndroidManifest.xml").readText()
        assertTrue("androidx.work.WorkManagerInitializer" in manifest)
        assertFalse("WorkManager.initialize" in app)
    }
}
