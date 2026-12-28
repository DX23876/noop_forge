package com.noop.ui.forge

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.io.File
import java.lang.reflect.Modifier

/**
 * Both phones draw a theme with the same values. `Tools/gen_themes.py` writes the list of every resolved value of every
 * bundled theme, and of one theme that writes every key there is, into `ThemeFixtures/resolved`. This test builds the
 * same list from Android's types by reflection, the iPhone's `ThemeParityTests` from its own. A property added on one
 * phone only, or a default that differs, is in one list and not in the other.
 */
class ThemeParityTest {
    private val fixtures = File("../../Packages/StrandCore/Tests/ThemeFixtures")

    private fun expected(id: String): Map<String, String> =
        JSONObject(File(fixtures, "resolved/$id.json").readText()).let { o -> o.keys().asSequence().associateWith { plain(o.getString(it)) } }

    @Test fun everyBundledThemeResolvesToTheSharedValues() {
        for (theme in ThemeCatalog.all) check(theme, expected(theme.id))
    }

    @Test fun aThemeWithEveryKeyResolvesToTheSharedValues() {
        val values = expected("complete")
        assertFalse("a key the complete theme leaves out is not tested", "null" in values.values)
        check(ThemeFileCodec.decode(File(fixtures, "complete/complete.json").readText())!!, values)
    }

    private fun check(theme: Theme, expected: Map<String, String>) {
        val own = resolved(theme)
        val wrong = (own.keys + expected.keys).toSortedSet().filter { own[it] != expected[it] }
            .map { "$it: Android ${own[it] ?: "has no such value"}, shared list ${expected[it] ?: "has no such value"}" }
        assertEquals(theme.id, emptyList<String>(), wrong)
    }

    /** Every property of [Theme], the groups with a default as Android draws them. */
    private fun resolved(theme: Theme): Map<String, String> {
        val drawn: Map<String, Any?> = mapOf(
            "scene" to theme.resolvedScene, "chrome" to theme.resolvedChrome, "tabBar" to theme.resolvedTabBar,
            "controls" to (theme.controls ?: ThemeControls.STANDARD), "sectionLabel" to (theme.sectionLabel ?: ThemeSectionLabel.STANDARD),
            "typography" to (theme.typography ?: ThemeTypography.STANDARD), "charts" to (theme.charts ?: ThemeCharts.STANDARD),
            "sleepStages" to (theme.sleepStages ?: ThemeSleepStages.STANDARD), "rating" to (theme.rating ?: ThemeDefaults.RATING),
            "header" to (theme.header ?: ThemeHeader.STANDARD), "night" to (theme.night ?: ThemeNight.STANDARD),
            "burn" to (theme.burn ?: ThemeBurn.STANDARD), "age" to (theme.age ?: ThemeAge.STANDARD),
            "intake" to (theme.intake ?: ThemeIntake.STANDARD),
            "pulse" to (theme.pulse ?: ThemePulse.STANDARD), "trail" to (theme.trail ?: ThemeTrail.STANDARD),
            "background" to (theme.background ?: ThemeDefaults.BACKGROUND),
        )
        val out = mutableMapOf<String, String>()
        for ((name, value) in properties(theme)) {
            // Worked out from the colours, not a value of the theme: Android keeps its own data colours beside the defaults.
            if (name == "dataColorsAreDefault") continue
            flatten(if (name in drawn) drawn[name] else value, name, out)
        }
        return out
    }

    private fun properties(value: Any): List<Pair<String, Any?>> =
        value.javaClass.declaredFields.filter { !Modifier.isStatic(it.modifiers) && !it.isSynthetic }
            .map { it.isAccessible = true; it.name to it.get(value) }

    private fun flatten(value: Any?, path: String, out: MutableMap<String, String>) {
        when (value) {
            null -> out[path] = "null"
            is ForgeColor -> out[path] = plain("${ThemeFileCodec.hex(value.light)} ${ThemeFileCodec.hex(value.dark)}")
            is String -> out[path] = plain(value)
            is Enum<*> -> out[path] = plain(value.name)
            is Boolean -> out[path] = value.toString()
            is Number -> out[path] = value.toString().removeSuffix(".0")
            is List<*> -> value.forEachIndexed { i, v -> flatten(v, "$path[$i]", out) }
            is Map<*, *> -> value.forEach { (k, v) -> flatten(v, "$path.$k", out) }
            else -> properties(value).forEach { (name, v) -> flatten(v, "$path.$name", out) }
        }
    }

    /** Names as both languages can spell them: `filledPill` and `FILLED_PILL` are one. */
    private fun plain(text: String): String = text.lowercase().filter { it.isLetterOrDigit() || it in "#.- " }
}
