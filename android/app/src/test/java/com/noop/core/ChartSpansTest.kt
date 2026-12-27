package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The magnifiers of the Sleep history step through the spans by length, whichever menu a span stands in. */
class ChartSpansTest {
    private val year = CoreCharts.Span("year", "Year", 365, "year")
    private val spans = CoreCharts.Spans(
        main = listOf(CoreCharts.Span("week", "Week", 7, "week"), CoreCharts.Span("fourWeeks", "4 weeks", 28, "fourWeeks"), year),
        more = listOf(CoreCharts.Span("quarter", "3 months", 90, null), year, CoreCharts.Span("all", "All", null, null)),
        day = CoreCharts.Span("day", "Day", 1, "day"))

    @Test fun longerAndShorter() {
        assertEquals("quarter", spans.beside("fourWeeks", longer = true)?.id)
        assertEquals("week", spans.beside("fourWeeks", longer = false)?.id)
        assertEquals("all", spans.beside("year", longer = true)?.id)
    }

    @Test fun bothEndsStop() {
        assertNull(spans.beside("all", longer = true))
        assertNull(spans.beside("week", longer = false))
    }
}
