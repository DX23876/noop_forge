package com.noop.ble

import org.junit.Assert.assertEquals
import org.junit.Test

/** Proximity ordering + dedup of the standard-HR discovery list (`StandardHrSource.upsertByProximity`):
 *  strongest RSSI first, same address updates in place. Pure — no android.bluetooth. Twin of the Swift
 *  `StandardHRProximityTests`. */
class StandardHrProximityTest {

    private fun strap(addr: String, rssi: Int) = StandardHrSource.DiscoveredStrap(addr, "s-$addr", rssi)

    @Test fun sortsByProximityStrongestFirst() {
        var list = StandardHrSource.upsertByProximity(emptyList(), strap("A", -80))
        list = StandardHrSource.upsertByProximity(list, strap("B", -50))
        list = StandardHrSource.upsertByProximity(list, strap("C", -65))
        assertEquals(listOf("B", "C", "A"), list.map { it.address })   // -50 > -65 > -80 → closest first
    }

    @Test fun sameAddressUpdatesInPlaceWithNewestRssiAndReorders() {
        var list = StandardHrSource.upsertByProximity(emptyList(), strap("A", -80))
        list = StandardHrSource.upsertByProximity(list, strap("B", -60))
        list = StandardHrSource.upsertByProximity(list, strap("A", -40))   // A re-seen, now closer
        assertEquals(2, list.size)                                         // updated in place, no duplicate
        assertEquals(listOf("A", "B"), list.map { it.address })            // A jumps ahead of B
        assertEquals(-40, list.first { it.address == "A" }.rssi)           // newest RSSI kept
    }

    /** A strap that dropped is asked for again after a second, later ones further apart, never more than a minute. */
    @Test
    fun aDroppedStrapIsAskedForAgainFurtherAndFurtherApart() {
        assertEquals(listOf(1_000L, 2_000L, 4_000L, 8_000L, 16_000L, 32_000L, 60_000L, 60_000L), (0..7).map(StandardHrSource::reconnectDelayMs))
        assertEquals(60_000L, StandardHrSource.reconnectDelayMs(500))
    }
}
