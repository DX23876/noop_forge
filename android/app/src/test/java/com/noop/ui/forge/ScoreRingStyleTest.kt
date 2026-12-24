package com.noop.ui.forge

import android.app.Application
import android.content.Context
import com.noop.ui.NoopPrefs
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/**
 * Which kind of score ring is drawn (iOS `ScoreRingStyle`): the wearer's own, else the theme's, else the living rings;
 * and choosing a theme that brings its own rings lets the setting follow the theme again.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE, application = Application::class)
class ScoreRingStyleTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()
    private val prefs get() = context.getSharedPreferences(NoopPrefs.NAME, Context.MODE_PRIVATE)

    private val withRings = ThemeCatalog.colorful.copy(
        id = "harbour", name = "Harbour", ring = ThemeRingStyle(null, ThemeRingCap.ROUND, 1f, ScoreRingStyle.Gauge))
    private val without = withRings.copy(id = "meadow", name = "Meadow", ring = ThemeRingStyle.STANDARD)

    @After fun tearDown() {
        ThemeRegistry.unregister("harbour")
        ThemeRegistry.unregister("meadow")
        ForgeColorProfile.set(context, ForgeColorProfile.Colorful)
        prefs.edit().clear().commit()
        ScoreRingStyle.load(context)
    }

    @Test fun theWearersChoiceWinsOverTheThemes() {
        assertEquals(ScoreRingStyle.Organic, ScoreRingStyle.resolve(null, null))
        assertEquals(ScoreRingStyle.Neon, ScoreRingStyle.resolve(null, ScoreRingStyle.Neon))
        assertEquals(ScoreRingStyle.Classic, ScoreRingStyle.resolve(ScoreRingStyle.Classic, ScoreRingStyle.Neon))
        assertEquals(ScoreRingStyle.Organic, ScoreRingStyle.resolve(ScoreRingStyle.Organic, ScoreRingStyle.Neon))
    }

    @Test fun aMissingOrUnknownValueFollowsTheTheme() {
        for (raw in listOf(null, "theme", "spiral", "")) assertNull(raw, ScoreRingStyle.ofRaw(raw))
        for (kind in ScoreRingStyle.entries) assertEquals(kind, ScoreRingStyle.ofRaw(kind.raw))
        assertEquals(listOf("organic", "classic", "colored", "neon", "segments", "dial", "gauge", "level", "figure"),
                     ScoreRingStyle.entries.map { it.raw })
    }

    @Test fun aValueStoredBeforeThemesHadRingsStaysTheWearersChoice() {
        for (raw in listOf("organic", "classic", "colored")) {
            prefs.edit().putString(ScoreRingStyle.KEY, raw).commit()
            ScoreRingStyle.load(context)
            assertEquals(raw, ScoreRingStyle.choice?.raw)
            assertEquals(raw, ScoreRingStyle.current.raw)
        }
    }

    @Test fun choosingAThemeWithItsOwnRingsShowsThem() {
        assertTrue(ThemeRegistry.register(withRings))
        ScoreRingStyle.set(context, ScoreRingStyle.Classic)
        UserThemeStore.select(context, "harbour")
        assertNull(ScoreRingStyle.choice)
        assertEquals("theme", prefs.getString(ScoreRingStyle.KEY, null))
        assertEquals(ScoreRingStyle.Gauge, ScoreRingStyle.current)
        // A choice made after that holds again.
        ScoreRingStyle.set(context, ScoreRingStyle.Colored)
        assertEquals(ScoreRingStyle.Colored, ScoreRingStyle.current)
    }

    @Test fun choosingAThemeWithoutRingsLeavesTheChoice() {
        assertTrue(ThemeRegistry.register(without))
        ScoreRingStyle.set(context, ScoreRingStyle.Classic)
        UserThemeStore.select(context, "meadow")
        assertEquals(ScoreRingStyle.Classic, ScoreRingStyle.choice)
        assertEquals("classic", prefs.getString(ScoreRingStyle.KEY, null))
        ScoreRingStyle.set(context, null)
        assertEquals(ScoreRingStyle.Organic, ScoreRingStyle.current)
    }

    @Test fun onlyTheLivingRingsMoveAndTheEditorLeavesOutTheColouredOnes() {
        assertEquals(listOf(ScoreRingStyle.Organic), ScoreRingStyle.entries.filter { !it.still })
        assertEquals(listOf(ScoreRingStyle.Organic, ScoreRingStyle.Level, ScoreRingStyle.Figure),
                     ScoreRingStyle.entries.filter { !it.hasThickness })
        assertEquals(listOf<ScoreRingStyle?>(null) + (ScoreRingStyle.entries - ScoreRingStyle.Colored), EDITOR_RING_KINDS)
    }

    @Test fun theKindOfRingDoesNotMakeItsLinesTheThemes() {
        assertTrue(ThemeRingStyle(null, ThemeRingCap.ROUND, 1f, ScoreRingStyle.Neon).isStandard)
        assertFalse(ThemeRingStyle(null, ThemeRingCap.BUTT, 1f, ScoreRingStyle.Neon).isStandard)
        assertFalse(ThemeRingStyle(null, ThemeRingCap.ROUND, 1.2f).isStandard)
        assertFalse(ThemeRingStyle(0.06f, ThemeRingCap.ROUND, 1f).isStandard)
    }
}
