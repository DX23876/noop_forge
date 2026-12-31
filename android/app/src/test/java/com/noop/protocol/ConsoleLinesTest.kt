package com.noop.protocol

import org.junit.Assert.assertEquals
import org.junit.Test

class ConsoleLinesTest {
    @Test
    fun anAddressCutInTwoComesOutInOneLine() {
        val lines = ConsoleLines()
        assertEquals(listOf(" 42, 1: BLE Conn: Connected to conn id 1"),
            lines.add(" 42, 1: BLE Conn: Connected to conn id 1\n 42, 1: Address          = AA:BB"))
        assertEquals(listOf(" 42, 1: Address          = AA:BB:CC:DD:EE:FF"), lines.add(":CC:DD:EE:FF\n 42, 2: DM"))
        assertEquals(listOf(" 42, 2: DM_PHY"), lines.add("_PHY\r\n\n"))
    }

    @Test
    fun aLineWithoutEndIsCut() {
        val lines = ConsoleLines()
        assertEquals(emptyList<String>(), lines.add("a".repeat(200)))
        assertEquals(listOf("a".repeat(300)), lines.add("a".repeat(200)))
        assertEquals(listOf("b"), lines.add("b\n"))
    }
}
