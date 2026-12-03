package com.noop.ui.forge

import java.util.concurrent.ConcurrentHashMap

/**
 * The last figures each Forge tab read from the core, kept for the life of the process.
 *
 * The tabs are chosen with a plain `when (tab)` in [ForgeRoot], so leaving a tab disposes its composition and
 * every `remember` with it. Coming back started from `null`: the rings read "—" and the tiles "No data yet"
 * until the reads finished, and those reads queue on the core's store behind the session's own work, which
 * took 10 s and more on a Pixel 9. A tab now opens on what it showed last and reads again behind it exactly as
 * before, so nothing is skipped and the figures still follow every sync.
 */
internal object ForgeTabCache {
    private val values = ConcurrentHashMap<String, Any>()

    @Suppress("UNCHECKED_CAST")
    fun <T : Any> get(key: String): T? = values[key] as T?

    /** Keeps [value] under [key] (a null forgets it) and hands it back, so a read can be wrapped in place. */
    fun <T : Any> put(key: String, value: T?): T? {
        if (value != null) values[key] = value else values.remove(key)
        return value
    }
}
