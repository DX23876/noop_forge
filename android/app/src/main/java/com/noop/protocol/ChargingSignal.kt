package com.noop.protocol

/**
 * Whether the strap is on its charger, read from the events it sends.
 *
 * While history is being copied every event travels with it, the one the strap sent a second ago and the one from last
 * week alike. All of them used to be kept away from the live display, so a strap put on the charger during a long copy
 * showed no sign of it, and after each reconnect the state stayed unknown until the next battery event, about eight
 * minutes later. An event that comes with history now counts when it is recent and not older than the last one used.
 * Twin of the Swift `ChargingSignal` in WhoopProtocol, with the same test cases.
 */
class ChargingSignal {
    private var lastEventAt: Long? = null

    /**
     * The state to show after this event, or null to leave the display as it is. [eventAt] is the event's own time on
     * the strap's clock, [withHistory] says that it arrived while history was being copied, so it may be old, and
     * [strapNow] is the strap's clock now, on the same scale as [eventAt].
     */
    @Synchronized
    fun read(event: String, chargerFlag: Int?, eventAt: Long?, withHistory: Boolean, strapNow: Long): Boolean? {
        val state = stated(event, chargerFlag) ?: return null
        if (withHistory) {
            if (eventAt == null || kotlin.math.abs(strapNow - eventAt) > RECENT_SECONDS) return null
            if (eventAt < (lastEventAt ?: eventAt)) return null
        }
        if (eventAt != null) lastEventAt = eventAt
        return state
    }

    /** Another link, possibly another strap: event times start over. */
    @Synchronized
    fun reset() { lastEventAt = null }

    companion object {
        /** A little more than the distance between two battery events, so the latest one of a copy always counts. */
        const val RECENT_SECONDS = 10 * 60L

        /** The state one event states, or null when it says nothing about charging. [event] is "NAME(number)". */
        fun stated(event: String, chargerFlag: Int?): Boolean? = when {
            event.startsWith("BATTERY_LEVEL(") || event.startsWith("STRAP_CONDITION_REPORT(") -> chargerFlag?.let { it != 0 }
            event.startsWith("CHARGING_ON(") || event.startsWith("BATTERY_PACK_CONNECTED(") -> true
            event.startsWith("CHARGING_OFF(") || event.startsWith("BATTERY_PACK_REMOVED(") -> false
            else -> null
        }
    }
}
