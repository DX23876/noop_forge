package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The running plan split into its current phase and what is still to come, as the core keeps it. */
class UpcomingPhasesTest {
    private fun plan(index: Int) =
        """{"index":$index,"phases":[{"id":"A","kind":"warmup","seconds":60},{"id":"B","kind":"work","meters":400},{"id":"C","kind":"cooldown","seconds":60}]}"""

    @Test fun `only the phases after the running one can be edited`() {
        val (id, next) = upcomingPhases(plan(0))!!
        assertEquals("A", id)
        assertEquals(listOf("B", "C"), next.map { it.getString("id") })
        assertEquals(emptyList<String>(), upcomingPhases(plan(2))!!.second.map { it.getString("id") })
    }

    @Test fun `a complete or missing plan has none`() {
        assertNull(upcomingPhases(plan(3)))
        assertNull(upcomingPhases(null))
        assertNull(upcomingPhases("broken"))
    }
}
