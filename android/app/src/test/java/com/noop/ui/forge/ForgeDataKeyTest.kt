package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

/** A page reloads when one of its own kinds changed, and stays as it is otherwise (`rememberDataKey`). */
class ForgeDataKeyTest {
    private val before = mapOf("sleep" to 4, "daily" to 9, "food" to 2)
    private val kinds = listOf("sleep", "daily")

    @Test fun anotherKindLeavesThePageAlone() =
        assertEquals(dataKey(before, 1, kinds), dataKey(before + ("food" to 3), 1, kinds))

    @Test fun itsOwnKindReloadsIt() = assertNotEquals(dataKey(before, 1, kinds), dataKey(before + ("daily" to 10), 1, kinds))

    @Test fun aChangeTheStoreCannotCountReloadsIt() = assertNotEquals(dataKey(before, 1, kinds), dataKey(before, 2, kinds))

    @Test fun aKindNotCountedYetReloadsOnItsFirstChange() =
        assertNotEquals(dataKey(before, 1, listOf("body")), dataKey(before + ("body" to 1), 1, listOf("body")))
}
