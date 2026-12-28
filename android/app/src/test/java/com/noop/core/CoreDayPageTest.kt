package com.noop.core

import com.noop.ui.forge.DayTrailLine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The day page's wire (`day.page`) and the pieces its line is drawn in. */
class CoreDayPageTest {
    private val json = """
        {"from":0,"to":1500,"now":900,"step":300,"levels":[1,3,null,null,null],"states":["awake","awake","silent","ahead","ahead"],
         "rows":[{"id":"item-a","kind":"item","entry":"a","from":0,"to":600,"ahead":false,"minHeight":44},
                 {"id":"now","kind":"now","from":900,"to":900,"ahead":false,"minHeight":36},
                 {"id":"free-900","kind":"free","from":900,"to":1500,"ahead":true,"minHeight":40}],
         "entries":[{"id":"a","kind":"workout","start":0,"end":600,"title":"Run","value":"54","refs":["0|Running"],"ahead":false,"sport":"Running"},
                    {"id":"b","kind":"bedtime","start":1200,"title":"Bedtime","refs":[],"ahead":true}],
         "around":{"a":{"before":60,"during":140}}}
    """.trimIndent()

    @Test fun readsTheLineTheRowsAndTheEntries() {
        val page = CoreDayPage.parse(json)!!
        assertEquals(listOf("item", "now", "free"), page.rows.map { it.kind })
        assertNull("now belongs to no entry", page.rows[1].entry)
        assertEquals(600L, page.entries[0].end)
        assertNull(page.entries[1].end)
        assertEquals(CoreDayPage.Around(60, 140, null), page.around["a"])
        assertEquals("halfway between two measured points", 2.0, page.level(150)!!, 0.001)
        assertNull("no pulse where none was measured", page.level(700))
        assertEquals(CoreDayPage.State.AHEAD, page.state(1_000))
    }

    @Test fun theLineChangesWhereNothingWasMeasuredAndLeavesNoGap() {
        val page = CoreDayPage.parse(json)!!
        val runs = DayTrailLine.runs(page, listOf(DayTrailLine.Segment(0, 600, 0f, 100f), DayTrailLine.Segment(600, 900, 100f, 140f),
                                                  DayTrailLine.Segment(900, 1500, 140f, 200f)), finest = 3f)
        assertEquals(listOf(CoreDayPage.State.AWAKE, CoreDayPage.State.SILENT, CoreDayPage.State.AHEAD), runs.map { it.first().state })
        runs.zipWithNext { a, b -> assertEquals(a.last().y, b.first().y, 0.001f) }
        assertEquals(0f, runs.first().first().y, 0f)
        assertEquals(200f, runs.last().last().y, 0f)
    }

    @Test fun aHighPulseIsWiderThanACalmOne() {
        val trail = com.noop.ui.forge.ThemeTrail.STANDARD
        assertTrue(DayTrailLine.width(5.0, trail) > DayTrailLine.width(1.0, trail))
        assertEquals(trail.width, DayTrailLine.width(9.0, trail), 0.001f)
    }

    @Test fun aBrokenReplyIsNoPage() = assertNull(CoreDayPage.parse("{}"))
}
