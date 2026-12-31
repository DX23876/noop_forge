package com.noop.ui.forge

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.currentStateAsState
import com.noop.core.SwiftCore
import com.noop.ui.PowerSaveMonitor
import com.noop.ui.rememberPoseStill
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONObject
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

    /** A scene the app ships, by its id ([ThemeSceneData]). */
    data class Scene(val id: String) : ThemeBackdropKind

    companion object {
        /** The kind [name] stands for; anything the app does not ship is [None]. */
        fun of(name: String?): ThemeBackdropKind = when {
            name == "gradient" -> Gradient
            name != null && name.startsWith("scene:") && name in ThemeDefaults.BACKGROUNDS -> Scene(name.removePrefix("scene:"))
            else -> None
        }

        /** The active theme's background; none in the shipped design. */
        val active: ThemeBackdropKind get() = if (ForgeDesign.preview) of(ForgeColorProfile.current.theme.background) else None
    }
}

/** Where a scene's light comes from. */
enum class ThemeLightSide(override val raw: String) : ThemeRaw { LEFT("left"), TOP("top"), RIGHT("right") }

/**
 * One scene the app ships: the renderer that draws it, its light, and the data of its place. The file
 * (`assets/scenes/<id>.json`) is a byte copy of the one the iPhone reads, so a place looks alike on both phones, and
 * several scenes can share a renderer. `Tools/gen_themes.py` writes the copy and checks it against its renderer.
 */
@Immutable
internal data class ThemeSceneData(
    val id: String, val renderer: String,
    /** The light's colour and side, for a card that stands in it. */
    val light: ForgeColor, val lightSide: ThemeLightSide,
    private val colors: Map<String, ForgeColor>, private val numbers: Map<String, Float>,
) {
    /** A place's colour by name; clear when the file lacks it (the generator refuses such a file). */
    fun color(name: String): ForgeColor = colors[name] ?: ForgeColor(0L, 0L)
    fun number(name: String): Float = numbers[name] ?: 0f
    val names: List<String> get() = (colors.keys + numbers.keys).sorted()

    companion object {
        private val read = java.util.concurrent.ConcurrentHashMap<String, ThemeSceneData>()

        /** The scene [id], read once from the assets; null when it cannot be read. */
        fun load(context: Context, id: String): ThemeSceneData? = read[id] ?: runCatching {
            parse(context.assets.open("scenes/$id.json").bufferedReader().use { it.readText() })
        }.getOrNull()?.also { read[id] = it }

        fun parse(text: String): ThemeSceneData {
            val o = JSONObject(text)
            fun pair(p: JSONObject) = ForgeColor(requireNotNull(ThemeFileCodec.argb(p.getString("light"))),
                                                 requireNotNull(ThemeFileCodec.argb(p.getString("dark"))))
            val light = o.getJSONObject("light")
            val colors = o.getJSONObject("place").getJSONObject("colors")
            val numbers = o.getJSONObject("place").getJSONObject("numbers")
            return ThemeSceneData(
                id = o.getString("id"), renderer = o.getString("renderer"), light = pair(light.getJSONObject("color")),
                lightSide = requireNotNull(themeRaw<ThemeLightSide>(light.getString("side"))),
                colors = colors.keys().asSequence().associateWith { pair(colors.getJSONObject(it)) },
                numbers = numbers.keys().asSequence().associateWith { numbers.getDouble(it).toFloat() },
            )
        }
    }
}

/**
 * How a kind of scene is drawn, for any place: a view that may move (told whether to hold its picture) and a softened
 * still. The iPhone has the same renderers under the same names ([ThemeDefaults.SCENE_RENDERERS]).
 */
internal class ThemeSceneRenderer(
    val name: String,
    /** The values of a place it reads. */
    val needs: List<String>,
    val live: @Composable (scene: ThemeSceneData, paused: Boolean) -> Unit, val still: @Composable (scene: ThemeSceneData) -> Unit,
) {
    companion object {
        val all: List<ThemeSceneRenderer> by lazy { listOf(ThemeGlowScene.renderer, ThemeLandscapeScene.renderer, ThemePhotoScene.renderer) }

        fun named(name: String): ThemeSceneRenderer? = all.firstOrNull { it.name == name }
    }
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
 * [ThemeBackdropKind.None] draws nothing. A page passes [scrolling] where nobody sees the scene move, so it holds still.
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
            val context = LocalContext.current
            val scene = remember(kind.id) { ThemeSceneData.load(context, kind.id) } ?: return
            val renderer = ThemeSceneRenderer.named(scene.renderer) ?: return
            SideEffect { PowerSaveMonitor.ensureStarted(context) }
            // A sheet is its own window: the page behind it stays resumed but loses the focus.
            val uncovered = LocalWindowInfo.current.isWindowFocused
            val state by LocalLifecycleOwner.current.lifecycle.currentStateAsState()
            val drawing = ThemeSceneDrawing.resolve(
                supported = Build.VERSION.SDK_INT >= ThemeSceneDrawing.MIN_API, reduceMotion = rememberPoseStill(),
                lowPower = PowerSaveMonitor.isSaving.value, inFront = uncovered && state.isAtLeast(Lifecycle.State.RESUMED), scrolling = scrolling)
            Box(quiet.fillMaxSize()) {
                if (drawing == ThemeSceneDrawing.STILL) renderer.still(scene) else renderer.live(scene, drawing == ThemeSceneDrawing.PAUSED)
            }
        }
    }
}

/**
 * The unpacked pictures of the places. Every page has a backdrop of its own, and two that stand on the same place share one
 * picture; what no page shows any more goes with the next collection. Off the main thread.
 */
internal object ThemePictures {
    private val held = java.util.concurrent.ConcurrentHashMap<String, java.lang.ref.WeakReference<Bitmap>>()

    /** Null where it cannot be read (Android 8 knows no HEIF). */
    fun read(context: Context, path: String): Bitmap? = held[path]?.get() ?: synchronized(this) {
        held[path]?.get() ?: runCatching { context.assets.open(path).use { BitmapFactory.decodeStream(it) } }.getOrNull()
            ?.also { held[path] = java.lang.ref.WeakReference(it) }
    }
}

/**
 * A baked landscape (iOS `ThemeLandscapeScene`): the place's stills lie in `assets/<id>/`, copied from `Scenery/<id>` when
 * the app is built. Android shows the still for the hour and lets its water run over it (`motion.webp` says where water is,
 * `noise.webp` is the noise its waves are read from); clouds and smoke stand still.
 * Android 8 cannot read the pictures (HEIF from Android 9 on) and keeps the theme's canvas.
 */
internal object ThemeLandscapeScene {
    val renderer = ThemeSceneRenderer(
        name = "landscape", needs = emptyList(),
        live = { scene, paused -> Lake(scene.id, paused) },
        still = { scene -> Lake(scene.id, paused = null) },
    )

    /**
     * The slope of the water of `Scenery/scene.metal`, in Android's shader language. The still already holds the slope of
     * one moment (second 40), so the mirror is only bent by what has changed since then.
     */
    private const val WATER = """
uniform shader still; uniform shader marks; uniform shader noise;
uniform float2 size; uniform float2 whole; uniform float2 marked; uniform float2 grain; uniform float time;
const float K = 0.00191; const float EYE = 0.030; const float H = 450.0;
float3 rough3(float2 uv) { return float3(noise.eval(uv * grain).rgb); }
float2 wave(float2 uv, float a, float f, float fp) {
  float2 x = float2(0.004, 0.0); float2 y = float2(0.0, 0.004); float far = fp * f * 3.0;
  return float2(rough3(uv + x).g - rough3(uv - x).g, rough3(uv + y).b - rough3(uv - y).b) * a / (1.0 + far * far);
}
float2 ripple(float2 q, float d, float t) {
  float w = rough3(q * float2(0.0011, 0.0021) + t * 0.0006).r;
  float a = mix(0.05, 0.55, smoothstep(0.46, 0.70, w)) / (1.0 + d * 0.55);
  float fade = 1.0 / (1.0 + d * 2.2); float fp = d * d * K / EYE * 1000.0;
  return a * (wave(q * float2(0.0070, 0.0100) + float2(t * 0.0040, t * 0.0024), 0.62, 0.0100, fp)
    + wave(q * float2(0.021, 0.031) + float2(-t * 0.009, t * 0.007), 0.42 * fade * 1.6, 0.031, fp)
    + wave(q * float2(0.060, 0.088) + float2(t * 0.017, t * 0.013), 0.26 * fade * 1.4, 0.088, fp)
    + wave(q * float2(0.19, 0.30) + float2(-t * 0.03, t * 0.024), 0.16 * fade, 0.30, fp));
}
float2 bend(float2 s, float gr) { return float2(s.x * 150.0, (s.y * 500.0 - abs(s.y) * 1500.0) * (0.25 + gr * 2.0)); }
float shine(float2 s, float3 rd) { return 0.02 + 0.98 * pow(1.0 - clamp(dot(normalize(float3(-s.x * 3.0, 1.0, -s.y * 3.0)), -rd), 0.0, 1.0), 5.0); }
float water(float2 pt) {
  float y = (pt.y - 250.0) / 330.0;
  return y > 0.995 ? 1.0 : float(marks.eval(float2(pt.x / 440.0, y) * marked).r);
}
half4 look(float2 pt) { return still.eval(clamp(pt * whole.x / 440.0, float2(0.5), whole - 0.5)); }
half4 main(float2 px) {
  // The picture lies as wide as the room or as tall, whichever is more, its top at the top; sums are in the place's points.
  float s = max(size.x / whole.x, size.y / whole.y) * whole.x / 440.0;
  float2 pt = float2((px.x - size.x * 0.5) / s + 220.0, px.y / s); float tall = 440.0 * whole.y / whole.x;
  half4 plain = look(pt);
  if (pt.y < H - 0.5) { return plain; }
  float here = water(pt);
  if (here < 0.004) { return plain; }
  float3 rd = normalize(float3((pt.x - 220.0) * K, (H - max(pt.y, H + 0.35)) * K, 1.0));
  float d = EYE / -rd.y; float gr = clamp(-rd.y, 0.0, 1.0); float2 q = (rd * d).xz * 1000.0;
  float2 now = ripple(q, d, time + 40.0); float2 then = ripple(q, d, 40.0); float2 by = bend(now, gr) - bend(then, gr);
  float2 to = float2(clamp(pt.x + by.x, 1.0, 439.0), clamp(pt.y - by.y, H + 0.5, tall - 1.0));
  half4 bent = half4(look(to).rgb * half(clamp(sqrt(shine(now, rd) / shine(then, rd)), 0.75, 1.35)), 1.0);
  return mix(plain, bent, half(here * water(to)));
}"""

    /** [paused] holds the moving water; null draws the plain still. The still is asked for again every minute. */
    @Composable
    private fun Lake(place: String, paused: Boolean?) {
        val context = LocalContext.current
        val at = LocalThemeSceneAt.current
        val picture by produceState<Bitmap?>(null, place, at) {
            var shown: String? = null
            while (true) {
                withContext(Dispatchers.Default) {
                    runCatching {
                        val name = JSONObject(SwiftCore.call("tarn.still", at?.let { "{\"at\":$it}" } ?: "{}")).getString("name")
                        if (name == shown) null
                        else ThemePictures.read(context, "$place/stills/$name.heic")?.also { shown = name }
                    }.getOrNull()
                }?.let { value = it }
                if (at != null) break
                delay(60_000)
            }
        }
        val still = picture ?: return
        if (paused != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) Moving(place, still, paused)
        else Image(remember(still) { still.asImageBitmap() }, contentDescription = null, modifier = Modifier.fillMaxSize(),
                   contentScale = ContentScale.Crop, alignment = Alignment.TopCenter)
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    @Composable
    private fun Moving(place: String, still: Bitmap, paused: Boolean) {
        val context = LocalContext.current
        val read by produceState<List<Bitmap>?>(null, place) {
            value = null
            value = withContext(Dispatchers.Default) { listOf("motion", "noise").mapNotNull { ThemePictures.read(context, "$place/$it.webp") } }
        }
        val maps = read?.takeIf { it.size == 2 }
        if (maps == null) {
            Image(remember(still) { still.asImageBitmap() }, contentDescription = null, modifier = Modifier.fillMaxSize(),
                  contentScale = ContentScale.Crop, alignment = Alignment.TopCenter)
            return
        }
        val shader = remember(still, maps) {
            fun input(b: Bitmap, tile: Shader.TileMode) = BitmapShader(b, tile, tile).apply { filterMode = BitmapShader.FILTER_MODE_LINEAR }
            RuntimeShader(WATER).apply {
                setInputShader("still", input(still, Shader.TileMode.CLAMP))
                setInputShader("marks", input(maps[0], Shader.TileMode.CLAMP))
                setInputShader("noise", input(maps[1], Shader.TileMode.REPEAT))
                setFloatUniform("whole", still.width.toFloat(), still.height.toFloat())
                setFloatUniform("marked", maps[0].width.toFloat(), maps[0].height.toFloat())
                setFloatUniform("grain", maps[1].width.toFloat(), maps[1].height.toFloat())
            }
        }
        ThemeMovingPicture(shader, paused, Modifier.fillMaxSize())
    }
}

/** About thirty pictures a second. It sleeps in between: asking for every frame would keep a fast display awake at its full rate. */
internal suspend fun nextSceneFrame(draw: (nanos: Long) -> Unit) {
    delay(28)
    withFrameNanos(draw)
}

/** Draws [shader] over its room at most thirty times a second, which is enough for water; its `size` is in points, as on the iPhone. */
@RequiresApi(Build.VERSION_CODES.TIRAMISU)
@Composable
private fun ThemeMovingPicture(shader: RuntimeShader, paused: Boolean, modifier: Modifier) {
    val brush = remember(shader) { ShaderBrush(shader) }
    var nanos by remember { mutableLongStateOf(0L) }
    LaunchedEffect(paused) {
        if (paused) return@LaunchedEffect
        var last = withFrameNanos { it }
        while (true) nextSceneFrame { now -> nanos += minOf(now - last, 100_000_000); last = now }
    }
    Canvas(modifier) {
        shader.setFloatUniform("size", size.width / density, size.height / density)
        shader.setFloatUniform("time", (nanos / 1e9 % 3600).toFloat())
        scale(density, density, Offset.Zero) { drawRect(brush, size = Size(size.width / density, size.height / density)) }
    }
}

/**
 * One view photographed in six lights (iOS `ThemePhotoScene`): the light that is passing underneath, the one that is
 * coming through over it, as the core tells once a minute. The canvas over the top of the sky keeps the page's title
 * readable. Android 8 cannot read the pictures and keeps the theme's canvas.
 */
internal object ThemePhotoScene {
    private class Light(val from: Bitmap, val to: Bitmap, val mix: Float)

    val renderer = ThemeSceneRenderer(
        name = "photo", needs = listOf("scrim"),
        live = { scene, paused -> Picture(scene, paused) },
        still = { scene -> Picture(scene, paused = null) },
    )

    /**
     * The motion of `Scenery/photo.metal` in Android's shader language; change both together. The two lights are read
     * here directly, so [mix] of them is part of it.
     */
    private const val MOTION = """
uniform shader from; uniform shader to; uniform shader marks;
uniform float2 size; uniform float2 whole; uniform float2 marked; uniform float time; uniform float passed;
half4 place(float2 at) {
  float s = max(size.x / whole.x, size.y / whole.y);
  float2 p = clamp(float2((at.x - size.x * 0.5) / s + whole.x * 0.5, at.y / s), float2(0.5), whole - 0.5);
  return mix(from.eval(p), to.eval(p), half(passed));
}
half4 main(float2 px) {
  float2 at = px;
  float s = max(size.x / whole.x, size.y / whole.y);
  float2 uv = float2((at.x - size.x * 0.5) / (whole.x * s) + 0.5, at.y / (whole.y * s));
  float3 m = float3(marks.eval(clamp(uv, float2(0.0), float2(1.0)) * marked).rgb);
  if (m.r + m.b < 0.004) { return place(at); }
  // Leaves and grass: a slow gust that wanders to the right, and a quick flutter in it.
  float gust = 0.5 + 0.5 * sin(at.x * 0.013 + at.y * 0.005 - time * 1.25);
  float sway = m.b * ((0.4 + gust) * (1.6 * sin(time * 1.9 - at.y * 0.021 + at.x * 0.017) + 0.5 * sin(time * 3.9 + at.x * 0.19 - at.y * 0.11)));
  half4 still = place(at - float2(sway, 0.0));
  if (m.r < 0.004) { return still; }
  // Water: two copies take turns drifting with the current, so that neither is ever drawn far; all of it trembles.
  float near = clamp((uv.y - 0.5) * 2.0, 0.0, 1.0);
  float turn = (m.g - 0.5) * 6.2831853;
  float2 way = float2(cos(turn), sin(turn)) * (2.0 + 7.0 * near);
  // Nearer and farther water take their turns at other moments, or all of it would grow soft and sharp together. To the
  // side the moment hardly changes, for that would bend the waves.
  float lag = 0.5 + 0.42 * sin(at.y * 0.037 + at.x * 0.004) + 0.12 * sin(at.y * 0.013 - at.x * 0.009);
  float a = fract(time / 1.8 + lag); float b = fract(time / 1.8 + lag + 0.5);
  float shake = (0.2 + 1.1 * near) * (0.6 * sin(at.y * (1.5 - 1.1 * near) - time * 2.1) + 0.5 * sin(at.y * 0.35 + at.x * 0.02 - time * 1.4));
  half4 one = place(at + float2(shake, 0.0) - way * (a - 0.5) * 1.8);
  half4 two = place(at + float2(shake, 0.0) - way * (b - 0.5) * 1.8);
  return mix(still, mix(two, one, half(smoothstep(0.2, 0.8, 1.0 - abs(2.0 * a - 1.0)))), half(m.r));
}
"""

    /** The two lights of this moment and, once a minute, of the next; null until they are read or where they cannot be. */
    @Composable
    private fun light(place: String): Light? {
        val context = LocalContext.current
        val at = LocalThemeSceneAt.current
        val light by produceState<Light?>(null, place, at) {
            var held = emptyMap<String, Bitmap>()
            while (true) {
                withContext(Dispatchers.Default) {
                    runCatching {
                        val now = JSONObject(SwiftCore.call("tarn.photo", at?.let { "{\"at\":$it}" } ?: "{}"))
                        val names = listOf(now.getString("from"), now.getString("to"))
                        held = names.distinct().associateWith { name ->
                            held[name] ?: requireNotNull(ThemePictures.read(context, "$place/$name.heic"))
                        }
                        Light(held.getValue(names[0]), held.getValue(names[1]), now.getDouble("mix").toFloat())
                    }.getOrNull()
                }?.let { value = it }
                if (at != null) break
                delay(60_000)
            }
        }
        return light
    }

    /** [paused] holds the moving picture; null draws the plain one, for a phone that keeps the place still. */
    @Composable
    private fun Picture(scene: ThemeSceneData, paused: Boolean?) {
        val light = light(scene.id) ?: return
        val canvas = Forge.colors.canvas
        val quiet = LocalThemeQuietWater.current
        val scrim = Modifier.fillMaxSize().drawWithContent {
            drawContent()
            // A page with its figures all the way down gets the canvas all the way down, for they would stand on lit walls and water.
            val veil = scene.number("scrim")
            // Today keeps the middle clear and runs out dark below, where its first card stands.
            val steps = if (quiet) listOf(0f to veil, 0.44f to maxOf(veil, 0.6f), 0.62f to 0.68f)
                        else listOf(0f to veil, 0.44f to veil * 0.85f, 0.56f to 0f, 0.68f to 0.66f, 1f to 0.8f)
            drawRect(Brush.verticalGradient(*steps.map { (at, alpha) -> at to canvas.copy(alpha = alpha) }.toTypedArray()))
        }
        if (paused != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Moving(scene.id, light, paused, scrim)
            return
        }
        Still(light, scrim)
    }

    @Composable
    private fun Still(light: Light, modifier: Modifier) = Box(modifier) {
        Layer(light.from, 1f)
        if (light.mix > 0f) Layer(light.to, light.mix)
    }

    @Composable
    private fun Layer(picture: Bitmap, share: Float) {
        Image(remember(picture) { picture.asImageBitmap() }, contentDescription = null, modifier = Modifier.fillMaxSize(),
              contentScale = ContentScale.Crop, alignment = Alignment.TopCenter, alpha = share)
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    @Composable
    private fun Moving(place: String, light: Light, paused: Boolean, modifier: Modifier) {
        val context = LocalContext.current
        val read by produceState<Bitmap?>(null, place) {
            value = null
            value = withContext(Dispatchers.Default) { ThemePictures.read(context, "$place/motion.png") }
        }
        val marks = read
        if (marks == null) {
            Still(light, modifier)
            return
        }
        val shader = remember(light, marks) {
            fun input(b: Bitmap) = BitmapShader(b, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { filterMode = BitmapShader.FILTER_MODE_LINEAR }
            RuntimeShader(MOTION).apply {
                setInputShader("from", input(light.from))
                setInputShader("to", input(light.to))
                setInputShader("marks", input(marks))
                setFloatUniform("whole", light.from.width.toFloat(), light.from.height.toFloat())
                setFloatUniform("marked", marks.width.toFloat(), marks.height.toFloat())
                setFloatUniform("passed", light.mix)
            }
        }
        ThemeMovingPicture(shader, paused, modifier)
    }
}

/** The renderer that proves the slot: two tones and one light that breathes slowly. Not a design. */
internal object ThemeGlowScene {
    val renderer = ThemeSceneRenderer(
        name = "glow",
        needs = listOf("sky", "ground", "lightX", "lightY", "reach", "reachBreath", "strength", "strengthBreath", "breathSeconds", "stillBlur"),
        live = { scene, paused -> Live(scene, paused) },
        still = { scene -> Picture(scene, Modifier.blur(scene.number("stillBlur").dp)) { 0.5f } },
    )

    /** One slow breath in [breath] seconds. */
    fun glow(seconds: Double, breath: Float): Float = (0.5 + 0.5 * sin(seconds * 2 * PI / max(breath, 1f))).toFloat()

    @Composable
    private fun Live(scene: ThemeSceneData, paused: Boolean) {
        var nanos by remember { mutableLongStateOf(0L) }
        LaunchedEffect(paused) {
            if (paused) return@LaunchedEffect
            var last = withFrameNanos { it }
            while (true) nextSceneFrame { now -> nanos += now - last; last = now }
        }
        Picture(scene, Modifier) { glow(nanos / 1e9, scene.number("breathSeconds")) }
    }

    /** [glow] is read while drawing only, so a moving light redraws without composing again. */
    @Composable
    private fun Picture(scene: ThemeSceneData, modifier: Modifier, glow: () -> Float) {
        val dark = Forge.colors.dark
        fun tone(c: ForgeColor) = Color(if (dark) c.dark else c.light)   // theme-ok: the scene's own colours
        val top = tone(scene.color("sky"))
        val foot = tone(scene.color("ground"))
        val lit = tone(scene.light)
        Canvas(modifier.fillMaxSize().background(Brush.verticalGradient(listOf(top, foot)))) {
            val g = glow()
            val strength = scene.number("strength") + scene.number("strengthBreath") * g
            drawRect(Brush.radialGradient(listOf(lit.copy(alpha = strength.coerceIn(0f, 1f)), lit.copy(alpha = 0f)),
                                          center = Offset(size.width * scene.number("lightX"), size.height * scene.number("lightY")),
                                          radius = max(size.width, 1f) * (scene.number("reach") + scene.number("reachBreath") * g)))
        }
    }
}
