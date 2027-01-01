package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

/** The editor's draft: the switch for the rings' own colours, and the colour code field. */
class ThemeDraftTest {
    private val draft = ThemeDraft.of(ThemeCatalog.all.first { it.id == "forge-heat" }, prefersDark = true)

    @Test fun ringColoursComeBackWhenTheirSwitchGoesOffAndOn() {
        val picked = draft.withOwnRings(true).copy(ringCharge = "#00AA55", ringEffort = "#3366FF", ringRest = "#AA33CC")
        val off = picked.withOwnRings(false)
        assertFalse(off.ringsAreOwn)
        assertNull(off.ringCharge)
        assertEquals(picked, off.withOwnRings(true))
        // The score's colour may change meanwhile; the rings' own stay what they were.
        assertEquals("#3366FF", off.copy(effort = "#FFFFFF").withOwnRings(true).ringEffort)
    }

    @Test fun aSwitchGoingOnAndOffAgainChangesNothing() {
        assertEquals(draft, draft.withOwnRings(true).withOwnRings(false))
        assertEquals(draft, draft.withOwnRings(false))
    }

    @Test fun resetTakesTheKeptColoursToo() {
        val off = draft.withOwnRings(true).copy(ringEffort = "#3366FF").withOwnRings(false)
        assertEquals(draft, off.withColours(draft))
    }

    @Test fun keptRingColoursAreReadFromTheThemeForTheirAppearance() {
        fun both(light: Long, dark: Long) = ForgeColor(light, dark)
        val theme = ThemeCatalog.all.first { it.id == "forge-heat" }.let { t ->
            t.copy(ring = t.ring.copy(own = false, kept = ThemeKeptRings(both(0xFF111111, 0xFF222222), both(0xFF333333, 0xFF444444),
                                                                        both(0xFF555555, 0xFF666666))))
        }
        assertEquals(listOf("#222222", "#444444", "#666666"), ThemeDraft.of(theme, prefersDark = true).keptRings)
        assertEquals(listOf("#111111", "#333333", "#555555"), ThemeDraft.of(theme, prefersDark = false).keptRings)
    }

    @Test fun aColourCodeIsReadHoweverItIsTyped() {
        assertEquals("FF8800", colourCodeDigits("#ff8800"))
        assertEquals("FF8800", colourCodeDigits(" FF 88 00 12"))
        assertEquals("F80", colourCodeDigits("f8g0"))
    }
}
