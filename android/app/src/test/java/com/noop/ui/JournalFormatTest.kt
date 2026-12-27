package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

/** A whole amount carries no decimal, also when what was logged sits a hair beside it (photo round 2026-12-27). */
class JournalFormatTest {
    @Test fun anAmountShowsADecimalOnlyWhenThereIsOne() {
        val before = Locale.getDefault()
        Locale.setDefault(Locale.ENGLISH)
        try {
            assertEquals(listOf("3", "27", "129.4", "0", "3"),
                         listOf(3.0, 26.98, 129.44, 0.04, 2.96).map(JournalFormat::number))
            assertEquals("27 g", JournalFormat.amount(27.02, "g"))
            assertEquals("81 min", JournalFormat.amount(80.6, "min"))
        } finally {
            Locale.setDefault(before)
        }
    }
}
