package com.noop.polar

/** Do a strap's beat intervals fit the heart rate it sends with them? For straps whose packets carry no skin contact
 *  flag. Diagnostic only. Android's copy of PolarProtocol's `BeatPlausibility.swift`, like [PolarModel]. */
class BeatPlausibility {
    private val short = ArrayDeque<Int>()
    private var reported = false

    /** The line to log when enough beats do not fit, once until a whole window fits again. */
    fun packet(bpm: Int, rrMs: List<Int>): String? {
        short.addLast(rrMs.count { tooShort(it, bpm) })
        if (short.size > WINDOW) short.removeFirst()
        val n = short.sum()
        if (n == 0) reported = false
        if (n < BEATS_NEEDED || reported) return null
        reported = true
        return "$n beats in the last ${short.size} packets are far shorter than the heart rate sent with them " +
            "($bpm bpm). No skin contact flag from this strap: it may be loose or off the body, or these are early beats"
    }

    companion object {
        /** Packets looked back over, about half a minute. */
        const val WINDOW = 30
        private const val BEATS_NEEDED = 3

        /** Under 60 % of the interval the heart rate stands for. */
        fun tooShort(rrMs: Int, bpm: Int): Boolean = bpm > 0 && rrMs * bpm < 36_000
    }
}
