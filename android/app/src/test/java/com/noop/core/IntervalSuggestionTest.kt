package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Test

class IntervalSuggestionTest {
    @Test fun confirmationKeepsTheSuggestedSportAndLeavesOtherKindsAlone() {
        assertEquals("HIIT", CoreActivity.sportToken("hiit"))
        assertEquals("Walking", CoreActivity.sportToken("walk"))
        assertEquals("Strength Training", CoreActivity.sportToken("strength"))
        assertEquals("Workout", CoreActivity.sportToken("other"))
    }
}
