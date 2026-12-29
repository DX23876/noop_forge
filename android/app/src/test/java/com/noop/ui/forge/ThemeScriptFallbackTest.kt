package com.noop.ui.forge

import org.junit.Assert.assertEquals
import org.junit.Test

/** A theme's per-script font fallback, the rule iOS's `ThemeFonts.choice` resolves (ThemeFontsTests there). */
class ThemeScriptFallbackTest {
    private val lumen = ThemeCatalog.lumen
    private val d = ThemeCatalog.defaultFonts

    @Test fun russianDrawsLumensRolesInOnest() {
        assertEquals(mapOf("cyrillic" to "Onest"), lumen.scriptFallbacks)
        for ((role, default) in listOf(lumen.fonts.body to d.body, lumen.fonts.title to d.title,
                                       lumen.fonts.figure to d.figure, lumen.fonts.editorial to d.editorial)) {
            val drawn = themeFontChoice(lumen, role, default, "ru")
            assertEquals("Onest", drawn.family)
            // Onest is variable from 100 to 900: the role keeps its weight.
            assertEquals(role.weight, drawn.weight)
        }
        assertEquals("Onest", themeFontChoice(lumen, lumen.fonts.body, d.body, "ru-RU").family)
    }

    @Test fun aLatinLanguageKeepsTheThemesFamily() {
        assertEquals(ThemeFontChoice("Instrument Sans", ThemeFontWeight.REGULAR),
                     themeFontChoice(lumen, lumen.fonts.body, d.body, "de"))
        assertEquals("Outfit", themeFontChoice(lumen, lumen.fonts.figure, d.figure, "pl").family)
    }

    @Test fun aThemeWithoutFallbacksIsUnchanged() {
        val bare = lumen.copy(scriptFallbacks = emptyMap())
        assertEquals("Instrument Sans", themeFontChoice(bare, bare.fonts.body, d.body, "ru").family)
        for (t in ThemeCatalog.all.filter { it.id !in listOf("lumen", "anvil", "tarn", "oldtown") }) {
            assertEquals(emptyMap<String, String>(), t.scriptFallbacks)
            assertEquals(t.fonts.body.family, themeFontChoice(t, t.fonts.body, d.body, "ru").family)
        }
    }

    @Test fun anUnknownLanguageIsSafe() {
        for (code in listOf("", "xx", "zz-ZZ", "-")) {
            assertEquals("Instrument Sans", themeFontChoice(lumen, lumen.fonts.body, d.body, code).family)
        }
    }

    @Test fun aFallbackWeightIsClampedToTheFamilysRange() {
        val serif = ThemeFontCatalog.byFamily("Instrument Serif")!!
        assertEquals(ThemeFontWeight.REGULAR, serif.nearestWeight(ThemeFontWeight.BLACK))
        val onest = ThemeFontCatalog.byFamily("Onest")!!
        assertEquals(ThemeFontWeight.THIN, onest.nearestWeight(ThemeFontWeight.THIN))
    }

    @Test fun theScriptsAnAppLanguageNeedsMatchIos() {
        assertEquals(setOf("latin"), ThemeFontScripts.required("de"))
        assertEquals(setOf("latin", "latin-ext"), ThemeFontScripts.required("pl"))
        assertEquals(setOf("latin", "cyrillic"), ThemeFontScripts.required("ru-RU"))
        assertEquals(setOf("latin"), ThemeFontScripts.required("pt_BR"))
    }
}
