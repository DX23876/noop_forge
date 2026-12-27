package com.noop.analytics

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * An imported day never goes below nothing. Taking back or correcting a single drink is the core's
 * (`CoreUserInputsTests.testSingleDrinksMoveTheDayByTheirDifference`).
 */
class HydrationRemoveTest {
    @Test fun clampedTotalFloorsAtZero() {
        assertEquals(0.0, HydrationStore.clampedTotal(-50.0), 0.0)
        assertEquals(0.0, HydrationStore.clampedTotal(0.0), 0.0)
        assertEquals(1200.0, HydrationStore.clampedTotal(1200.0), 0.0)
    }
}
