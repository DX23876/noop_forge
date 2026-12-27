package com.noop.alarm

import android.content.SharedPreferences
import com.noop.analytics.RestTraitLookup
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.lang.reflect.Proxy

/** The bedtime counts back from the need the Sleep tab states (iOS `WindDownSleepNeedTests`). */
class WindDownSleepNeedTest {
    private fun traits(vararg need: Pair<String, Double>) = RestTraitLookup(mapOf(*need), emptyMap())

    /** The three calls the need uses, over a map; the project has no Robolectric. */
    private fun prefs(): SharedPreferences {
        val values = HashMap<String, Any?>()
        lateinit var editor: SharedPreferences.Editor
        editor = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SharedPreferences.Editor::class.java)) { _, method, args ->
            when (method.name) {
                "putInt" -> { values[args[0] as String] = args[1]; editor }
                "apply" -> null
                else -> error(method.name)
            }
        } as SharedPreferences.Editor
        return Proxy.newProxyInstance(javaClass.classLoader, arrayOf(SharedPreferences::class.java)) { _, method, args ->
            when (method.name) {
                "getInt" -> values[args[0] as String] ?: args[1]
                "contains" -> values.containsKey(args[0] as String)
                "edit" -> editor
                else -> error(method.name)
            }
        } as SharedPreferences
    }

    @Test fun theNeedRoundsAndStaysInsideWhatTheStoreAccepts() {
        assertEquals(listOf(517, 300, 660, 480),
                     listOf(517.25, 120.0, 900.0, Double.NaN).map { WindDownStore.needMinutes(it) })
    }

    @Test fun theNewestNightsNeedIsAdoptedOnceItIsStored() {
        val store = WindDownStore(prefs())
        assertFalse("Nothing stored yet: the starting value stays a starting value.", store.adoptSleepNeed(RestTraitLookup.EMPTY, "2026-12-27"))
        assertFalse(store.hasLearnedSleepNeed)
        assertTrue(store.adoptSleepNeed(traits("2026-12-20" to 480.0, "2026-12-26" to 517.25), "2026-12-27"))
        assertTrue(store.hasLearnedSleepNeed)
        assertEquals(517, store.sleepNeedMinutes)
        assertFalse("Same need to the minute: nothing moved.", store.adoptSleepNeed(traits("2026-12-27" to 517.4), "2026-12-27"))
        assertTrue(store.adoptSleepNeed(traits("2026-12-27" to 480.0), "2026-12-27"))
        assertEquals(480, store.sleepNeedMinutes)
    }
}
