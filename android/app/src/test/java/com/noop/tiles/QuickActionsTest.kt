package com.noop.tiles

import com.noop.ui.forge.ForgeSettingsSub
import com.noop.ui.forge.OFFERED_TILES
import com.noop.ui.forge.matchingSettingsEntries
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

class QuickActionsTest {
    @Test
    fun thePageOffersExactlyTheTilesOfTheManifest() {
        val manifest = listOf(File("src/main/AndroidManifest.xml"), File("app/src/main/AndroidManifest.xml")).first { it.exists() }.readText()
        val declared = Regex("""<service\b.*?</service>""", RegexOption.DOT_MATCHES_ALL).findAll(manifest)
            .map { it.value }.filter { "QS_TILE" in it }
            .map { Regex("""android:name="([^"]+TileService)"""").find(it)!!.groupValues[1] }.toSet()
        assertEquals(declared, OFFERED_TILES.map { it.service.name }.toSet())
    }

    /** The core knows the pages by these names (`QuickActionRequest.Page`). */
    @Test
    fun thePagesCarryTheCoresNames() {
        assertEquals(listOf("startWorkout", "logFood", "counter"), QuickActionPage.entries.map { it.raw })
    }

    @Test
    fun theSearchOpensThePage() {
        assertEquals(ForgeSettingsSub.QuickActions, matchingSettingsEntries("quick settings") { "" }.single().sub)
    }
}
