package com.noop.ui.forge

import com.noop.ui.StrandTone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StrapReadingWordsTest {
    @Test fun readsTheCoresAnswer() {
        val good = StrapReadingWords.parse("""{"signal":"good","title":"Connected, good reading"}""")!!
        assertTrue(good.good); assertNull(good.detail)
        val off = StrapReadingWords.parse("""{"signal":"notConnected","title":"Not connected","detail":"Keep it near."}""")!!
        assertFalse(off.good); assertEquals("Keep it near.", off.detail)
        assertNull(StrapReadingWords.parse(null)); assertNull(StrapReadingWords.parse("null"))
    }

    /** The link's own words, and no state of a strap that is merely away or half paired is drawn as a fault. */
    @Test fun readsTheLinkAndNeverPaintsItRed() {
        val away = StrapLinkWords.parse("""{"link":"notConnected","title":"Not connected","detail":"Put it nearby."}""")!!
        assertEquals("Not connected", away.title); assertEquals("Put it nearby.", away.detail)
        assertEquals(StrandTone.Neutral, away.tone)
        fun tone(link: String) = StrapLinkWords(link, "", "").tone
        assertEquals(StrandTone.Positive, tone("connected"))
        // A pulse over the open profile is not a full pairing (#69, #1635).
        assertEquals(StrandTone.Warning, tone("partlyPaired")); assertEquals(StrandTone.Warning, tone("connecting"))
        assertEquals(StrandTone.Neutral, tone("searching"))
        assertNull(StrapLinkWords.parse(null)); assertNull(StrapLinkWords.parse("null"))
    }
}
