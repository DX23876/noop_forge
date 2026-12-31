package com.noop.ui.forge

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import android.app.Activity
import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import android.content.Context
import com.noop.R
import com.noop.ui.BackgroundImageBackdrop
import com.noop.ui.BackgroundImageStore
import com.noop.ui.CardAppearance
import com.noop.ui.NoopPrefs
import java.util.Calendar

/**
 * Which landscape the day-cycle scene draws (iOS `SceneMotif`, the same stored words): the Alps lake, a dune path to
 * the sea or the painted meadow, each lit for the same ten times of day.
 */
enum class SceneMotif(val raw: String) {
    Alps("alps"), Coast("coast"), Meadow("meadow");

    companion object {
        const val KEY = "noop.sceneMotif"
        fun of(raw: String?): SceneMotif = entries.firstOrNull { it.raw == raw } ?: Alps
    }
}

/**
 * Fork (DX23876), Android plan E-3: the day-cycle scene behind the Forge screens, drawn from the chosen [SceneMotif]
 * and picked by the local hour with the same ten slots as `DayCycleScene`.
 */
object DayCycleScene {
    /** The slot 1...10 for an hour; the same table as the Swift `DayCycleScene.slot(hour:)`. */
    fun slot(hour: Int): Int = when (((hour % 24) + 24) % 24) {
        in 0..4 -> 1
        5 -> 2
        6 -> 3
        7 -> 6
        8, 9 -> 7
        10, 11 -> 8
        in 12..16 -> 10
        17, 18 -> 9
        19, 20 -> 5
        else -> 4
    }

    /** Dusk, night and first light: text drawn straight on the scene needs the on-dark ink. */
    fun isDark(hour: Int): Boolean {
        val h = ((hour % 24) + 24) % 24
        return h <= 5 || h >= 19
    }

    private val alps = intArrayOf(
        R.drawable.forge_alps1, R.drawable.forge_alps2, R.drawable.forge_alps3, R.drawable.forge_alps4,
        R.drawable.forge_alps5, R.drawable.forge_alps6, R.drawable.forge_alps7, R.drawable.forge_alps8,
        R.drawable.forge_alps9, R.drawable.forge_alps10,
    )

    private val coast = intArrayOf(
        R.drawable.forge_coast1, R.drawable.forge_coast2, R.drawable.forge_coast3, R.drawable.forge_coast4,
        R.drawable.forge_coast5, R.drawable.forge_coast6, R.drawable.forge_coast7, R.drawable.forge_coast8,
        R.drawable.forge_coast9, R.drawable.forge_coast10,
    )
    private val meadow = intArrayOf(
        R.drawable.forge_meadow1, R.drawable.forge_meadow2, R.drawable.forge_meadow3, R.drawable.forge_meadow4,
        R.drawable.forge_meadow5, R.drawable.forge_meadow6, R.drawable.forge_meadow7, R.drawable.forge_meadow8,
        R.drawable.forge_meadow9, R.drawable.forge_meadow10,
    )

    fun drawable(hour: Int, motif: SceneMotif): Int {
        val pictures = when (motif) {
            SceneMotif.Alps -> alps
            SceneMotif.Coast -> coast
            SceneMotif.Meadow -> meadow
        }
        return pictures[slot(hour) - 1]
    }
}

/**
 * The scene as cards see it: the same image and wash the backdrop draws over its top [sceneHeight], so a card can
 * paint the part of the scene that lies behind it, blurred, which is what iOS glass shows. [origin] and [size] are
 * the backdrop's window position and size, kept current by the backdrop.
 */
@Stable
class SceneGlass(val painter: Painter, val wash: Array<Pair<Float, Color>>, val sceneHeight: Float,
                 val colorFilter: androidx.compose.ui.graphics.ColorFilter? = null) {
    var origin by mutableStateOf(Offset.Zero)
    var size by mutableStateOf(IntSize.Zero)

    /** Draws the scene into a box at window position [at], cropped and top-aligned as the backdrop draws it. */
    fun DrawScope.drawScene(at: Offset) {
        val w = size.width.toFloat(); val h = sceneHeight
        if (w <= 0f || h <= 0f) return
        val img = painter.intrinsicSize
        val scale = maxOf(w / img.width, h / img.height)
        val dw = img.width * scale; val dh = img.height * scale
        translate(origin.x - at.x, origin.y - at.y) {
            clipRect(0f, 0f, w, h) {
                translate((w - dw) / 2, 0f) { with(painter) { draw(Size(dw, dh), colorFilter = colorFilter) } }
            }
            drawRect(Brush.verticalGradient(*wash, startY = 0f, endY = h), size = Size(w, h))
        }
    }
}

val LocalSceneGlass = staticCompositionLocalOf<SceneGlass?> { null }

/** The ink for text drawn straight on the scene, not on a card. */
@Immutable
data class SceneInk(val text: Color, val secondary: Color, val tertiary: Color, val dark: Boolean)

val LocalSceneInk = staticCompositionLocalOf<SceneInk?> { null }

/** Whether this Android draws real blur (RenderEffect, Android 12 and later). */
val blurSupported: Boolean get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S

/**
 * What a screen draws behind its content, as the iOS screens do: [Scene] is Today's day-cycle scene at the top,
 * fading into the canvas over [SCENE_HEIGHT] (`SceneScreenBackground`); [Night] is the Sleep tab's night band with a
 * dark wash for its heading (`sleepNightTopBackground`); [Sky] is the quiet time-of-day gradient the other tabs show
 * at the top (`LiquidSkyStatic` under `liquidScaffoldSky`); [Canvas] is the plain canvas of a screen that sets no top
 * background of its own (the Training tab, a plain `ScrollView` on iOS), a custom background image still showing.
 */
enum class ForgeBackdrop { Scene, Night, Sky, Canvas }

/** How far down the screen Today's scene reaches before it has faded into the canvas. */
private val SCENE_HEIGHT = 384.dp

/** How far the scene reaches with "Sky behind cards" on (`SceneScreenBackground(height: 1100)` in `LiquidScaffoldSky`). */
val SCENE_BEHIND_CARDS_HEIGHT = 1100.dp

/**
 * The Appearance choices behind every Forge screen, the same keys the classic screens and iOS read: the time-of-day
 * sky (`noop.showDayCycleBackground`) and "Sky behind cards" (`noop.skyBehindCards`). Held as state so a switch in
 * Settings repaints the open screens at once; [load] re-reads them after the classic Settings may have changed them.
 */
object ForgeBackground {
    var dayCycle by mutableStateOf(true)
        private set
    var behindCards by mutableStateOf(true)
        private set

    var motif by mutableStateOf(SceneMotif.Alps)
        private set

    fun load(context: Context) {
        motif = SceneMotif.of(NoopPrefs.of(context).getString(SceneMotif.KEY, null))
        dayCycle = storedDayCycle(context)
        behindCards = NoopPrefs.skyBehindCards(context)
        CardAppearance.init(context)
    }

    /**
     * The stored switch, else the chosen theme's own default (iOS `ForgeDesignPrefs.skyDefaultInNewDesign`): on under
     * Colorful, off under the calm themes, so a profile stored without the switch (a look, a restore) draws no
     * painting behind Lumen's Today.
     */
    internal fun storedDayCycle(context: Context): Boolean {
        val prefs = context.getSharedPreferences(NoopPrefs.NAME, Context.MODE_PRIVATE)
        if (prefs.contains(NoopPrefs.KEY_SHOW_DAY_CYCLE_BACKGROUND)) return NoopPrefs.showDayCycleBackground(context)
        return ForgeColorProfile.resolve(prefs.getString(ForgeColorProfile.KEY, null)).theme.daySky
    }

    fun setDayCycle(context: Context, on: Boolean) { NoopPrefs.setShowDayCycleBackground(context, on); dayCycle = on }
    fun setMotif(context: Context, to: SceneMotif) {
        NoopPrefs.of(context).edit().putString(SceneMotif.KEY, to.raw).apply()
        motif = to
    }
    fun setBehindCards(context: Context, on: Boolean) { NoopPrefs.setSkyBehindCards(context, on); behindCards = on }
    fun setCardOpacity(context: Context, percent: Int) {
        NoopPrefs.setCardOpacityPercent(context, percent)
        CardAppearance.opacity = (percent.coerceIn(0, 100) / 100f)
    }
}
private val NIGHT_HEIGHT = 440.dp
private val SKY_HEIGHT = 240.dp

/**
 * How much of the canvas lies over the scene at a point down [SCENE_HEIGHT]: the iOS mask (opaque, 0.9 at 0.34,
 * 0.4 at 0.62, gone at 0.92) at 95 % opacity, written as a canvas wash so a glass card can draw the same picture.
 * The top 22 % carries the iOS whisper of canvas for the header as well.
 */
internal val SCENE_WASH_STOPS: List<Pair<Float, Float>> = listOf(
    0.00f to 0.05f + 0.12f, 0.22f to 0.05f, 0.34f to 0.145f, 0.62f to 0.62f, 0.92f to 1f, 1f to 1f,
)

/** Today's day scene calmer than the painting (calm-chrome round, owner 2026-12-14): 60 % of its colour since the
 *  calm round (2026-12-18), and a little darker, 10 % in the dark appearance and 3 % in the light, as iOS's
 *  `ForgeTodayMotif`. The rings carry the page's colour. */
private fun calmScene(dark: Boolean): androidx.compose.ui.graphics.ColorFilter {
    val keep = if (dark) 0.90f else 0.97f
    return androidx.compose.ui.graphics.ColorFilter.colorMatrix(androidx.compose.ui.graphics.ColorMatrix().apply {
        setToSaturation(0.6f)
        timesAssign(androidx.compose.ui.graphics.ColorMatrix().apply { setToScale(keep, keep, keep, 1f) })
    })
}

/**
 * The backdrop behind [content] for [kind], with the ink for text drawn straight on it and the status bar icons that
 * read over it. On Today the scene sits behind the hero only; Sleep's heading always sits on the night band.
 */
@Composable
internal fun ForgeSceneBackdrop(kind: ForgeBackdrop, modifier: Modifier = Modifier, place: ForgePlaceState? = null,
                       content: @Composable BoxScope.() -> Unit) {
    val colors = Forge.colors
    val hour = remember { Calendar.getInstance().get(Calendar.HOUR_OF_DAY) }
    val density = LocalDensity.current
    val painter = painterResource(if (kind == ForgeBackdrop.Night) R.drawable.forge_alps1 else DayCycleScene.drawable(hour, ForgeBackground.motif))
    // The precedence of `LiquidScaffoldSky`: a custom image first, then the scene behind every card ("Sky behind
    // cards" with the time-of-day sky on), then each tab's own band; with the sky off only the plain canvas.
    val image = BackgroundImageStore.isActive
    val fullScene = !image && kind != ForgeBackdrop.Canvas && ForgeBackground.dayCycle && ForgeBackground.behindCards
    // The new design draws pushed pages on the plain canvas, as iOS's `ForgeBackground` (the sky is Today's own).
    val plain = !image && (!ForgeBackground.dayCycle || kind == ForgeBackdrop.Canvas ||
                           (kind == ForgeBackdrop.Sky && ForgeDesign.preview))
    val sceneHeight = if (fullScene) SCENE_BEHIND_CARDS_HEIGHT else SCENE_HEIGHT
    val sceneHeightPx = with(density) { sceneHeight.toPx() }
    val washStops = remember(colors.canvas) {
        SCENE_WASH_STOPS.map { (at, alpha) -> at to colors.canvas.copy(alpha = alpha) }.toTypedArray()
    }
    val calm = remember(colors.dark) { calmScene(colors.dark) }
    // The glass draws the scene through the same filter, so a card shows the calmer picture that lies behind it.
    val glass = remember(painter, washStops, sceneHeightPx, calm, kind) {
        SceneGlass(painter, washStops, sceneHeightPx, if (kind == ForgeBackdrop.Night) null else calm)
    }
    // Dusk, night and first light are dark scenes: the header on Today takes the on-dark ink even in the light
    // appearance (`DayCycleScene.isDark`, as `ScreenScaffold` does on iOS); the night band is dark at every hour.
    val sceneDark = when {
        image || plain -> colors.dark
        kind == ForgeBackdrop.Night -> true
        kind == ForgeBackdrop.Scene || fullScene -> colors.dark || DayCycleScene.isDark(hour)
        else -> colors.dark
    }
    val ink = if (sceneDark && !colors.dark) SceneInk(colors.onDark, colors.onDarkSecondary, colors.onDarkTertiary, true)
              else SceneInk(colors.text, colors.textSecondary, colors.textTertiary, sceneDark)
    val view = LocalView.current
    SideEffect {
        (view.context as? Activity)?.window?.let { window ->
            WindowCompat.getInsetsController(window, view).isAppearanceLightStatusBars = !sceneDark
        }
    }
    Box(modifier.fillMaxSize().background(colors.canvas).onGloballyPositioned {
        glass.origin = it.positionInWindow(); glass.size = it.size
    }) {
        // A theme's glow at the top of the page (iOS `ForgePageGlow` in `ForgeBackground`), under no photo; nothing
        // under a theme without one. The tab's own colour comes from the shell ([LocalForgeTab]).
        val onPlace = !image && ThemeBackdropKind.active is ThemeBackdropKind.Scene
        if (!image && !onPlace) ForgePageGlow()
        when {
            // A theme that stands on a place draws it over its canvas, as on the iPhone; a photo wins.
            onPlace -> ForgePlaceBackdrop(place)
            image -> BackgroundImageBackdrop(Modifier.matchParentSize())
            plain -> if (ForgeDesign.preview && ForgeColorProfile.current.theme.drawsAtmosphere) EmberAtmosphere()
            fullScene -> Box(Modifier.fillMaxWidth().height(SCENE_BEHIND_CARDS_HEIGHT)) {
                Image(painter, contentDescription = null, contentScale = ContentScale.Crop,
                      alignment = Alignment.TopCenter, modifier = Modifier.matchParentSize(),
                      colorFilter = if (kind == ForgeBackdrop.Night) null else calm)
                Box(Modifier.matchParentSize().background(Brush.verticalGradient(*washStops)))
                if (kind == ForgeBackdrop.Night) {
                    Box(Modifier.fillMaxWidth().height(250.dp).background(Brush.verticalGradient(
                        listOf(Color.Black.copy(alpha = 0.5f), Color.Black.copy(alpha = 0.18f), Color.Transparent))))  // theme-ok: scrim over picture
                }
            }
            kind == ForgeBackdrop.Scene -> Box(Modifier.fillMaxWidth().height(SCENE_HEIGHT)) {
                Image(painter, contentDescription = null, contentScale = ContentScale.Crop,
                      alignment = Alignment.TopCenter, modifier = Modifier.matchParentSize(), colorFilter = calm)
                Box(Modifier.matchParentSize().background(Brush.verticalGradient(*washStops)))
            }
            kind == ForgeBackdrop.Night -> Box(Modifier.fillMaxWidth().height(NIGHT_HEIGHT)) {
                Image(painter, contentDescription = null, contentScale = ContentScale.Crop,
                      alignment = Alignment.TopCenter, modifier = Modifier.matchParentSize())
                // A fixed protection wash keeps the on-dark heading readable over every frame of the artwork.
                Box(Modifier.fillMaxWidth().height(250.dp).background(Brush.verticalGradient(
                    listOf(Color.Black.copy(alpha = 0.5f), Color.Black.copy(alpha = 0.18f), Color.Transparent))))  // theme-ok: scrim over picture
            }
            else -> {
                val sky = LiquidSky.at(hour + Calendar.getInstance().get(Calendar.MINUTE) / 60.0, light = !colors.dark,
                                       keys = colors.sceneSky)
                Box(Modifier.fillMaxWidth().height(SKY_HEIGHT).background(Brush.verticalGradient(
                    0f to sky.top, 0.45f to sky.mid, 0.9f to sky.horizon, 1f to sky.horizon)))
                Box(Modifier.fillMaxWidth().height(SKY_HEIGHT).background(Brush.verticalGradient(
                    0f to Color.Transparent, 0.45f to Color.Transparent, 1f to colors.sceneSettle)))
            }
        }
        // Glass shows the scene behind it wherever the scene is drawn; over a photo or the plain canvas it stays frosted.
        CompositionLocalProvider(LocalSceneGlass provides glass.takeIf { !image && !plain && (kind == ForgeBackdrop.Scene || fullScene) },
                                 LocalSceneInk provides ink) { content() }
    }
}

/**
 * The time-of-day sky of the iOS scaffold (`liquidSkyAt` in `LiquidSky.swift`), interpolated by the hour. The
 * keyframes are the theme's (`ForgeColors.sceneSky`, defaults in [ThemeCatalog.defaultScene]); the colour it settles
 * into at the bottom is `ForgeColors.sceneSettle`.
 */
object LiquidSky {
    data class Sky(val top: Color, val mid: Color, val horizon: Color)

    fun at(hour: Double, light: Boolean, keys: List<ThemeSkyKeyframe> = ThemeCatalog.defaultScene.sky.orEmpty()): Sky {
        if (keys.isEmpty()) return Sky(Color.Transparent, Color.Transparent, Color.Transparent)
        // `light` alone is the parameter; the pair's own sides are `this.light` and `this.dark`.
        fun ForgeColor.side() = Color(if (light) this.light else this.dark)
        var i = 0
        while (i < keys.size - 2 && keys[i + 1].hour <= hour) i++
        val a = keys[i]; val b = keys[minOf(i + 1, keys.size - 1)]
        val t = if (b.hour > a.hour) ((hour - a.hour) / (b.hour - a.hour)).coerceIn(0.0, 1.0).toFloat() else 0f
        return Sky(lerp(a.top.side(), b.top.side(), t), lerp(a.middle.side(), b.middle.side(), t),
                   lerp(a.horizon.side(), b.horizon.side(), t))
    }
}

/**
 * Depth for the Ember look, as iOS's `ForgeEmberAtmosphere`: a soft warm glow at the top edge and a slow fade to a
 * deeper sand toward the bottom. It carries no information and stays quiet behind every card.
 */
@Composable
internal fun BoxScope.EmberAtmosphere() {
    val colors = Forge.colors
    Box(Modifier.matchParentSize().background(Brush.verticalGradient(
        0f to Color.Transparent, 0.5f to Color.Transparent,
        1f to colors.atmosphereFoot.let { it.copy(alpha = it.alpha * 0.38f) })))
    Box(Modifier.matchParentSize().background(Brush.radialGradient(
        listOf(colors.atmosphereGlow.let { it.copy(alpha = it.alpha * 0.34f) }, Color.Transparent),
        center = Offset(540f, 0f), radius = 1100f)))
}
