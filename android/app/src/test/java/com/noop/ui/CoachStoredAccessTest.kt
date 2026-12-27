package com.noop.ui

import org.junit.Assert.assertEquals
import org.junit.Test

/** A stored key or sign-in can be removed while the coach is off (twin of the core's `CoachStoredAccessTests`). */
class CoachStoredAccessTest {
    @Test
    fun aStoredKeyCanBeRemovedWhileTheCoachIsOff() {
        assertEquals(listOf(CoachStoredAccess.ForgetKey), removableAccess(false, hasPastedKey = true, hasChatGpt = false))
        assertEquals(listOf(CoachStoredAccess.SignOut), removableAccess(false, hasPastedKey = false, hasChatGpt = true))
        assertEquals(CoachStoredAccess.entries.toList(), removableAccess(false, hasPastedKey = true, hasChatGpt = true))
    }

    @Test
    fun nothingExtraWithoutAKeyOrWhileTheCoachIsOn() {
        assertEquals(emptyList<CoachStoredAccess>(), removableAccess(false, hasPastedKey = false, hasChatGpt = false))
        assertEquals(emptyList<CoachStoredAccess>(), removableAccess(true, hasPastedKey = true, hasChatGpt = true))
    }
}
