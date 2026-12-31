package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** What the core answers to a start (`training.startDraft`): the workout, the one in the way, or nothing. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE, application = android.app.Application::class)
class StrengthStartParseTest {
    @Test fun aRunningWorkoutIsNamedAndNeverReadAsStarted() {
        val answer = CoreTraining.parseStart(
            """{"running":{"id":"A","title":"Push","startedAt":100,"doneSets":3,"holdsWork":true,"forgotten":false}}""")
        assertEquals(CoreTraining.Start.InTheWay(CoreTraining.Running("A", "Push", 100, 3, holdsWork = true, problem = null)), answer)
    }

    @Test fun aDraftIsAStartAndNothingIsAFailure() {
        val started = CoreTraining.parseStart("""{"id":"B","title":"Pull","startedAt":200,"exercises":[]}""")
        assertTrue(started is CoreTraining.Start.Started)
        listOf(null, "null", """{"error":"x"}""", "").forEach { assertEquals(CoreTraining.Start.Failed, CoreTraining.parseStart(it)) }
    }
}
