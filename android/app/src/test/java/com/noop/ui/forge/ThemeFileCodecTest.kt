package com.noop.ui.forge

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The theme file reader the wearer's own themes are registered with: the core's canonical files of the bundled themes
 * (StrandCore's ThemeFixtures) read back to exactly the bundled themes, a theme written out reads back to itself, and
 * the editor's contrast hint and the stand-ins for the core's id and name helpers behave as StrandCore's, and the
 * editor's draft reaches the core in the shape it reads. The draft's write-back rules are the core's
 * (`ThemeDraftRules`) and tested there (`ThemeDraftRulesTests`); a JVM test cannot load the core.
 */
class ThemeFileCodecTest {
    private val fixtures = File("../../Packages/StrandCore/Tests/ThemeFixtures/canonical")

    @Test fun canonicalFixturesReadBackToTheBundledThemes() {
        for (theme in ThemeCatalog.all) {
            val file = File(fixtures, "${theme.id}.json")
            if (!file.exists()) continue
            assertEquals(theme.id, theme, ThemeFileCodec.decode(file.readText()))
        }
    }

    @Test fun aWrittenThemeReadsBackToItself() {
        for ((i, theme) in ThemeCatalog.all.withIndex()) {
            val text = ThemeFileCodec.encode(theme, i + 1).toString()
            assertEquals(theme.id, theme, ThemeFileCodec.decode(text))
        }
    }

    /** `ring.style` travels when the theme names a kind of ring, is left out when it names none, and an unknown one is none. */
    @Test fun aThemesRingKindReadsBack() {
        val base = ThemeCatalog.colorful
        fun ring(o: JSONObject) = o.getJSONObject("ring")
        for (kind in ScoreRingStyle.entries) {
            val theme = base.copy(ring = base.ring.copy(style = kind, thickness = 1.2f))
            val file = ThemeFileCodec.encode(theme, 2)
            assertEquals(kind.raw, ring(file).getString("style"))
            assertEquals(theme, ThemeFileCodec.decode(file.toString()))
        }
        val none = ThemeFileCodec.encode(base.copy(ring = base.ring.copy(style = null)), 2)
        assertFalse(ring(none).has("style"))
        assertNull(ThemeFileCodec.decode(none)?.ring?.style)
        ring(none).put("style", JSONObject.NULL)
        assertNull(ThemeFileCodec.decode(none)!!.ring.style)
        ring(none).put("style", "spiral")
        assertNull(ThemeFileCodec.decode(none)!!.ring.style)
    }

    @Test fun hexAndArgb() {
        assertEquals(0xFF17A2E6L, ThemeFileCodec.argb("#17A2E6"))
        assertEquals(0x8017A2E6L, ThemeFileCodec.argb("#17a2e680"))
        assertNull(ThemeFileCodec.argb("#17A2E"))
        assertEquals("#17A2E6", ThemeFileCodec.hex(0xFF17A2E6L))
        assertEquals("#17A2E680", ThemeFileCodec.hex(0x8017A2E6L))
    }

    @Test fun notAThemeIsNull() {
        assertNull(ThemeFileCodec.decode("{}"))
        assertNull(ThemeFileCodec.decode("not json"))
    }

    @Test fun contrastHint() {
        assertEquals(21.0, ThemeContrast.ratio("#FFFFFF", "#000000"), 0.01)
        assertEquals(1.0, ThemeContrast.ratio("#FFFFFF00", "#000000"), 0.001)
    }

    @Test fun uniqueNameNumbersAfterTheTakenOnes() {
        assertEquals("Harbour", UserThemeStore.uniqueName("Harbour", listOf("Anvil")))
        assertEquals("Harbour 2", UserThemeStore.uniqueName("Harbour", listOf("harbour")))
        assertEquals("Harbour 3", UserThemeStore.uniqueName("Harbour", listOf("Harbour", "Harbour 2")))
    }

    @Test fun aDraftLeavesTheFileAloneWithoutTheCore() {
        val theme = ThemeCatalog.colorful
        val original = ThemeDraft.of(theme, prefersDark = false)
        val json = ThemeFileCodec.encode(theme, 2)
        val before = json.toString()
        original.copy(name = "Harbour").apply(json, original)
        assertEquals(before, json.toString())
    }

    /** Every field of the core's `ThemeDraftValues` is on the wire, and nothing else. */
    @Test fun theDraftWireMatchesTheCoreValues() {
        val source = File("../../Packages/StrandCore/Sources/StrandCore/ThemeDraftRules.swift").readText()
        val body = source.substringAfter("public struct ThemeDraftValues").substringBefore("public init(")
        val fields = Regex("public var (\\w+):").findAll(body).map { it.groupValues[1] }.toSet()
        val wire = ThemeDraft.of(ThemeCatalog.colorful, prefersDark = false).wire()
        assertEquals(fields, wire.keys().asSequence().toSet())
        assertEquals("system", wire.getString("sourceScheme"))
    }

    @Test fun theDraftCarriesTheThemesRings() {
        val base = ThemeCatalog.colorful
        val plain = ThemeDraft.of(base.copy(ring = ThemeRingStyle.STANDARD), prefersDark = false)
        assertNull(plain.ringStyle)
        assertTrue(plain.wire().isNull("ringStyle"))
        assertEquals(1.0, plain.wire().getDouble("ringThickness"), 0.0)
        val rings = base.ring.copy(style = ScoreRingStyle.Gauge, thickness = 1.2f)
        val wire = ThemeDraft.of(base.copy(ring = rings), prefersDark = false).wire()
        assertEquals("gauge", wire.getString("ringStyle"))
        assertEquals(1.2, wire.getDouble("ringThickness"), 0.0)
    }

    @Test fun theDraftCarriesHowChartsAndStagesAreDrawn() {
        val base = ThemeCatalog.colorful
        val drawn = base.copy(charts = ThemeCharts(line = ThemeLineInk.NEUTRAL, lineWidth = 3.5f, endPoint = false, gridWidth = 0f),
                              sleepStages = ThemeSleepStages(mark = ThemeStageMark.HEIGHT))
        val wire = ThemeDraft.of(drawn, prefersDark = false).wire()
        assertEquals("neutral", wire.getString("chartLine"))
        assertEquals(3.5, wire.getDouble("chartLineWidth"), 0.0)
        assertEquals(false, wire.getBoolean("chartDot"))
        assertEquals(false, wire.getBoolean("chartGrid"))
        assertEquals("height", wire.getString("stageMark"))
    }
}
