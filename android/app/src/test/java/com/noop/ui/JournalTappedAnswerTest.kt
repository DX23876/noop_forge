package com.noop.ui

import com.noop.core.CoreJournal
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test

/** A tap on the journal shows before the store has it (issue 196; core twin `JournalTappedAnswerTests`). */
class JournalTappedAnswerTest {
    private fun row(id: String, state: String = "open", answer: Boolean? = null, scale: Int? = null) =
        CoreJournal.Row(id, state, answer, null, null, null, null, scale, 0, null, emptyList(), false)

    private val page = CoreJournal.Page("2026-12-28", true, listOf(row("mood")),
        listOf(CoreJournal.Group("food", "Food", listOf(row("protein"), row("fat", "answered", true)))),
        listOf(row("sauna")), 1, 4, emptyList())

    @Test fun aYesIsOnThePageAndCounted() {
        val shown = page.showing(mapOf("protein" to CoreJournal.TappedAnswer(true, amount = 30.0, unit = "g")))
        val protein = shown.groups[0].rows[0]
        assertEquals("answered", protein.state)
        assertEquals(true, protein.answer)
        assertEquals(30.0, protein.amount!!, 0.0)
        assertEquals(2, shown.answered)
        assertEquals("the others stay as they are", page.groups[0].rows[1], shown.groups[0].rows[1])
    }

    @Test fun anAnswerTakenBackIsOpen() {
        val shown = page.showing(mapOf("fat" to CoreJournal.TappedAnswer()))
        assertEquals("open", shown.groups[0].rows[1].state)
        assertNull(shown.groups[0].rows[1].answer)
        assertEquals(0, shown.answered)
    }

    @Test fun aStepOfAScaleIsNeitherYesNorNo() {
        val mood = page.showing(mapOf("mood" to CoreJournal.TappedAnswer(true, scale = 4))).dayCheck[0]
        assertEquals("answered", mood.state)
        assertEquals(4, mood.scale)
        assertNull(mood.answer)
    }

    @Test fun nothingTappedLeavesThePageAlone() = assertSame(page, page.showing(emptyMap()))
}
