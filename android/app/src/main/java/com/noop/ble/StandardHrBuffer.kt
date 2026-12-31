package com.noop.ble

import com.noop.data.EventEntry
import com.noop.data.HrRow
import com.noop.data.RrRow

/**
 * The standard heart-rate readings waiting to be stored, each under the strap that measured it. The id is taken when a
 * reading leaves the buffer or when another strap becomes the active one, never when it is written: by then the active id
 * may already be the new strap's (iOS `Collector.strapChanges`). Not thread safe; the client holds its lock around every call.
 */
internal class StandardHrBuffer {
    class Batch(val deviceId: String, val hr: List<HrRow>, val rr: List<RrRow>, val contact: List<EventEntry>)

    private val hr = ArrayList<HrRow>()
    private val rr = ArrayList<RrRow>()
    private val contact = ArrayList<EventEntry>()
    private val leftBehind = ArrayList<Batch>()

    val isDue: Boolean get() = standardHrBufferReachedFlushThreshold(hr.size, rr.size, contact.size)

    /** One reading; a rate or an interval no heart has is left out. */
    fun add(bpm: HrRow, intervals: List<RrRow>, touch: EventEntry) {
        if (bpm.bpm in 30..220) hr.add(bpm)
        intervals.filterTo(rr) { it.rrMs in 250..3000 }
        contact.add(touch)
    }

    /** Another strap becomes the active one: what is held belongs to [deviceId], the one before. */
    fun strapChanges(deviceId: String) { cut(deviceId)?.let(leftBehind::add) }

    /** Everything held, oldest first. [deviceId] is the active strap now. */
    fun take(deviceId: String): List<Batch> {
        val all = leftBehind + listOfNotNull(cut(deviceId))
        leftBehind.clear()
        return all
    }

    /** What could not be stored waits for the next time, still under its own strap. */
    fun putBack(batch: Batch) { leftBehind.add(batch) }

    private fun cut(deviceId: String): Batch? {
        if (hr.isEmpty() && rr.isEmpty() && contact.isEmpty()) return null
        return Batch(deviceId, ArrayList(hr), ArrayList(rr), ArrayList(contact)).also { hr.clear(); rr.clear(); contact.clear() }
    }

    companion object {
        /** Under which id a batch is stored: its own, or the active one's where its entry is gone because it became that one. */
        fun owner(of: String, active: String, registered: Set<String>?): String =
            if (of == active || registered == null || of in registered) of else active
    }
}
