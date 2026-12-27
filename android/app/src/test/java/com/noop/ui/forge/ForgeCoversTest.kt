package com.noop.ui.forge

import com.noop.widget.WidgetPage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Test

class ForgeCoversTest {
    private fun allOpen() = ForgeCovers().apply {
        search = true; settings = true; coach = true; battery = true; strap = true
        tappedPage = "cycle"
        tapped.push(MoreRoute.Dest(MoreDest.Weight))
        logged.push(MoreRoute.Dest(MoreDest.Food))
        pickingWorkout = true; addingWorkout = true; liveWorkout = true
        widget.push(MoreRoute.Dest(MoreDest.Stress))
        widgetPage = WidgetPage.Heart
        journal = true; letter = "message"
    }

    @Test fun `closing leaves no page over the tabs`() {
        ForgeLogRequest.pending = true
        ForgeLogRequest.status = true
        val covers = allOpen()
        val none = ForgeCovers().state()
        covers.state().zip(none).forEachIndexed { i, (open, closed) -> assertNotEquals("page $i is not opened by this test", closed, open) }
        covers.close()
        assertEquals(none, covers.state())
        assertFalse(ForgeLogRequest.pending)
        assertFalse(ForgeLogRequest.status)
    }

    /** A page added to the class but not to its state would stay open; every delegated state counts. */
    @Test fun `every page is part of the kept state`() {
        val held = ForgeCovers::class.java.declaredFields.count { it.name.endsWith("\$delegate") }
        assertEquals(held, ForgeCovers().state().size)
    }

    @Test fun `what is open survives being put away`() {
        val covers = allOpen()
        assertEquals(covers.state(), ForgeCovers().apply { restore(covers.state()) }.state())
    }
}
