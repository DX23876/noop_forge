package com.noop.ui

import com.noop.analytics.Sport
import com.noop.analytics.WorkoutSport
import com.noop.core.StrapPendingStop
import com.noop.core.StrapWorkoutClock
import com.noop.core.StrapWorkoutRule
import com.noop.data.HrSample
import com.noop.location.GpsSession
import com.noop.location.RoutePoint
import com.noop.location.WorkoutTrail
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Starting and finishing a workout with the strap, driven tap by tap against a stand-in for the phone: what is started,
 * held, resumed, saved and thrown away, and what the strap answers. The twin of iOS `StrapWorkoutControlTests`. What a tap
 * means is the core's (`StrapWorkoutTapTests`); [Rule] stands in for it with the same answers.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class StrapWorkoutControlTest {
    private val dir = java.nio.file.Files.createTempDirectory("strap-workout").toFile()
    private val disk = java.util.concurrent.Executors.newSingleThreadExecutor()

    @After fun clean() { GpsSession.stop(); disk.shutdown(); disk.awaitTermination(5, java.util.concurrent.TimeUnit.SECONDS); dir.deleteRecursively() }

    private class Rule : StrapWorkoutRule {
        var answers = true
        override fun answer(running: Boolean, startedByTapAtMs: Long?, stop: StrapPendingStop?, busy: Boolean,
                            nowMs: Long): StrapWorkoutRule.Reply? = when {
            !answers -> null
            busy -> StrapWorkoutRule.Reply(StrapWorkoutRule.Answer.NOTHING, 0)
            !running -> StrapWorkoutRule.Reply(StrapWorkoutRule.Answer.START, 1)
            stop != null -> StrapWorkoutRule.Reply(StrapWorkoutRule.Answer.GO_ON, 1)
            startedByTapAtMs != null && nowMs - startedByTapAtMs < 10_000 ->
                StrapWorkoutRule.Reply(StrapWorkoutRule.Answer.TAKE_BACK_START, 3)
            else -> StrapWorkoutRule.Reply(StrapWorkoutRule.Answer.FINISH, 3)
        }

        override fun settle(stop: StrapPendingStop, clock: StrapWorkoutClock?, nowMs: Long): StrapWorkoutRule.Settlement? = when {
            !answers -> null
            clock?.startMs != stop.workoutStartMs || clock.pausedAtMs != stop.pausedAtMs -> StrapWorkoutRule.Settlement.DROP
            nowMs - stop.tappedAtMs < 10_000 -> StrapWorkoutRule.Settlement.WAIT
            clock.activeSeconds(stop.tappedAtMs) < 60 -> StrapWorkoutRule.Settlement.DISCARD
            else -> StrapWorkoutRule.Settlement.FINISH
        }

        override fun sport(chosen: String, recent: List<String>): String? = chosen.ifEmpty { recent.firstOrNull() ?: "Running" }
        override fun limits() = StrapWorkoutRule.Limits(undoMs = 10_000, readyMs = 1_800_000)
    }

    private class Phone(private val now: () -> Long) : StrapWorkoutPhone {
        override var clock: StrapWorkoutClock? = null
        override var pendingStop: StrapPendingStop? = null
        override var chosenSport = ""
        override var recentSports = listOf<String>()
        var isBusy = false
        var interrupted: StrapWorkoutClock? = null
        val started = mutableListOf<Pair<String, Boolean>>()
        val savedAt = mutableListOf<Long>()
        var discarded = 0
        var standingBy = false
        val buzzes = mutableListOf<Int>()

        /** The app was ended in a workout: it is read back from its records on disk, as the real phone does. */
        var records: (() -> AppViewModel.ActiveWorkout?)? = null
        var readBack: AppViewModel.ActiveWorkout? = null

        override suspend fun restored() {
            interrupted?.let { clock = it; interrupted = null }
            records?.let { read -> records = null; readBack = read(); clock = readBack?.strapClock }
        }
        override suspend fun busy() = isBusy
        override fun route(sport: Sport) = false
        override fun remember(sport: Sport, route: Boolean) = Unit
        override fun start(sport: Sport, route: Boolean): Boolean {
            started += sport.name to route
            clock = StrapWorkoutClock(now(), null, false, 0)
            return true
        }
        override fun hold(atMs: Long): Long? {
            clock = clock?.let { it.copy(pausedAtMs = it.pausedAtMs ?: atMs, pausedAutomatically = false) }
            return clock?.pausedAtMs
        }
        override fun goOn() {
            clock = clock?.let { it.copy(pausedAtMs = null, pausedDurationMs = it.pausedDurationMs + (now() - (it.pausedAtMs ?: now()))) }
        }
        override fun finish(atMs: Long) { savedAt += readBack?.endsAt(atMs) ?: atMs; clock = null }
        override fun discard() { discarded++; clock = null }
        override fun standBy(on: Boolean) { standingBy = on }
        override fun buzz(times: Int) { buzzes += times }
        var refusals = 0
        override fun finishFirst() { refusals++ }
        override fun log(line: String) = Unit
    }

    private inner class Bench(val scope: TestScope) {
        val rule = Rule()
        val phone = Phone { T0 + scope.testScheduler.currentTime }
        val control = StrapWorkoutControl(phone, rule, scope.backgroundScope, { T0 + scope.testScheduler.currentTime },
                                          StandardTestDispatcher(scope.testScheduler))
        val now get() = T0 + scope.testScheduler.currentTime

        fun wait(seconds: Int) { scope.advanceTimeBy(seconds * 1_000L); scope.runCurrent() }
        fun tap(after: Int = 0) { if (after > 0) wait(after); control.tap(); scope.runCurrent() }
    }

    private fun bench(block: Bench.() -> Unit) = runTest { Bench(this).block() }

    @Test fun aRunIsSavedAtTheTapNotAtTheEndOfTheTenSeconds() = bench {
        tap()
        assertEquals(listOf("Running" to false), phone.started)
        tap(after = 1_800)
        val finished = now
        assertNotNull("still there while it can be taken back", phone.clock)
        wait(9)
        assertTrue(phone.savedAt.isEmpty())
        wait(2)
        assertEquals(listOf(finished), phone.savedAt)
        assertEquals(listOf(1, 3), phone.buzzes)
        assertNull(phone.pendingStop)
    }

    @Test fun aMistakenFinishGoesOnWithTheSameWorkout() = bench {
        tap(); tap(after = 600)
        val start = phone.clock?.startMs
        tap(after = 5)
        assertEquals(start, phone.clock?.startMs)
        assertNull(phone.clock?.pausedAtMs)
        wait(60)
        assertTrue("the finish was taken back", phone.savedAt.isEmpty())
        tap(after = 600); wait(11)
        assertEquals(1, phone.savedAt.size)
        assertEquals(listOf(1, 3, 1, 3), phone.buzzes)
    }

    @Test fun aMistakenStartLeavesNothing() = bench {
        tap(); tap(after = 4)
        assertEquals(1, phone.discarded)
        assertNull(phone.clock)
        assertTrue(phone.savedAt.isEmpty())
    }

    @Test fun aWorkoutPausedByHandStaysPausedWhenItsFinishIsTakenBack() = bench {
        tap(); wait(300)
        phone.clock = phone.clock?.copy(pausedAtMs = now)
        tap(after = 100); tap(after = 3)
        assertNotNull(phone.clock?.pausedAtMs)
    }

    @Test fun aWorkoutPausedByStandingStillRunsAgainWhenItsFinishIsTakenBack() = bench {
        tap(); wait(300)
        phone.clock = phone.clock?.copy(pausedAtMs = now, pausedAutomatically = true)
        tap(after = 20); tap(after = 3)
        assertNull(phone.clock?.pausedAtMs)
    }

    @Test fun underAMinuteIsNotKept() = bench {
        tap(); tap(after = 30); wait(11)
        assertEquals(1, phone.discarded)
        assertTrue(phone.savedAt.isEmpty())
    }

    @Test fun aWorkoutEndedOnThePhoneMeanwhileIsNotSavedAgain() = bench {
        tap(); tap(after = 600)
        phone.clock = null
        wait(11)
        assertTrue(phone.savedAt.isEmpty())
        assertNull(phone.pendingStop)
    }

    @Test fun aStrengthSessionKeepsTheTap() = bench {
        phone.isBusy = true
        tap()
        assertTrue(phone.started.isEmpty())
        assertTrue("no buzz means nothing happened", phone.buzzes.isEmpty())
    }

    /** Android ended the process in the ten seconds: the workout comes back and is saved at the tap. */
    @Test fun aFinishHeldWhenTheProcessEndedIsCarriedOut() = bench {
        val start = now - 2_000_000
        val tapped = now - 60_000
        phone.interrupted = StrapWorkoutClock(start, tapped, false, 0)
        phone.pendingStop = StrapPendingStop(start, tapped, tapped, wasPaused = false)
        control.settle(); wait(0)
        assertEquals(listOf(tapped), phone.savedAt)
    }

    /** A tap in a new process finishes the workout it was ended in and does not start a second one. */
    @Test fun aTapFindsTheInterruptedWorkout() = bench {
        phone.interrupted = StrapWorkoutClock(now - 2_000_000, null, false, 0)
        tap()
        assertTrue(phone.started.isEmpty())
        assertNotNull(phone.pendingStop)
    }

    /** What a run leaves on disk when the phone ends the app in it. [byStrap]: it waited for the double tap, with GPS on before. */
    private fun runOnDisk(startMs: Long, seconds: Int, byStrap: Boolean, held: Long? = null): () -> AppViewModel.ActiveWorkout? {
        val file = java.io.File(dir, "trail.log")
        val running = WorkoutTrail(file, disk)
        fun point(s: Int) = RoutePoint(52.5 + s * 0.00003, 13.4, startMs + s * 1_000L)
        if (byStrap) { GpsSession.standBy(); GpsSession.append(point(-5)) }
        running.begin(startMs, "Running", hasRoute = true)
        GpsSession.start(startMs, "Running", running)
        for (s in 0..seconds step 10) GpsSession.append(point(s))
        held?.let { GpsSession.pause(it) }
        GpsSession.keep()
        disk.submit {}.get()
        val journal = ActiveWorkoutStore.Snapshot(startMs, "Running", "my-whoop", listOf(HrSample("my-whoop", startMs / 1_000 + 30, 140)), 140, 140, 1.0, pausedAtMs = held)
        return {
            // A new process: nothing is in memory, all comes from the file.
            GpsSession.stop()
            val again = WorkoutTrail(file, disk)
            InterruptedWorkout(journal, again.load()).runningAgain(null, again)
        }
    }

    /** Ended by the phone in a run started on the phone: the tap finishes that run where its records end. */
    @Test fun aTapFinishesARunThePhoneEnded() = bench {
        val start = now - 2_000_000
        phone.records = runOnDisk(start, seconds = 600, byStrap = false)
        tap()
        assertTrue(phone.started.isEmpty())
        assertEquals(61, phone.readBack?.track?.size)
        assertEquals(start + 600_000, phone.clock?.pausedAtMs)
        wait(11)
        assertEquals("not at the tap: nothing is known of the time without the app", listOf(start + 600_000), phone.savedAt)
    }

    /** The same for a run the strap started: its way has no position from before the start. A second tap keeps it, still paused. */
    @Test fun aRunStartedByTheStrapComesBackToo() = bench {
        val start = now - 2_000_000
        phone.records = runOnDisk(start, seconds = 600, byStrap = true)
        tap(); tap(after = 4)
        assertEquals(61, phone.readBack?.track?.size)
        assertEquals("the wearer is asked before it goes on", start + 600_000, phone.clock?.pausedAtMs)
        wait(60)
        assertTrue(phone.savedAt.isEmpty())
    }

    /** Started and finished by the strap, and the phone ended the app while the finish was held: saved at the tap, way and all. */
    @Test fun aHeldFinishOfARunIsCarriedOutAfterTheEndOfTheApp() = bench {
        val start = now - 2_000_000
        val tapped = start + 603_000
        phone.records = runOnDisk(start, seconds = 600, byStrap = true, held = tapped)
        phone.pendingStop = StrapPendingStop(start, tapped, tapped, wasPaused = false)
        control.settle(); wait(0)
        assertEquals(listOf(tapped), phone.savedAt)
        assertEquals(61, phone.readBack?.track?.size)
        assertNull(phone.pendingStop)
    }

    @Test fun withoutAnAnswerFromTheCoreTheHeldWorkoutStays() = bench {
        tap(); tap(after = 600)
        rule.answers = false
        wait(60)
        assertNotNull(phone.clock)
        assertTrue(phone.savedAt.isEmpty())
        rule.answers = true
        wait(12)
        assertEquals(1, phone.savedAt.size)
    }

    @Test fun aReadyWorkoutStartsWithItsSportAndRoute() = bench {
        phone.chosenSport = "Walking"
        control.getReady(WorkoutSport.all.first { it.name == "Cycling" }, route = true); wait(0)
        assertTrue(phone.standingBy)
        assertTrue("only the tap starts it", phone.started.isEmpty())
        tap(after = 120)
        assertEquals(listOf("Cycling" to true), phone.started)
        assertNull(control.ready.value)
        assertTrue(control.startToShow.value)
    }

    /** Nothing waits that the tap could not start, and the wearer is told why. */
    @Test fun nothingGetsReadyWhileAnotherWorkoutRuns() = bench {
        phone.isBusy = true
        control.getReady(WorkoutSport.all.first { it.name == "Cycling" }, route = true); wait(0)
        assertNull(control.ready.value)
        assertFalse(phone.standingBy)
        assertEquals(1, phone.refusals)
    }

    @Test fun aReadyWorkoutStopsWaitingAfterHalfAnHour() = bench {
        control.getReady(WorkoutSport.all.first { it.name == "Cycling" }, route = true); wait(0)
        wait(1_801)
        assertNull(control.ready.value)
        assertFalse(phone.standingBy)
    }

    /** The router acts on a higher count alone: the live state also changes with every pulse and is rebuilt between links. */
    @Test fun aTapIsAnsweredOnce() {
        val taps = StrapTapRouter.NewTaps(handled = 3)
        assertFalse("from before the listener was there", taps.isNew(3))
        assertTrue(taps.isNew(4))
        assertFalse(taps.isNew(4))
        assertFalse(taps.isNew(0))
        assertTrue(taps.isNew(5))
    }

    @Test fun aHeldFinishIsReadBackAsItWasWritten() {
        val stop = StrapPendingStop(1_766_000_000_123, 1_766_000_600_456, 1_766_000_600_000, wasPaused = true)
        assertEquals(stop, StrapPendingStop.decode(stop.encoded()))
        assertNull(StrapPendingStop.decode("{}"))
        assertNull(StrapPendingStop.decode(null))
    }

    private companion object { const val T0 = 1_766_000_000_000L }
}
