package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The rows for goals that need a look follow the goals: posted once, kept as they are, gone when the state ends. */
class UpdateAlertsTest {
    private fun row(id: String, key: String?, read: Boolean = false) =
        UpdateItem(id = id, kind = UpdateKind.STRAP_ALERT, title = "t", message = "m", read = read, alertKey = key)

    @Test
    fun aStateGetsOneRowAndLeavesWithIt() {
        val items = listOf(row("a", "goal-monitoring:1:atRisk", read = true), row("b", "goal-monitoring:2:atRisk"),
                           row("c", "other:1"), row("d", null))
        val (gone, fresh) = UpdateStore.alertChanges(items, "goal-monitoring:",
            listOf(Triple("goal-monitoring:1:atRisk", "One", "x"), Triple("goal-monitoring:2:decisionNeeded", "Two", "y")))
        assertEquals(setOf("b"), gone)
        assertEquals(listOf("goal-monitoring:2:decisionNeeded"), fresh.map { it.alertKey })
        assertEquals("Two", fresh.single().title)
    }

    @Test
    fun nothingChangesWhileTheStateStays() {
        val items = listOf(row("a", "goal-monitoring:1:atRisk"))
        val (gone, fresh) = UpdateStore.alertChanges(items, "goal-monitoring:", listOf(Triple("goal-monitoring:1:atRisk", "One", "x")))
        assertTrue(gone.isEmpty() && fresh.isEmpty())
    }
}
