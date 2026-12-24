package com.noop.ui.forge

import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import com.noop.ui.rememberPoseStill

/**
 * Fork (DX23876), Android parity 2026-11-12: how the Charge, Effort and Rest score rings are drawn (iOS
 * `ScoreRingStyle`), same key and values as iOS. Every one of them is an [OrganicRing], which reads this, so the one
 * setting (Settings, Style, Rings) holds everywhere.
 *
 * A theme can bring a kind ([ThemeRingStyle.style]). The wearer's setting is "from the theme" ([FOLLOWS_THEME], the
 * default) or one fixed kind; choosing a theme that brings its own puts the setting back to "from the theme"
 * ([adopt]), so a freshly chosen theme shows the rings it was drawn with.
 */
enum class ScoreRingStyle(val raw: String) {
    /** The living rings: they breathe, glow and lean with the phone. */
    Organic("organic"),
    /** Still arcs with a soft shading, like Apple's. */
    Classic("classic"),
    /** Flat rings on a grey track in fixed colours. */
    Colored("colored"),
    /** A crisp arc with a soft light around it, the number in the ring's colour. */
    Neon("neon"),
    /** Small blocks around the circle that light up with the score. */
    Segments("segments"),
    /** A hairline circle, a fine arc and a point at the score. */
    Dial("dial"),
    /** An open arc of three quarters, like a speedometer. */
    Gauge("gauge"),
    /** A disc that fills from below. */
    Level("level"),
    /** No ring: the score's symbol over a large number. */
    Figure("figure");

    /** Only the living rings move (iOS `ScoreRingStyle.isStill`). */
    val still: Boolean get() = this != Organic

    /** The kinds [StyledScoreRing] draws (iOS `ScoreRingStyle.isStyled`). */
    val isStyled: Boolean get() = this != Organic && this != Classic && this != Colored

    /** Whether the theme's ring thickness shows on this kind (iOS `ScoreRingStyle.hasThickness`). */
    val hasThickness: Boolean get() = this != Organic && this != Level && this != Figure

    companion object {
        const val KEY = "noop.scoreRingStyle"

        /** The setting's value while the rings follow the theme; a missing or unknown value reads the same. */
        const val FOLLOWS_THEME = "theme"

        /** The kind a stored or a theme file's value names; null for none, "theme" or an unknown one. */
        fun ofRaw(raw: String?): ScoreRingStyle? = entries.firstOrNull { it.raw == raw }

        /** The kind to draw: the wearer's own [choice], else the theme's, else the living rings. */
        fun resolve(choice: ScoreRingStyle?, themes: ScoreRingStyle?): ScoreRingStyle = choice ?: themes ?: Organic

        /** The kind the wearer fixed; null while the rings follow the theme. */
        var choice by mutableStateOf<ScoreRingStyle?>(null)
            private set

        /** The kind drawn now. It reads the chosen theme, so a theme change redraws the rings. */
        val current: ScoreRingStyle
            get() = resolve(choice, if (ForgeDesign.preview) ForgeColorProfile.current.theme.ring.style else null)

        fun load(context: android.content.Context) {
            choice = ofRaw(context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE)
                .getString(KEY, null))
        }

        /** Fixes the rings to [style], or lets them follow the theme (null). */
        fun set(context: android.content.Context, style: ScoreRingStyle?) {
            context.getSharedPreferences(com.noop.ui.NoopPrefs.NAME, android.content.Context.MODE_PRIVATE).edit()
                .putString(KEY, style?.raw ?: FOLLOWS_THEME).apply()
            choice = style
        }

        /** Puts the setting back to "from the theme" when [theme] brings its own rings; called where the wearer chooses one. */
        fun adopt(context: android.content.Context, theme: Theme) {
            if (theme.ring.style != null) set(context, null)
        }
    }
}

/**
 * The rings of a theme other than the chosen one, for a subtree that pictures it (the theme editor's preview and its
 * ring tiles): their kind, ends and thickness win over the wearer's setting and the chosen theme. Null everywhere else.
 */
internal val LocalPicturedRings = staticCompositionLocalOf<ThemeRingStyle?> { null }

/** The ring kind a score ring draws here: the pictured theme's (else the wearer's own), or [ScoreRingStyle.current]. */
@Composable
internal fun drawnScoreRingStyle(): ScoreRingStyle {
    val pictured = LocalPicturedRings.current ?: return ScoreRingStyle.current
    return ScoreRingStyle.resolve(pictured.style ?: ScoreRingStyle.choice, null)
}

/** The ends, track and thickness a score ring draws with here: the pictured theme's, or [ThemeRingStyle.active]. */
@Composable
internal fun drawnThemeRings(): ThemeRingStyle = LocalPicturedRings.current ?: ThemeRingStyle.active

/**
 * The classic score ring, as iOS's `ScoreRing.classic` over `GlowRing`: a faint track in the ring's own colour, the arc
 * from 12 o'clock deepening towards its tip, a soft shadow under the tip, the score in the middle. It runs no frame
 * clock. The arc sits where the organic contour does, a little inside the ring's square.
 */
@Composable
internal fun ClassicScoreRing(score: Double?, tint: Color, diameter: Dp, modifier: Modifier = Modifier,
                              format: (Double) -> String = WHOLE_NUMBER, loading: Boolean = false) {
    val colors = Forge.colors
    val still = rememberPoseStill()
    val ring = diameter * 0.76f
    // The theme's ring style (iOS `ThemeRingStyle.active`); the standard one draws exactly as before.
    val ringStyle = drawnThemeRings()
    val line = ringStyle.lineWidth(ring * 0.09f)
    var appeared by remember { mutableStateOf(still) }
    LaunchedEffect(Unit) { appeared = true }
    val target = if (score == null) 0f else (score / 100.0).toFloat().coerceIn(0f, 1f)
    val filled by animateFloatAsState(if (appeared) target else 0f,
        if (still) snap() else spring(dampingRatio = 0.86f, stiffness = 120f))
    val shown by animateFloatAsState(if (appeared) (score ?: 0.0).toFloat() else 0f,
        if (still) snap() else tween(850, easing = FastOutSlowInEasing))
    val trackAlpha = if (colors.dark) 0.2f else 0.16f
    val shadowAlpha = if (colors.dark) 0.45f else 0.22f
    Box(modifier.size(diameter), contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(ring)) {
            val stroke = line.toPx()
            val d = size.minDimension - stroke
            val topLeft = Offset((size.width - d) / 2, (size.height - d) / 2)
            val arcSize = Size(d, d)
            drawArc(ringStyle.track(tint.copy(alpha = trackAlpha)), 0f, 360f, false, topLeft, arcSize, style = Stroke(stroke))
            if (filled > 0f) {
                val sweep = maxOf(filled, 0.0001f) * 360f
                rotate(-90f) {
                    drawArc(Brush.sweepGradient(0f to tint.copy(alpha = 0.62f), filled.coerceAtLeast(0.01f) to tint,
                                                center = center), 0f, sweep, false, topLeft, arcSize,
                            style = Stroke(stroke, cap = ringStyle.cap(StrokeCap.Round)))
                }
                // Square ends need no disc of their own at the tip.
                if (ringStyle.cap(StrokeCap.Round) != StrokeCap.Round) return@Canvas
                // The tip: a disc in the ring's colour with a soft shadow, so a full ring still shows where it ends.
                val angle = Math.toRadians((sweep - 90f).toDouble())
                val r = d / 2
                val tip = Offset(center.x + (r * kotlin.math.cos(angle)).toFloat(), center.y + (r * kotlin.math.sin(angle)).toFloat())
                drawCircle(Color.Black.copy(alpha = shadowAlpha * 0.5f), radius = stroke / 2 + stroke * 0.22f, center = tip)  // theme-ok: drop shadow
                drawCircle(tint, radius = stroke / 2, center = tip)
            }
        }
        val fontSize = with(LocalDensity.current) { (ring * 0.36f).toSp() }
        Text(if (score == null) (if (loading) "" else "–") else format(shown.toDouble()), style = Forge.type.heroNumber.copy(fontSize = fontSize * forgeFigureScale),
             color = colors.text, textAlign = TextAlign.Center, maxLines = 1, modifier = Modifier.padding(horizontal = line))
    }
}
