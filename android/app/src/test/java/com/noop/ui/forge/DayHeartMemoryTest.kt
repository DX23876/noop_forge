package com.noop.ui.forge

import com.noop.core.CoreForgeDisplay
import com.noop.core.CoreRead
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** The pulse card opens on the curve it last drew, of this day and this strap only. */
class DayHeartMemoryTest {
    private val day = 1_790_000_000L
    private val data = DayHeartData(
        day - 3_600, day + 43_200, listOf(CoreRead.HeartPoint(day, 52.0), CoreRead.HeartPoint(day + 300, 61.5)),
        (day - 3_600)..(day + 7_200), CoreForgeDisplay.DaySummary(50.0, null, 61.5, day + 300, 1.2, 30), 40.0, 70.0,
        listOf(0.0, 1.5), listOf(ChartGapMark(1.0, 2.0, false, "No data"), ChartGapMark(3.0, 4.0, true, "estimated", 300.0)))

    @Test fun theCurveStandsAgain() {
        val back = DayHeartMemory.decode(DayHeartMemory.encode(data, "a", day), "a", day, data.now + 60)
        assertNotNull(back)
        assertEquals(data.heart, back!!.heart)
        assertEquals(data.sleep, back.sleep)
        assertEquals(data.summary, back.summary)
        assertEquals(data.brushLevels, back.brushLevels)
        assertEquals(data.gaps, back.gaps)
        assertEquals(data.windowStart to data.now, back.windowStart to back.now)
    }

    @Test fun anotherDayOrStrapStartsEmpty() {
        val json = DayHeartMemory.encode(data, "a", day)
        assertNull(DayHeartMemory.decode(json, "b", day, data.now + 60))
        assertNull(DayHeartMemory.decode(json, "a", day + 86_400, data.now + 60))
    }

    @Test fun stressOfHoursAgoIsNotNow() {
        val back = DayHeartMemory.decode(DayHeartMemory.encode(data, "a", day), "a", day, data.now + 3 * 3_600)
        assertNull(back!!.summary!!.stressNow)
        assertEquals(30, back.summary!!.highStressMinutes)
    }
}

/** The order of the three scores (Swift `TodayScoreOrderTests`). */
class TodayScoreOrderTest {
    @Test fun everyOrderComesBackAndNonsenseDoesNot() {
        assertEquals(6, TodayScoreOrder.all.toSet().size)
        assertEquals(TodayScoreOrder.standard, TodayScoreOrder.all.first())
        for (order in TodayScoreOrder.all) assertEquals(order, TodayScoreOrder.resolve(order.joinToString(",")))
        for (word in listOf(null, "", "rest", "rest,rest,charge", "sleep,charge,rest")) {
            assertEquals(TodayScoreOrder.standard, TodayScoreOrder.resolve(word))
        }
    }

    @Test fun aTipPointsAtTheScoreWhereverItStands() {
        val order = listOf("rest", "charge", "effort")
        assertEquals(Triple(0.5f, 5f / 6, 1f / 6), heroPlaces(ThemeHeaderScores.RINGS, order))
        assertEquals(0.5f, heroPlaces(ThemeHeaderScores.LARGE, order)!!.third)
        assertNull(heroPlaces(ThemeHeaderScores.BARS, order))
    }
}
