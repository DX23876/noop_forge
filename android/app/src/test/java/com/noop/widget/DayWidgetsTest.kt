package com.noop.widget

import com.noop.ui.logicalDay
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The day widgets keep the app's day, which rolls at 04:00, and read what an older version stored. */
class DayWidgetsTest {
    private fun day(month: Int, day: Int, hour: Int) =
        logicalDay(ZonedDateTime.of(2026, month, day, hour, 0, 0, 0, ZoneId.of("Europe/Berlin"))).toString()

    private val food = """{"day":"2026-12-22","eaten":1850,"protein":120,"carbs":180,"fat":60,"goal":2300}"""

    @Test fun foodLoggedInTheEveningStaysUntilFour() {
        assertEquals(1850.0, DayWidgets.parseFood(food, day(12, 22, 23))!!.eaten, 0.0)
        assertEquals(1850.0, DayWidgets.parseFood(food, day(12, 23, 0))!!.eaten, 0.0)
        assertEquals(450.0, DayWidgets.parseFood(food, day(12, 23, 3))!!.left!!, 0.0)
        assertNull(DayWidgets.parseFood(food, day(12, 23, 4)))
    }

    @Test fun anUnreadableStoredFoodIsNothing() {
        assertNull(DayWidgets.parseFood("not json", "2026-12-22"))
        assertNull(DayWidgets.parseFood("""{"eaten":1}""", "2026-12-22"))
    }
}
