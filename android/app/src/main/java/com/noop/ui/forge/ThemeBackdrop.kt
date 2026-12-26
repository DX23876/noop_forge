package com.noop.ui.forge

import android.os.Build
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.currentStateAsState
import com.noop.ui.PowerSaveMonitor
import com.noop.ui.rememberReduceMotion
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.sin

/*
 * The background slot (iOS `ThemeBackdrop.swift`). A theme names what a page stands on by one word of a closed list
 * (`background` in `Themes/SCHEMA.md`): nothing, a gradient, or a scene the app ships. The file is data: it can never
 * bring code, a picture or an address, and a name this app does not know draws nothing. The slot only draws; which page
 * shows it is the page's decision.
 */

/** What a theme's background names. */
sealed interface ThemeBackdropKind {
    data object None : ThemeBackdropKind
    data object Gradient : ThemeBackdropKind

    /** A scene of [ThemeSceneRegistry]. */
    data class Scene(val id: String) : ThemeBackdropKind

    companion object {
        /** The kind [name] stands for; anything the app does not ship is [None]. */
        fun of(name: String?): ThemeBackdropKind = when {
            name == "gradient" -> Gradient
            name != null && name.startsWith("scene:") ->
                name.removePrefix("scene:").let { if (ThemeSceneRegistry.scene(it) == null) None else Scene(it) }
            else -> None
        }

        /** The active theme's background; none in the shipped design. */
        val active: ThemeBackdropKind get() = if (ForgeDesign.preview) of(ForgeColorProfile.current.theme.background) else None
    }
}

/** Where a scene's light comes from. */
enum class ThemeLightSide { LEFT, TOP, RIGHT }

/**
 * One scene the app ships: a view that may move ([live], told whether to hold its picture), a softened [still] for cards
 * to stand on (and for every phone and setting that does not show the moving one), and its light.
 */
internal class ThemeSceneDefinition(
    val id: String, val light: ForgeColor, val lightSide: ThemeLightSide,
    val live: @Composable (paused: Boolean) -> Unit, val still: @Composable () -> Unit,
)

/** The scenes the app ships, by the ids `Tools/gen_themes.py` lists (`BACKGROUND_SCENES`). */
internal object ThemeSceneRegistry {
    val all: List<ThemeSceneDefinition> by lazy { listOf(ThemeTestScene.definition) }

    fun scene(id: String): ThemeSceneDefinition? = all.firstOrNull { it.id == id }
}

/** What a scene shows right now: the view moving, the view holding its picture, or the still. */
internal enum class ThemeSceneDrawing {
    LIVE, PAUSED, STILL;

    companion object {
        /** Moving scenes are drawn from Android 13 on; older phones show the still. */
        const val MIN_API = Build.VERSION_CODES.TIRAMISU

        /**
         * Reduce Motion, battery saver and a phone that cannot draw the view always show the still. Otherwise the view
         * moves while the app is in front and nobody scrolls, and holds its picture meanwhile (iOS the same).
         */
        fun resolve(supported: Boolean, reduceMotion: Boolean, lowPower: Boolean, inFront: Boolean,
                    scrolling: Boolean): ThemeSceneDrawing = when {
            !supported || reduceMotion || lowPower -> STILL
            inFront && !scrolling -> LIVE
            else -> PAUSED
        }
    }
}

/**
 * The background slot: fills its room with what [kind] names, over the theme's canvas, which the page keeps drawing.
 * [ThemeBackdropKind.None] draws nothing. A page passes [scrolling] while it scrolls, so the scene holds still.
 */
@Composable
internal fun ThemeBackdrop(modifier: Modifier = Modifier, kind: ThemeBackdropKind = ThemeBackdropKind.active,
                           scrolling: Boolean = false) {
    val quiet = modifier.clearAndSetSemantics { }
    when (kind) {
        ThemeBackdropKind.None -> Unit
        ThemeBackdropKind.Gradient -> {
            val tone = Forge.colors.run { if (ForgeColorProfile.current.theme.followsWearerAccent) charge else accent }
            Canvas(quiet.fillMaxSize()) {
                drawRect(Brush.verticalGradient(listOf(tone.copy(alpha = 0.14f), tone.copy(alpha = 0f)), endY = size.height * 0.6f))
            }
        }
        is ThemeBackdropKind.Scene -> {
            val scene = ThemeSceneRegistry.scene(kind.id) ?: return
            val context = LocalContext.current
            SideEffect { PowerSaveMonitor.ensureStarted(context) }
            val state by LocalLifecycleOwner.current.lifecycle.currentStateAsState()
            val drawing = ThemeSceneDrawing.resolve(
                supported = Build.VERSION.SDK_INT >= ThemeSceneDrawing.MIN_API, reduceMotion = rememberReduceMotion(),
                lowPower = PowerSaveMonitor.isSaving.value, inFront = state.isAtLeast(Lifecycle.State.RESUMED), scrolling = scrolling)
            Box(quiet.fillMaxSize()) {
                if (drawing == ThemeSceneDrawing.STILL) scene.still() else scene.live(drawing == ThemeSceneDrawing.PAUSED)
            }
        }
    }
}

/** The scene that proves the slot: two tones and a light from the left that breathes slowly. Not a design. */
internal object ThemeTestScene {
    private val sky = ForgeColor(light = 0xFFDCE8F5, dark = 0xFF101A2C)   // theme-ok: the test scene's own colours
    private val ground = ForgeColor(light = 0xFFF3EFE6, dark = 0xFF0A0F18)   // theme-ok: the test scene's own colours
    private val light = ForgeColor(light = 0xFFFFD9A0, dark = 0xFFF2B872)   // theme-ok: the test scene's own colours

    val definition = ThemeSceneDefinition(
        id = "test", light = light, lightSide = ThemeLightSide.LEFT,
        live = { paused -> Live(paused) }, still = { Picture(Modifier.blur(24.dp)) { 0.5f } })

    /** One slow breath in twelve seconds. */
    fun glow(seconds: Double): Float = (0.5 + 0.5 * sin(seconds * 2 * PI / 12)).toFloat()

    @Composable
    private fun Live(paused: Boolean) {
        var nanos by remember { mutableLongStateOf(0L) }
        LaunchedEffect(paused) {
            if (paused) return@LaunchedEffect
            var last = withFrameNanos { it }
            while (true) withFrameNanos { now -> nanos += now - last; last = now }
        }
        Picture(Modifier) { glow(nanos / 1e9) }
    }

    /** [glow] is read while drawing only, so a moving light redraws without composing again. */
    @Composable
    private fun Picture(modifier: Modifier, glow: () -> Float) {
        val dark = Forge.colors.dark
        fun tone(c: ForgeColor) = Color(if (dark) c.dark else c.light)   // theme-ok: the scene's own colours
        val top = tone(sky)
        val foot = tone(ground)
        val lit = tone(light)
        Canvas(modifier.fillMaxSize().background(Brush.verticalGradient(listOf(top, foot)))) {
            val g = glow()
            drawRect(Brush.radialGradient(listOf(lit.copy(alpha = 0.35f + 0.15f * g), lit.copy(alpha = 0f)),
                                          center = Offset(0f, size.height * 0.25f),
                                          radius = max(size.width, 1f) * (0.8f + 0.1f * g)))
        }
    }
}
