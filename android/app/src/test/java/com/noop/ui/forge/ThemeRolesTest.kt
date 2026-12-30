package com.noop.ui.forge

import android.view.HapticFeedbackConstants
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The optional groups that say how building blocks are drawn (iOS `ThemeRolesTests`): a theme without them draws the
 * numbers from before them, a theme with them survives its file, and the background slot and the vibration words decide
 * the same on both phones.
 */
class ThemeRolesTest {
    private val places = setOf("tarn", "alpine", "oldtown")

    private val full = ThemeCatalog.colorful.copy(
        id = "full", name = "Full",
        charts = ThemeCharts(line = ThemeLineInk.NEUTRAL, lineWidth = 3f, endPoint = false, gridWidth = 0f, rangeOpacity = 0.2f,
                             pastOpacity = 0.5f, barRadius = 5f, estimated = ThemeEstimateMark.DOTTED),
        sleepStages = ThemeSleepStages(
            ThemeStageColors(awake = ForgeColor(0xFFB45309, 0xFFFFC27A), rem = ForgeColor(0xFF7C3AED, 0xFFB79CFF),
                             light = ForgeColor(0xFF4A69BC, 0xFF6F9BFF), deep = ForgeColor(0xFF1E2F66, 0xFF3A56B0)),
            ThemeStageMark.PATTERN),
        rating = ThemeDefaults.RATING,
        header = ThemeHeader(ThemeHeaderSurface.TINT, ThemeFontWeight.BOLD, ThemeFigureWidth.CONDENSED),
        night = ThemeNight(ThemeNightTop.SCENE), background = "scene:test",
    )

    /** The literals the screens drew before the groups. */
    @Test fun theDefaultsAreTheOldLiterals() {
        val c = ThemeCharts.STANDARD
        assertEquals(ThemeCharts(ThemeLineInk.DATA, 2.5f, true, 0.5f, 0.16f, 0.4f, null, ThemeEstimateMark.DASHED), c)
        assertEquals(ThemeSleepStages(null, ThemeStageMark.PLAIN), ThemeSleepStages.STANDARD)
        assertEquals(ThemeHeader(ThemeHeaderSurface.PLAIN, null, ThemeFigureWidth.STANDARD), ThemeHeader.STANDARD)
        assertEquals(ThemeNight(ThemeNightTop.STANDARD), ThemeNight.STANDARD)
        assertEquals("none", ThemeDefaults.BACKGROUND)
    }

    /** A good verdict is Charge's colour and ink until a theme names `palette.status.good` (iOS `ThemePalette.good(or:)`). */
    @Test fun aGoodVerdictIsChargesUnlessTheThemeNamesOne() {
        for (theme in ThemeCatalog.all) for (dark in listOf(false, true)) {
            val colors = forgeColors(dark = dark, newDesign = true, profile = ForgeColorProfile.resolve(theme.id))
            val own = theme.palette?.status?.good?.let { androidx.compose.ui.graphics.Color(if (dark) it.dark else it.light) }
            assertEquals(theme.id, own ?: colors.charge, colors.good)
            assertEquals(theme.id, own ?: colors.chargeInk, colors.goodInk)
        }
        assertNull(ThemeCatalog.all.first { it.id == "lumen" }.palette?.status?.good)
        val shipped = forgeColors(dark = true, newDesign = false, profile = ForgeColorProfile.resolve("forge-heat"))
        assertEquals(shipped.charge, shipped.good)
    }

    /** iOS's `StrandPalette` asks the theme before the chart style; the older Android pages did not ask at all. */
    @Test fun theOlderPagesWearTheThemesDataColours() {
        for (dark in listOf(false, true)) {
            val style = com.noop.ui.ChartStyleTable.of(com.noop.ui.ChartStyle.HEALTH, light = !dark)
            fun color(c: ForgeColor) = androidx.compose.ui.graphics.Color(if (dark) c.dark else c.light)
            val forge = ThemeCatalog.all.first { it.id == "forge-heat" }
            val worn = style.wearing(forge, dark)
            assertEquals(color(forge.palette!!.chargeLine!!), worn.chargeColor)
            assertEquals(color(forge.palette!!.effortLine!!), worn.effortColor)
            assertEquals(color(forge.palette!!.metricPurple!!), worn.metricPurple)
            assertEquals(color(forge.palette!!.chargeLow!!), worn.chargeBands[1])
            assertEquals(color(forge.sleepStages!!.colors!!.rem), worn.sleepREM)
            assertEquals(color(forge.palette!!.status!!.good!!), worn.statusPositive)
            assertEquals(style.statusPositive, style.wearing(ThemeCatalog.all.first { it.id == "lumen" }, dark).statusPositive)
            // What a theme does not name keeps the chart style's own colour.
            assertEquals(style.zone3, worn.zone3)
            assertTrue(style.wearing(ThemeCatalog.colorful.copy(palette = null), dark) === style)
        }
        // iOS mixes 22 % black and 28 % white into the line for the gradient's ends.
        val dark = com.noop.ui.ChartStyleTable.of(com.noop.ui.ChartStyle.HEALTH, light = false)
            .wearing(ThemeCatalog.all.first { it.id == "forge-heat" }, dark = true)
        assertEquals(androidx.compose.ui.graphics.Color(0xFFC73C00), dark.effortDeep)
        assertEquals(androidx.compose.ui.graphics.Color(0xFFFF7F47), dark.effortBright)
    }

    @Test fun onlyForgeNamesAGroupItsSleepStages() {
        for (t in ThemeCatalog.all) {
            assertNull(t.id, t.charts); assertEquals(t.id, t.id == "forge-heat", t.sleepStages != null); assertNull(t.id, t.rating)
            assertNull(t.id, t.night)
            // Three themes stand on a place and bring their own header.
            assertEquals(t.id, t.id in places, t.header != null); assertEquals(t.id, t.id in places, t.background != null)
        }
    }

    @Test fun aThemeWithEveryGroupReadsBackToItself() {
        assertEquals(full, ThemeFileCodec.decode(ThemeFileCodec.encode(full, 100).toString()))
        val bare = full.copy(sleepStages = ThemeSleepStages(null, ThemeStageMark.HEIGHT), header = ThemeHeader.STANDARD, charts = ThemeCharts.STANDARD)
        assertEquals(bare, ThemeFileCodec.decode(ThemeFileCodec.encode(bare, 100).toString()))
    }

    @Test fun aGroupsMissingKeysTakeTheirDefaultsAndNumbersAreClamped() {
        val file = ThemeFileCodec.encode(ThemeCatalog.colorful, 1)
            .put("charts", JSONObject().put("lineWidth", 40)).put("header", JSONObject()).put("night", JSONObject())
        val theme = ThemeFileCodec.decode(file)!!
        assertEquals(ThemeCharts(lineWidth = ThemeLimits.chartLineWidth.endInclusive), theme.charts)
        assertEquals(ThemeHeader.STANDARD, theme.header)
        assertEquals(ThemeNight.STANDARD, theme.night)
    }

    @Test fun heightsTellTheStagesApart() {
        val shares = ThemeStage.entries.map { ThemeStageMark.HEIGHT.share(it) }
        assertEquals(shares.sortedDescending(), shares)
        assertEquals(4, shares.toSet().size)
        assertTrue(ThemeStage.entries.all { ThemeStageMark.PLAIN.share(it) == 1f && ThemeStageMark.PATTERN.share(it) == 1f })
    }

    @Test fun aValueFallsIntoOneOfFiveSteps() {
        val steps = listOf(-3.0, 0.0, 19.9, 20.0, 50.0, 79.9, 80.0, 100.0, 120.0).map { ThemeRatingStep.of(it, 0.0, 100.0)?.place }
        assertEquals(listOf(1, 1, 1, 2, 3, 4, 5, 5, 5), steps)
        assertNull(ThemeRatingStep.of(Double.NaN, 0.0, 100.0))
        assertNull(ThemeRatingStep.of(1.0, 5.0, 5.0))
    }

    @Test fun theNightFallsBackToTheSkyWithoutAScene() {
        assertEquals(ThemeNightTop.SKY, ThemeNightTop.SCENE.drawn(sceneAvailable = false))
        assertEquals(ThemeNightTop.SCENE, ThemeNightTop.SCENE.drawn(sceneAvailable = true))
        assertEquals(ThemeNightTop.PLAIN, ThemeNightTop.PLAIN.drawn(sceneAvailable = false))
    }

    @Test fun onlyAShippedNameNamesABackground() {
        assertEquals(ThemeBackdropKind.Gradient, ThemeBackdropKind.of("gradient"))
        assertEquals(ThemeBackdropKind.Scene("test"), ThemeBackdropKind.of("scene:test"))
        for (name in listOf(null, "", "none", "scene:", "scene:storm", "https://example.org/a.png", "test"))
            assertEquals(ThemeBackdropKind.None, ThemeBackdropKind.of(name))
    }

    /** The scene files are the iPhone's, byte for byte, and each carries what its renderer reads. */
    @Test fun theScenesAndTheirRenderersAreTheSharedOnes() {
        assertEquals(ThemeDefaults.SCENE_RENDERERS, ThemeSceneRenderer.all.associate { it.name to it.needs.sorted() })
        for (id in ThemeDefaults.BACKGROUNDS.filter { it.startsWith("scene:") }.map { it.removePrefix("scene:") }) {
            val text = File("src/main/assets/scenes/$id.json").readText()
            assertEquals(File("../../Packages/StrandDesign/Sources/StrandDesign/Resources/Scenes/$id.json").readText(), text)
            val scene = ThemeSceneData.parse(text)
            assertEquals(id, scene.id)
            assertEquals(ThemeDefaults.SCENE_RENDERERS[scene.renderer], scene.names)
        }
        assertEquals(ThemeLightSide.LEFT, ThemeSceneData.parse(File("src/main/assets/scenes/test.json").readText()).lightSide)
        assertEquals(1f, ThemeGlowScene.glow(3.0, 12f), 0.001f)
    }

    @Test fun whenASceneMovesHoldsOrStandsStill() {
        fun at(supported: Boolean = true, reduce: Boolean = false, low: Boolean = false, front: Boolean = true, scroll: Boolean = false) =
            ThemeSceneDrawing.resolve(supported, reduce, low, front, scroll)
        assertEquals(ThemeSceneDrawing.LIVE, at())
        assertEquals(ThemeSceneDrawing.PAUSED, at(scroll = true))
        assertEquals(ThemeSceneDrawing.PAUSED, at(front = false))
        assertEquals(ThemeSceneDrawing.STILL, at(supported = false))
        assertEquals(ThemeSceneDrawing.STILL, at(reduce = true, scroll = true))
        assertEquals(ThemeSceneDrawing.STILL, at(low = true))
        assertEquals(33, ThemeSceneDrawing.MIN_API)
    }

    @Test fun aContrastHintNamesWhatWasMeasuredWhatIsWantedAndAColourThatPasses() {
        val text = "Main text is hard to read on the cards."
        assertEquals("$text (3.21 < 4.5, #5A5A5A)", ThemeIssueWords.measured(listOf("light", "surface", "3.21", "4.5", "#5A5A5A"), text))
        assertEquals("$text (1.31 < 1.5)", ThemeIssueWords.measured(listOf("dark", "rem", "1.31", "1.5"), text))
        assertEquals(text, ThemeIssueWords.measured(emptyList(), text))
    }

    @Test fun theFourNamedCorners() {
        val r = ThemeCatalog.colorful.radii
        assertEquals(listOf(r.s, r.control, r.card, r.sheet), ThemeCorner.entries.map { r[it] })
    }

    @Test fun theLevelsLetTheRightOnesThrough() {
        assertTrue(ForgeHaptic.entries.none { ForgeHapticLevel.OFF.plays(it) })
        assertEquals(listOf(ForgeHaptic.TICK), ForgeHaptic.entries.filterNot { ForgeHapticLevel.SUBTLE.plays(it) })
        assertTrue(ForgeHaptic.entries.all { ForgeHapticLevel.FULL.plays(it) })
        assertEquals(ForgeHapticLevel.FULL, ForgeHapticLevel.of(null))
        assertEquals(ForgeHapticLevel.FULL, ForgeHapticLevel.of("loud"))
        assertEquals(ForgeHapticLevel.SUBTLE, ForgeHapticLevel.of("subtle"))
    }

    /** Android 8 gets an effect it has for every word; nothing newer than the phone is ever asked for. */
    @Test fun everyWordHasAnEffectOnEveryAndroid() {
        val old = setOf(HapticFeedbackConstants.LONG_PRESS, HapticFeedbackConstants.CLOCK_TICK, HapticFeedbackConstants.VIRTUAL_KEY,
                        HapticFeedbackConstants.CONTEXT_CLICK)
        for (h in ForgeHaptic.entries) assertTrue("$h", h.constant(26) in old)
        assertEquals(HapticFeedbackConstants.CONFIRM, ForgeHaptic.SUCCESS.constant(30))
        assertEquals(HapticFeedbackConstants.CLOCK_TICK, ForgeHaptic.TICK.constant(33))
        assertEquals(HapticFeedbackConstants.SEGMENT_TICK, ForgeHaptic.TICK.constant(34))
    }

    /** One list of words, one key: the iPhone's names are Android's. */
    @Test fun theWordsAreTheIPhones() {
        val swift = File("../../Packages/StrandDesign/Sources/StrandDesign/Haptics.swift").readText()
        for (h in ForgeHaptic.entries) assertTrue("$h", Regex("case [^\\n]*\\b${h.name.lowercase()}\\b").containsMatchIn(swift))
        assertTrue(swift.contains("\"${ForgeHapticLevel.KEY}\""))
    }

    /** The wearer's way to see the scores outlives a change of theme; without one the theme's proposal holds. */
    @Test fun theWearersHeaderWinsOverTheThemes() {
        assertEquals(ThemeHeaderScores.BARS, ThemeHeaderScores.resolve(null, ThemeHeaderScores.BARS))
        assertEquals(ThemeHeaderScores.BARS, ThemeHeaderScores.resolve("hologram", ThemeHeaderScores.BARS))
        for (kind in ThemeHeaderScores.entries) assertEquals(kind, ThemeHeaderScores.resolve(kind.raw, ThemeHeaderScores.BARS))
        assertEquals(listOf("rings", "large", "bars", "sentence", "figures"), ThemeHeaderScores.entries.map { it.raw })
        for (theme in ThemeCatalog.all) {
            assertEquals(theme.id, if (theme.id in places) ThemeHeaderScores.FIGURES else ThemeHeaderScores.RINGS, (theme.header ?: ThemeHeader()).scores)
        }
    }
}
