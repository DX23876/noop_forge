package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The answer of `strap.catchUp` as the core writes it; what it counts is tested there (`HistoryCatchUpTests`). */
class CoreCatchUpTest {
    @Test
    fun aLongerBacklogHasItsWords() {
        val step = CoreCatchUp.parse("""{"state":"s","progress":{"percent":40,"status":"40 % loaded","reached":"Loaded up to 3:10 AM",
            "detail":"Loaded up to 3:10 AM","spoken":"Syncing strap history, 40 % loaded"}}""")
        assertEquals("s", step?.state)
        assertEquals(40, step?.progress?.percent)
        assertEquals("40 % loaded · Loaded up to 3:10 AM", step?.progress?.line)
        assertEquals("Syncing · 40 % loaded", CoreCatchUp.line("Syncing", step?.progress))
    }

    @Test
    fun withoutATrustworthyFigureThereIsNone() {
        val progress = CoreCatchUp.parse("""{"state":"s","progress":{"status":"Syncing strap history","spoken":"Syncing strap history"}}""")?.progress
        assertNull(progress?.percent)
        assertNull(progress?.line)
        assertEquals("Syncing", CoreCatchUp.line("Syncing", progress))
    }

    @Test
    fun aShortSyncSaysNothing() {
        assertNull(CoreCatchUp.parse("""{"state":"s"}""")?.progress)
        assertNull(CoreCatchUp.parse("""{"error":"unknownEvent"}"""))
        assertEquals("Syncing", CoreCatchUp.line("Syncing", null))
    }
}
