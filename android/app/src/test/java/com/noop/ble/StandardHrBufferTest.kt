package com.noop.ble

import com.noop.data.EventEntry
import com.noop.data.HrRow
import com.noop.data.RrRow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The last readings of a strap stay with it when another one becomes active before they are stored. */
class StandardHrBufferTest {
    private fun StandardHrBuffer.reading(ts: Long, bpm: Int = 60) =
        add(HrRow(ts, bpm), listOf(RrRow(ts, 1_000), RrRow(ts, 10)), EventEntry(ts, "contact", "{}"))

    @Test fun aSwitchLeavesTheReadingsWithTheirStrap() {
        val buffer = StandardHrBuffer()
        buffer.reading(1); buffer.reading(2)
        buffer.strapChanges("a")
        buffer.reading(3)
        val batches = buffer.take("b")
        assertEquals(listOf("a", "b"), batches.map { it.deviceId })
        assertEquals(listOf(listOf(1L, 2L), listOf(3L)), batches.map { b -> b.hr.map { it.ts } })
        assertTrue(buffer.take("b").isEmpty())
    }

    @Test fun whatWasNotStoredWaitsUnderItsOwnStrap() {
        val buffer = StandardHrBuffer()
        buffer.reading(1)
        buffer.putBack(buffer.take("a").single())
        buffer.strapChanges("a")
        assertEquals(listOf("a"), buffer.take("b").map { it.deviceId })
    }

    @Test fun noHeartBeatsLikeThat() {
        val buffer = StandardHrBuffer()
        buffer.reading(1, bpm = 0)
        val batch = buffer.take("a").single()
        assertTrue(batch.hr.isEmpty())
        assertEquals(listOf(1_000), batch.rr.map { it.rrMs })
        assertEquals(1, batch.contact.size)
    }

    @Test fun anEntryThatBecameAnotherTakesItsReadingsAlong() {
        assertEquals("a", StandardHrBuffer.owner("a", "b", setOf("a", "b")))
        assertEquals("b", StandardHrBuffer.owner("a", "b", setOf("b")))
        assertEquals("a", StandardHrBuffer.owner("a", "b", null))
    }
}
