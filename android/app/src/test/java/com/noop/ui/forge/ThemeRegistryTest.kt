package com.noop.ui.forge

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Themes registered at runtime and the id-based profile (iOS `ThemeRegistryTests`): a registered theme is a profile,
 * a bundled id cannot be taken over, an unknown id falls back to Colorful, and what the code once did by theme name
 * comes from the theme's data.
 */
class ThemeRegistryTest {
    private val harbour = ThemeCatalog.colorful.copy(
        id = "harbour", name = "Harbour",
        radii = ThemeCatalog.colorful.radii.copy(card = 20f, tile = 15f),
        scene = ThemeScene(daySky = true), tabBar = ThemeTabBar(tint = ThemeTabTint.AREAS),
    )

    @After fun tearDown() {
        for (theme in ThemeRegistry.all) if (!ThemeRegistry.isBundled(theme.id)) ThemeRegistry.unregister(theme.id)
    }

    @Test fun aRegisteredThemeIsAProfile() {
        assertTrue(ThemeRegistry.register(harbour))
        assertEquals(ThemeCatalog.all.map { it.id } + "harbour", ThemeRegistry.all.map { it.id })
        val profile = ForgeColorProfile.resolve("harbour")
        assertEquals("harbour", profile.raw)
        assertTrue(profile in ForgeColorProfile.entries)
        assertEquals(20f, profile.theme.radii.card)
        assertEquals(ThemeDefaults.RADIUS_SHEET, profile.theme.radii.sheet)
        assertTrue(profile.theme.daySky)
        assertEquals(ThemeTabTint.AREAS, profile.theme.resolvedTabBar.tint)
        assertTrue(ThemeRegistry.unregister("harbour"))
        assertEquals(ForgeColorProfile.Colorful, ForgeColorProfile.resolve("harbour"))
    }

    @Test fun aBundledIdCannotBeTakenOver() {
        assertFalse(ThemeRegistry.register(harbour.copy(id = "colorful")))
        assertFalse(ThemeRegistry.register(harbour.copy(id = "Bad Id")))
        assertFalse(ThemeRegistry.unregister("anvil"))
        assertEquals(ThemeCatalog.colorful, ThemeRegistry.byId("colorful"))
    }

    @Test fun anUnknownIdFallsBack() {
        assertEquals(ForgeColorProfile.Colorful, ForgeColorProfile.resolve("never-registered"))
        assertEquals(ForgeColorProfile.Colorful, ForgeColorProfile.resolve(null))
        assertNull(ThemeRegistry.byId("never-registered"))
    }

    @Test fun theOlderBehaviourComesFromTheThemesData() {
        for (theme in ThemeCatalog.all) {
            assertEquals(theme.id, theme.id == "colorful", theme.daySky)
            assertEquals(theme.id, false, theme.drawsAtmosphere)
            if (theme.id != "anvil") assertEquals(theme.id, theme.id == "colorful", theme.resolvedTabBar.tint == ThemeTabTint.AREAS)
            assertEquals(theme.id, theme.id == "colorful", theme.followsWearerAccent)
        }
        assertEquals(setOf("latin", "cyrillic"), ThemeFontScripts.required("uk"))
    }
}
