package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The clock of a guided session lost its last digit: "33:34" was drawn as "33:3", because its size went by its length and not its width. */
class FittedFigureTest {

    @Test fun aFigureWithRoomKeepsItsSize() {
        assertEquals(1f, fittedScale(needed = 180f, room = 200f), 0f)
        assertEquals(1f, fittedScale(needed = 200f, room = 200f), 0f)
    }

    @Test fun aWiderOneShrinksUntilItFits() {
        for (needed in listOf(201f, 237f, 400f, 900f)) {
            val scale = fittedScale(needed, room = 200f)
            assertTrue("$needed", needed * scale <= 200f)
            assertTrue("$needed", needed * scale > 190f)
        }
    }
}
