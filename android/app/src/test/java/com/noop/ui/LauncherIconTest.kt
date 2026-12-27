package com.noop.ui

import android.content.pm.PackageManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Which launcher entry is the app's, and what a change switches: the new one first, never none, never two. */
class LauncherIconTest {
    private val untouched = PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
    private val on = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    private val off = PackageManager.COMPONENT_ENABLED_STATE_DISABLED
    private val fresh = LauncherIcon.aliases.keys.associateWith { untouched }
    private val default = "com.noop.IconDefault"
    private val navy = "com.noop.IconNavy"
    private val forged = "com.noop.IconForged"

    @Test fun aNewInstallHasTheDefaultIcon() = assertEquals(default, LauncherIcon.current(fresh))

    /** What the old switch between two icons left behind when Navy was chosen. */
    @Test fun navyFromTheOldSwitchStays() {
        val old = fresh + (navy to on) + (default to off)
        assertEquals(navy, LauncherIcon.current(old))
        assertTrue(LauncherIcon.changes(navy, old).isEmpty())
    }

    @Test fun theNewEntryComesBeforeTheOldOneGoes() {
        assertEquals(listOf(forged to on, default to off), LauncherIcon.changes(forged, fresh))
        assertEquals(listOf(forged to on, navy to off), LauncherIcon.changes(forged, fresh + (navy to on) + (default to off)))
    }

    @Test fun everyChoiceEndsWithExactlyOneEntry() {
        var states: Map<String, Int> = fresh
        for (alias in LauncherIcon.aliases.keys + LauncherIcon.aliases.keys.reversed()) {
            states = states + LauncherIcon.changes(alias, states)
            val enabled = states.filter { (name, state) -> state == on || (state == untouched && name == default) }.keys
            assertEquals(setOf(alias), enabled)
            assertEquals(alias, LauncherIcon.current(states))
        }
    }
}
