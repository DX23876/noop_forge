package com.noop.ui

import com.noop.data.HrSample
import com.noop.location.RoutePoint
import com.noop.location.WorkoutTrail
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** A workout the phone interrupted is put together from its two records. */
class InterruptedWorkoutTest {
    private val start = 1_700_000_000_000L
    private fun hr(s: Int) = HrSample("my-whoop", start / 1000 + s, 120 + s % 10)
    private fun pulse(samples: List<HrSample>, pausedAtMs: Long? = null) =
        ActiveWorkoutStore.Snapshot(start, "Running", "my-whoop", samples, 121, 130, 4.0, pausedAtMs = pausedAtMs, pausedDurationMs = 5_000)
    private fun trail(startMs: Long = start, lastS: Int = 90) =
        WorkoutTrail.Kept(startMs, "Running", true, listOf(RoutePoint(50.0, 8.0, startMs), RoutePoint(50.001, 8.0, startMs + lastS * 1000L)), guidance = "plan")

    @Test fun itEndsWhereTheLongerRecordDoes() {
        assertEquals(start + 90_000, InterruptedWorkout(pulse(listOf(hr(1), hr(60))), trail()).lastKnownMs)
        assertEquals(start + 120_000, InterruptedWorkout(pulse(listOf(hr(1), hr(120))), trail()).lastKnownMs)
    }

    @Test fun aPauseIsWhereItStands() = assertEquals(start + 70_000, InterruptedWorkout(pulse(listOf(hr(60)), pausedAtMs = start + 70_000), trail()).lastKnownMs)

    @Test fun theWayOfAnotherWorkoutIsLeftOut() {
        val found = InterruptedWorkout(pulse(listOf(hr(60))), trail(startMs = start - 9_000_000))
        assertFalse(found.hasRoute); assertNull(found.trail); assertEquals(start, found.startMs)
    }

    @Test fun oneRecordAloneIsEnough() {
        val way = InterruptedWorkout(null, trail())
        assertTrue(way.hasRoute); assertEquals(start, way.startMs); assertEquals("Running", way.sport); assertEquals(start + 90_000, way.lastKnownMs)
        assertNull(InterruptedWorkout(null, null).startMs)
    }

    @Test fun readingsAreJoinedOnce() {
        assertEquals(listOf(hr(1), hr(2), hr(3)), InterruptedWorkout.joined(listOf(hr(1), hr(2)), listOf(hr(2), hr(3))))
        assertEquals(listOf(hr(3)), InterruptedWorkout.joined(emptyList(), listOf(hr(3))))
    }
}
