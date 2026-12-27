package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** "Early signs of illness" starts off, as on the iPhone; an install that ran with it on by default keeps it. */
class IllnessWatchDefaultTest {
    @Test fun aFreshInstallStartsOff() =
        assertEquals(false, NoopPrefs.illnessWatchStartingValue(hasChoice = false, hasAcceptedTerms = false))

    @Test fun anInstallThatRanWithItKeepsIt() =
        assertEquals(true, NoopPrefs.illnessWatchStartingValue(hasChoice = false, hasAcceptedTerms = true))

    @Test fun aStoredChoiceIsNeverTouched() {
        assertNull(NoopPrefs.illnessWatchStartingValue(hasChoice = true, hasAcceptedTerms = true))
        assertNull(NoopPrefs.illnessWatchStartingValue(hasChoice = true, hasAcceptedTerms = false))
    }
}
