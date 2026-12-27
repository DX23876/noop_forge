package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StrapReadingWordsTest {
    @Test fun readsTheCoresAnswer() {
        val good = StrapReadingWords.parse("""{"signal":"good","title":"Connected, good reading"}""")!!
        assertTrue(good.good); assertTrue(good.linked); assertNull(good.detail)
        val off = StrapReadingWords.parse("""{"signal":"notConnected","title":"Not connected","detail":"Keep it near."}""")!!
        assertFalse(off.good); assertFalse(off.linked); assertEquals("Keep it near.", off.detail)
        assertNull(StrapReadingWords.parse(null)); assertNull(StrapReadingWords.parse("null"))
    }
}
