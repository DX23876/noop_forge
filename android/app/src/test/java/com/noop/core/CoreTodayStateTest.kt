package com.noop.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * `today.stateLine` answers in the shape `CoreTodayState.Out` encodes (NoopCoreJNI `LifeEventsCoreTests` pins the words
 * and the resolver). An ordinary day is an empty object, a broken answer no line.
 */
class CoreTodayStateTest {
    @Test fun aLineIsReadAsIs() {
        assertEquals("Welcome back.", CoreTodayState.parse("""{"line":"Welcome back."}""")?.line)
        assertEquals("Resting while you're ill. Forge keeps today light.\nRecovery · Last night · 16 Dec",
                     CoreTodayState.parse("""{"line":"Resting while you're ill. Forge keeps today light.\nRecovery · Last night · 16 Dec"}""")?.line)
    }

    @Test fun anOrdinaryDayOrABrokenAnswerHasNoLine() {
        assertNull(CoreTodayState.parse("{}")?.line)
        assertNull(CoreTodayState.parse("""{"line":null}""")?.line)
        assertNull(CoreTodayState.parse("""{"error":"noStore"}""")?.line)
        assertNull(CoreTodayState.parse("not json")?.line)
    }
}
