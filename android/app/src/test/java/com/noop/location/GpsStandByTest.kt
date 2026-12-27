package com.noop.location

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** GPS on before the start: it says when a position came in, keeps none, and the start takes it over without a gap. */
class GpsStandByTest {
    @After fun clear() { GpsSession.stop() }

    @Test fun positionsBeforeTheStartAreNotPartOfTheRoute() {
        GpsSession.standBy()
        assertFalse(GpsSession.state.value.standByHasFix)
        GpsSession.append(RoutePoint(52.5, 13.4, 1_000, null))
        assertTrue(GpsSession.state.value.standByHasFix)
        assertTrue(GpsSession.state.value.points.isEmpty())

        GpsSession.start(2_000, "Running")
        val running = GpsSession.state.value
        assertTrue(running.active)
        assertFalse(running.standingBy)
        GpsSession.append(RoutePoint(52.501, 13.4, 3_000, null))
        assertEquals(1, GpsSession.state.value.points.size)
    }

    @Test fun neitherTouchesARunningRoute() {
        GpsSession.start(2_000, "Running")
        GpsSession.standBy()
        GpsSession.endStandBy()
        assertTrue(GpsSession.state.value.active)
    }
}
