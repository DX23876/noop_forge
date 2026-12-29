package com.noop.notif

import com.noop.core.CoreDayPlan
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DayPlanReminderTest {
    private fun plan(id: String, remindAt: Long?) = CoreDayPlan.parse(JSONObject()
        .put("planId", id).put("title", id).put("day", "2026-12-29").put("minute", 600).put("at", 1_000).put("repeats", false).put("done", false).putOpt("remindAt", remindAt))

    @Test
    fun whatIsDueIsSaidAndTheRestStaysAhead() {
        val (due, ahead) = DayPlanReminder.split(listOf(plan("a", 900), plan("b", 1_000), plan("c", 1_001)), now = 1_000)
        assertEquals(listOf("a", "b"), due.map { it.planId })
        assertEquals(listOf("c"), ahead.map { it.planId })
    }

    @Test
    fun aPlanReadsWithoutLengthAndReminder() {
        val read = plan("a", null)
        assertNull(read.remindAt)
        assertNull(read.durationMin)
        assertEquals("a|2026-12-29", read.id)
    }
}
