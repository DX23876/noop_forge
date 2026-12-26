package com.noop.protocol

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The same cases as the Swift `ChargingSignalTests`. */
class ChargingSignalTest {
    private val now = 1_798_300_000L

    @Test fun whatEachEventStates() {
        assertEquals(true, ChargingSignal.stated("BATTERY_LEVEL(3)", 1))
        assertEquals(false, ChargingSignal.stated("BATTERY_LEVEL(3)", 0))
        assertNull(ChargingSignal.stated("BATTERY_LEVEL(3)", null))
        assertEquals(true, ChargingSignal.stated("STRAP_CONDITION_REPORT(29)", 1))
        assertEquals(true, ChargingSignal.stated("CHARGING_ON(7)", null))
        assertEquals(false, ChargingSignal.stated("CHARGING_OFF(8)", null))
        assertEquals(true, ChargingSignal.stated("BATTERY_PACK_CONNECTED(21)", null))
        assertEquals(false, ChargingSignal.stated("BATTERY_PACK_REMOVED(22)", null))
        assertNull(ChargingSignal.stated("WRIST_ON(9)", 1))
    }

    @Test fun anEventOfThisMomentCountsWhileHistoryIsCopied() {
        assertEquals(true, ChargingSignal().read("CHARGING_ON(7)", null, now - 2, withHistory = true, strapNow = now))
    }

    @Test fun oldOrUndatedHistoryNeverMovesTheDisplay() {
        val signal = ChargingSignal()
        assertNull(signal.read("CHARGING_ON(7)", null, now - 601, withHistory = true, strapNow = now))
        assertNull(signal.read("CHARGING_ON(7)", null, null, withHistory = true, strapNow = now))
        assertNull(signal.read("BATTERY_LEVEL(3)", 1, now + 700, withHistory = true, strapNow = now))
    }

    /** The strap repeats its events with the history: a repeat from before the pack came off must not bring it back. */
    @Test fun aRepeatFromBeforeTheLastEventIsIgnored() {
        val signal = ChargingSignal()
        assertEquals(false, signal.read("CHARGING_OFF(8)", null, now, withHistory = false, strapNow = now))
        assertNull(signal.read("CHARGING_ON(7)", null, now - 15, withHistory = true, strapNow = now + 60))
        assertEquals(false, signal.read("CHARGING_OFF(8)", null, now, withHistory = true, strapNow = now + 60))
        assertEquals(true, signal.read("BATTERY_LEVEL(3)", 1, now + 30, withHistory = true, strapNow = now + 60))
    }

    /** A live event counts whatever its clock says, as before. */
    @Test fun aLiveEventNeedsNoClock() {
        val signal = ChargingSignal()
        assertEquals(true, signal.read("BATTERY_LEVEL(3)", 1, 1_000, withHistory = false, strapNow = now))
        assertEquals(false, signal.read("BATTERY_LEVEL(3)", 0, null, withHistory = false, strapNow = now))
    }
}
