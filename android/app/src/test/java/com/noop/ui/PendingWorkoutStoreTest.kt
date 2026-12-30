package com.noop.ui

import com.noop.data.HrSample
import com.noop.data.WorkoutRow
import com.noop.location.RoutePoint
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** A finished recording waits on the phone until the database holds it. */
class PendingWorkoutStoreTest {
    private val dir = java.nio.file.Files.createTempDirectory("finished").toFile()
    private val store = PendingWorkoutStore(File(dir, "finished"))
    @After fun clean() { dir.deleteRecursively() }

    private fun workout(start: Long) = PendingWorkout(
        WorkoutRow(deviceId = "my-whoop", startTs = start, endTs = start + 600, sport = "Running", source = "manual", durationS = 590.5, avgHr = 141, maxHr = 160,
                   distanceM = 1_800.25, routePolyline = "_p~iF~ps|U"),
        samples = listOf(HrSample("my-whoop", start, 120), HrSample("my-whoop", start + 1, 121)),
        points = listOf(RoutePoint(50.123456789, 8.5, start * 1_000, 401.25, 4.5), RoutePoint(50.2, 8.5, start * 1_000 + 2_000, null)), guidance = "plan",
        track = """{"startTs":$start,"lane":3}""", marks = "[[60,200]]")

    @Test fun nothingOfARecordingIsLostOnTheWay() {
        val a = workout(1_723_000_000)
        assertTrue(store.save(a))
        assertEquals(listOf(a), PendingWorkoutStore(File(dir, "finished")).all())
    }

    @Test fun aWorkoutWithoutPulseOrRouteIsKeptToo() {
        val a = PendingWorkout(WorkoutRow(deviceId = "my-whoop", startTs = 1, endTs = 1_201, sport = "Yoga", source = "manual", durationS = 1_200.0), emptyList(), emptyList(), null)
        store.save(a)
        assertEquals(listOf(a), store.all())
    }

    @Test fun aSecondRecordingDoesNotReplaceTheFirst() {
        val a = workout(1_723_000_000); val b = workout(1_723_010_000)
        store.save(b); store.save(a)
        assertEquals(listOf(a, b), store.all())
        store.remove(a)
        assertFalse(store.holds(a)); assertEquals(listOf(b), store.all())
    }

    @Test fun aBrokenFileStaysAndHidesNoOther() {
        val a = workout(1_723_000_000)
        store.save(a)
        val broken = File(File(dir, "finished"), "17.json").apply { writeText("{") }
        assertEquals(listOf(a), store.all()); assertTrue(broken.exists())
    }
}
