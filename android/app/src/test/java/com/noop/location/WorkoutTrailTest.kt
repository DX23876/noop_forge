package com.noop.location

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.util.concurrent.Executors

/** A running workout on disk: nothing but its last seconds is lost when the phone ends the app. */
class WorkoutTrailTest {
    private val dir = java.nio.file.Files.createTempDirectory("trail").toFile()
    private val file = File(dir, "active/trail.log")
    private val executor = Executors.newSingleThreadExecutor()
    private var now = 1_700_000_000_000L
    private val trail = WorkoutTrail(file, executor) { now }
    private val start = 1_700_000_000_000L
    private fun point(i: Int) = RoutePoint(50.0 + i * 0.0001, 8.5, start + i * 2_000, if (i % 2 == 0) 100.25 + i else null, 4.5)
    private fun settle() { executor.submit {}.get() }

    @After fun clean() { executor.shutdown(); dir.deleteRecursively() }

    @Test fun everythingComesBack() {
        trail.begin(start, "Running, outdoors", hasRoute = true)
        trail.point(point(0)); trail.point(point(1)); trail.seaLevel(35.5); trail.guidance("""{"a":1}"""); trail.guidance("""{"a":2}""")
        trail.broken(); trail.broken(); trail.point(point(2))
        assertEquals(WorkoutTrail.Kept(start, "Running, outdoors", true, listOf(point(0), point(1), point(2)), listOf(2), 35.5, """{"a":2}"""), trail.load())
    }

    @Test fun pointsAreGatheredForAFewSeconds() {
        trail.begin(start, "Running", true); settle()
        val head = file.readText()
        trail.point(point(0)); settle()
        assertEquals(head, file.readText())
        now += WorkoutTrail.INTERVAL_MS
        trail.point(point(1)); settle()
        assertEquals(2, file.readText().removePrefix(head).lines().count { it.startsWith("p,") })
        // A pause or a lap does not wait.
        trail.point(point(2)); trail.flush(); settle()
        assertTrue(file.readText().contains("p,${point(2).tMs},"))
    }

    @Test fun aLineCutOffCostsOnlyItself() {
        trail.begin(start, "Running", true); trail.point(point(0)); trail.flush(); settle()
        file.appendText("p,17000000")
        assertEquals(listOf(point(0)), trail.load()!!.points)
        trail.point(point(1)); trail.flush()
        assertEquals(listOf(point(0), point(1)), trail.load()!!.points)
    }

    @Test fun anotherWorkoutBeginsAnew() {
        trail.begin(start, "Running", true); trail.point(point(0)); trail.flush()
        trail.begin(start + 1, "Yoga", false)
        assertEquals(WorkoutTrail.Kept(start + 1, "Yoga", false), trail.load())
    }

    @Test fun afterTheEndNothingComesBack() {
        trail.begin(start, "Running", true); trail.point(point(0)); trail.clear(); trail.point(point(1))
        assertNull(trail.load())
    }

    @Test fun aRestoredWayStandsStillUntilItIsContinued() {
        val kept = WorkoutTrail.Kept(start, "Running", true, listOf(point(0), point(1), point(20), point(21)), listOf(2), seaLevelM = 10.0)
        GpsSession.restore(kept, pausedAtMs = start + 60_000, pausedDurationMs = 0, trail = trail)
        val step = com.noop.analytics.RouteMath.haversineMeters(kept.points.map { com.noop.analytics.RouteMath.LatLng(it.lat, it.lon) }[0], com.noop.analytics.RouteMath.LatLng(point(1).lat, 8.5))
        assertEquals("the way over a break is not known", 2 * step, GpsSession.state.value.distanceM, 0.01)
        GpsSession.append(point(30))
        assertEquals(4, GpsSession.state.value.points.size)
        assertTrue(GpsSession.state.value.isInterrupted)
        GpsSession.resume(); GpsSession.append(point(40)); GpsSession.append(point(41))
        assertEquals(3 * step, GpsSession.state.value.distanceM, 0.01)
        assertEquals(110.25, GpsSession.stopWithPoints().second.first().altitudeM!!, 0.0)
    }
}
