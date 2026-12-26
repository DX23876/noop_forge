package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Test

class ForgePermissionsTest {
    @Test fun `a part of what is imported is not called allowed`() {
        val wanted = setOf("steps", "sleep", "weight")
        assertEquals("notAllowed", healthState(wanted, emptySet()))
        assertEquals("partly", healthState(wanted, setOf("steps")))
        assertEquals("partly", healthState(wanted, setOf("writeSteps")))
        assertEquals("allowed", healthState(wanted, wanted + "writeSteps"))
    }
}
