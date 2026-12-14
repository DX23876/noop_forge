package com.noop.ui.forge

import com.noop.R
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.ui.res.stringResource
import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.Canvas
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.noop.ui.CardAppearance

/** Whether card washes are drawn at all (off since the calm-chrome round, iOS `ForgeCardModifier.drawsWash`). */
private const val DRAWS_CARD_WASH = false

/**
 * A card as the iOS screens draw it (`NoopCardChrome` with iOS's quiet edges and quiet rims): an opaque raised
 * surface with no rim, resting on a soft shadow in the light appearance and on its fill alone in the dark. A
 * [glass] card (Today's hero, the tab bar) shows the scene behind it instead, blurred under the translucent [fill]
 * on Android 12 and later and nearly opaque earlier or with no scene behind it, and keeps a hairline rim, as a
 * transparent card does on iOS.
 */
@Composable
fun ForgeCard(modifier: Modifier = Modifier, radius: Dp = ForgeMetrics.cardRadius,
              fill: Color? = null, glass: Boolean = false,
              contentPadding: Dp = ForgeMetrics.cardPadding,
              wash: Color? = null,
              content: @Composable ColumnScope.() -> Unit) {
    val colors = Forge.colors
    val shape = RoundedCornerShape(radius)
    val scene = if (glass) LocalSceneGlass.current else null
    val blur = scene != null && blurSupported
    val position = remember { mutableStateOf(Offset.Zero) }
    // "Card transparency" (`StrandCard`): the whole surface fades by the wearer's opacity, fill, rim and shadow
    // alike, while the content stays solid. A see-through card gets the hairline rim back (`NoopCardChrome`).
    // The new design (preview) draws its cards as iOS's `ForgeCardModifier`: its own glass until a transparency is
    // chosen, no rim at any transparency, and the shadow fading with the fill.
    val newDesign = ForgeDesign.preview
    val opacity = if (glass) 1f else forgeCardOpacity()
    val transparent = opacity < 1f && !newDesign
    val surface = when {
        !glass -> (fill ?: colors.surface).let { it.copy(alpha = it.alpha * opacity) }
        blur -> fill ?: colors.heroFill
        else -> (fill ?: colors.heroFill).let { it.copy(alpha = maxOf(it.alpha, 0.92f)) }
    }
    // iOS: opacity 0.06, radius 8, y 5 under an opaque card in the light appearance (`NoopCardChrome`).
    val lifted = !glass && !colors.dark && opacity > 0f
    // The new design rests on iOS's warm shadow tint (`NoopVisualStyle.shadowTint`) at 0.12 instead of neutral black.
    val shadow = (if (newDesign) Color(0xFF5C3D1F).copy(alpha = 0.16f) else CARD_SHADOW).let { it.copy(alpha = it.alpha * opacity) }
    val rim = when {
        glass -> colors.heroBorder
        transparent -> colors.divider.copy(alpha = colors.divider.alpha * opacity)
        else -> null
    }
    Box(modifier
            .then(when {
                // The new design draws iOS's two soft warm shadows OUTSIDE the card only: a framework shadow shows
                // through the translucent glass as a second, square-looking card inside it.
                lifted && newDesign -> Modifier.drawBehind {
                    val rr = androidx.compose.ui.geometry.RoundRect(0f, 0f, size.width, size.height,
                        androidx.compose.ui.geometry.CornerRadius(radius.toPx()))
                    val outline = androidx.compose.ui.graphics.Path().apply { addRoundRect(rr) }
                    clipPath(outline, androidx.compose.ui.graphics.ClipOp.Difference) {
                        drawIntoCanvas { canvas ->
                            val paint = android.graphics.Paint().apply { isAntiAlias = true }
                            fun layer(blur: Float, dy: Float, alpha: Float) {
                                paint.setShadowLayer(blur.dp.toPx(), 0f, dy.dp.toPx(),
                                    Color(0xFF5C3D1F).copy(alpha = alpha * opacity).toArgb())
                                paint.color = android.graphics.Color.BLACK
                                canvas.nativeCanvas.drawRoundRect(0f, 0f, size.width, size.height, radius.toPx(), radius.toPx(), paint)
                            }
                            layer(3f, 1f, 0.10f); layer(18f, 8f, 0.12f)
                        }
                    }
                }
                lifted -> Modifier.shadow(6.dp, shape, ambientColor = shadow, spotColor = shadow)
                else -> Modifier
            })
            .clip(shape).onGloballyPositioned { position.value = it.positionInWindow() }) {
        if (blur && scene != null) {
            Box(Modifier.matchParentSize().graphicsLayer {
                renderEffect = BlurEffect(60f, 60f, TileMode.Clamp)
                clip = true
            }.drawBehind { with(scene) { drawScene(position.value) } })
        }
        // The surface and rim fill the whole card, not just its content: a card stretched to its row (Today's tiles)
        // otherwise ended where its content did, its lower corners cut square under the full-size shadow and clip.
        Box(Modifier.matchParentSize().background(surface)
                .then(if (rim != null) Modifier.border(BorderStroke(ForgeMetrics.hairline, rim), shape) else Modifier))
        // iOS's Forge card catches light from above: a 1 px white rim fading out by a third of the height (light only).
        if (newDesign && !colors.dark && !glass) {
            Box(Modifier.matchParentSize().drawBehind {
                val w = 1.dp.toPx()
                drawRoundRect(
                    androidx.compose.ui.graphics.Brush.verticalGradient(
                        listOf(Color.White.copy(alpha = 0.9f * opacity), Color.White.copy(alpha = 0f)),
                        startY = 0f, endY = size.height * 0.35f),
                    topLeft = Offset(w / 2, w / 2), size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(radius.toPx()),
                    style = androidx.compose.ui.graphics.drawscope.Stroke(w))
            })
        }
        // A wash of `wash` from the top edge over the surface, in the card's own shape (iOS `ForgeCardModifier.wash`). Not
        // drawn since the calm-chrome round (owner 2026-12-14), as iOS's `drawsWash`; callers keep passing it.
        if (wash != null && DRAWS_CARD_WASH) {
            Box(Modifier.matchParentSize().background(androidx.compose.ui.graphics.Brush.verticalGradient(
                0f to wash.copy(alpha = 0.22f), 0.6f to wash.copy(alpha = 0f))))
        }
        Column(
            Modifier.fillMaxWidth().padding(contentPadding),
            content = content,
        )
    }
}

private val CARD_SHADOW = Color.Black.copy(alpha = 0.06f)

/**
 * How solid a card's surface is, on every page, Today included (one slider since 2026-12-12): the new design's glass
 * until a Card transparency is chosen, else the chosen one. The one reading [ForgeCard] and [forgeCardSurface] share, as iOS's
 * `ForgeCardModifier` and `ForgeCardSurface` share theirs.
 */
@Composable
internal fun forgeCardOpacity(): Float {
    return when {
        ForgeDesign.preview && !CardAppearance.chosen -> NEW_DESIGN_GLASS
        else -> CardAppearance.opacity
    }
}

/**
 * A card's plain surface for content laid out by hand (routines, area tiles, a favourite), iOS's `ForgeCardSurface`:
 * [tone] (the card's own by default) at the same transparency as [ForgeCard], so a clear setting leaves no solid box.
 */
@Composable
internal fun forgeCardSurface(tone: Color = Forge.colors.surface): Color = tone.copy(alpha = tone.alpha * forgeCardOpacity())

/** The new design's card fill when no Card transparency was chosen (iOS `ForgeCardModifier.defaultGlassPercent`). */
private const val NEW_DESIGN_GLASS = 0.78f

/** The Charge band a score falls in (`ChargeBand.of`): below 25, 50, 70 and 88. */
enum class ChargeBand { Depleted, Low, Moderate, Primed, Peak;
    companion object {
        fun of(score: Double): ChargeBand = when {
            score < 25 -> Depleted
            score < 50 -> Low
            score < 70 -> Moderate
            score < 88 -> Primed
            else -> Peak
        }
    }
}

/** The ring colour of a Charge score: its band's stop on the recovery ramp (`chargeRingColor`). */
fun ForgeColors.chargeRing(score: Double): Color = recoveryStops[ChargeBand.of(score).ordinal].second

/** The least height of a key metric tile (iOS `ForgeMetricTile.minHeight`). */
internal val METRIC_TILE_MIN_HEIGHT = 132.dp

/** A key metric tile: icon plate, small caps label, the value with its unit. */
@Composable
fun MetricTile(icon: ImageVector, tint: Color, label: String, value: String?, unit: String?, noData: String,
               modifier: Modifier = Modifier, delta: String? = null, below: (@Composable () -> Unit)? = null) {
    val colors = Forge.colors
    val newDesignTile = ForgeDesign.preview
    ForgeCard(modifier, contentPadding = 14.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            // iOS's `TodayMetricTile`: a round plate at 13 % of the tint.
            Box(Modifier.size(30.dp).background(tint.copy(alpha = 0.13f), CircleShape),
                contentAlignment = Alignment.Center) {
                Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(16.dp))
            }
            Spacer(Modifier.width(ForgeMetrics.space2 + ForgeMetrics.space1))
            // Two lines before it gives way: a longer name ("Effort this week", German "Blutsauerstoff") reads whole
            // instead of ending in an ellipsis in a half-width tile.
            // The new design names the tile in sentence case in the text colour, as iOS's `ForgeMetricTile`; the
            // shipped design keeps its small caps.
            // A long single word ("Ruheherzfrequenz") breaks at a syllable with a hyphen, never mid-letter.
            if (newDesignTile) Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold,
                                    hyphens = androidx.compose.ui.text.style.Hyphens.Auto,
                                    lineBreak = androidx.compose.ui.text.style.LineBreak.Paragraph), color = colors.text,
                                    maxLines = 2, overflow = TextOverflow.Ellipsis)
            else Text(label.uppercase(), style = Forge.type.overline.copy(hyphens = androidx.compose.ui.text.style.Hyphens.Auto,
                      lineBreak = androidx.compose.ui.text.style.LineBreak.Paragraph), color = colors.textSecondary, maxLines = 2,
                      overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.padding(top = ForgeMetrics.space2 + ForgeMetrics.space1))
        if (value == null) {
            // Held at the height of a value line, so a tile without data stays as tall as its neighbour.
            Box(contentAlignment = Alignment.BottomStart) {
                Text(noData, style = Forge.type.title1, color = Color.Transparent, maxLines = 1, softWrap = false,
                     modifier = Modifier.width(1.dp).clearAndSetSemantics {})
                // Two lines, so a longer quiet line ("Not synced yet") wraps in a narrow tile instead of being cut.
                Text(noData, style = Forge.type.subhead, color = colors.textTertiary, maxLines = 2,
                     overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(bottom = 4.dp))
            }
        } else {
            Row(verticalAlignment = Alignment.Bottom) {
                // The value and unit give way first, shrinking together until they fit (a narrow phone, a large
                // font); the change chip always shows whole.
                val title = Forge.type.title1
                val small = Forge.type.subhead
                var scale by remember(value, unit) { mutableFloatStateOf(1f) }
                Text(
                    buildAnnotatedString {
                        withStyle(title.toSpanStyle().copy(fontSize = title.fontSize * scale, color = colors.text)) {
                            append(value)
                        }
                        if (unit != null) {
                            withStyle(small.toSpanStyle().copy(fontSize = small.fontSize * scale,
                                                               color = colors.textSecondary)) { append("\u2009" + unit) }
                        }
                    },
                    style = title, maxLines = 1, softWrap = false, modifier = Modifier.weight(1f),
                    onTextLayout = { if (it.hasVisualOverflow && scale > MIN_TILE_SCALE) scale *= 0.92f },
                )
                if (delta != null && !newDesignTile) {
                    Text(delta, style = Forge.type.captionNumber, color = colors.textSecondary, maxLines = 1,
                         softWrap = false,
                         modifier = Modifier.padding(bottom = 4.dp)
                             .background(colors.inset.copy(alpha = 0.6f), RoundedCornerShape(8.dp))
                             .padding(horizontal = 5.dp, vertical = 2.dp))
                }
            }
        }
        // In the new design the change sits under the figure on its own line, as iOS draws it, so the figure keeps
        // the tile's width in three columns.
        if (delta != null && newDesignTile && value != null) {
            Spacer(Modifier.padding(top = ForgeMetrics.space1))
            Text(delta, style = Forge.type.captionNumber, color = colors.textSecondary, maxLines = 1, softWrap = false,
                 modifier = Modifier.background(colors.inset.copy(alpha = 0.6f), RoundedCornerShape(8.dp))
                     .padding(horizontal = 6.dp, vertical = 2.dp))
        }
        if (below != null) {
            Spacer(Modifier.padding(top = ForgeMetrics.space2))
            below()
        }
    }
}

/** The smallest a tile value shrinks to before it is cut. */
private const val MIN_TILE_SCALE = 0.6f

/** Small caps section header, as the iOS screens title their sections. */
@Composable
fun SectionHeader(text: String, modifier: Modifier = Modifier) {
    // The new design heads its sections as iOS's ForgeSectionTitle (`ForgeFont.section`, 20 pt bold), in sentence case.
    if (ForgeDesign.preview) Text(text, style = Forge.type.title2, color = Forge.colors.text,
                                  modifier = modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space1))
    else Text(text.uppercase(), style = Forge.type.overline, color = Forge.colors.textSecondary,
              modifier = modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space1))
}

/**
 * Forge pages shown over the tabs (Settings, pairing), drawn in the app's own edge-to-edge window by
 * [ForgeOverlayHost] rather than in a dialog window, which kept the screen behind showing under the navigation
 * bar and drew its own status bar.
 */
@Stable
class ForgeOverlay {
    /** One open page. Pages stack: a page opened from another lies over it, and closing it shows the one below. */
    private class Entry(val page: @Composable () -> Unit, val dismiss: () -> Unit)

    // A single slot let the page opened second (ECG from Heart and vitals) replace the first, and its closing
    // emptied the slot, so Back from ECG landed on the Health tab instead of the area it came from (2026-12-02).
    private val entries = androidx.compose.runtime.mutableStateListOf<Entry>()
    internal val page: (@Composable () -> Unit)? get() = entries.lastOrNull()?.page
    internal fun dismiss() { entries.lastOrNull()?.dismiss?.invoke() }
    internal fun open(page: @Composable () -> Unit, dismiss: () -> Unit): Any = Entry(page, dismiss).also { entries.add(it) }
    internal fun close(token: Any) { entries.remove(token) }
}

val LocalForgeOverlay = staticCompositionLocalOf { ForgeOverlay() }

/**
 * True while a page lies fully over this content (an overlay page, the new design's More page): what animates
 * every frame, as the score rings do, pauses there instead of drawing for nobody.
 */
val LocalForgeCovered = androidx.compose.runtime.compositionLocalOf { false }

/** Draws [content] and, over it, the page a [ForgeOverlayPage] has open; Back closes that page. */
@Composable
fun ForgeOverlayHost(content: @Composable () -> Unit) {
    val overlay = remember { ForgeOverlay() }
    CompositionLocalProvider(LocalForgeOverlay provides overlay) {
        Box(Modifier.fillMaxSize()) {
            // The first page slides in over the tab and the last one slides out to it, as the pages inside a
            // stack already do; the closing page keeps drawing until its exit has run.
            val current = overlay.page
            var shown by remember { mutableStateOf<(@Composable () -> Unit)?>(null) }
            val progress = remember { Animatable(0f) }
            // A page fully in covers the tabs; while it slides in or out they still show. Derived, so the content
            // sees one change at the end of the slide, not one per frame.
            val pageIn by remember { androidx.compose.runtime.derivedStateOf { overlay.page != null && progress.value >= 1f } }
            val coveredBelow = LocalForgeCovered.current
            CompositionLocalProvider(LocalForgeCovered provides (coveredBelow || pageIn)) { content() }
            LaunchedEffect(current) {
                if (current != null) {
                    shown = current
                    progress.animateTo(1f, tween(280))
                } else {
                    progress.animateTo(0f, tween(220))
                    shown = null
                }
            }
            if (current != null) BackHandler { overlay.dismiss() }
            (current ?: shown)?.let { page ->
                Box(Modifier.fillMaxSize().graphicsLayer {
                    translationX = (1f - progress.value) * size.width
                    alpha = progress.value
                }) { page() }
            }
        }
    }
}

/** Opens [content] full screen over the tabs while this is in the composition; [onDismiss] runs on Back. */
@Composable
fun ForgeOverlayPage(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    val overlay = LocalForgeOverlay.current
    val page by rememberUpdatedState(content)
    val dismiss by rememberUpdatedState(onDismiss)
    DisposableEffect(overlay) {
        val token = overlay.open(page = { page() }, dismiss = { dismiss() })
        onDispose { overlay.close(token) }
    }
}

/** The tone of a [ForgeBadgePill], as iOS's `ForgeBadge.Tone`. */
internal enum class ForgeBadgeTone { Good, Attention, Neutral }

/** iOS `ForgeBadge`: a short judgement on a tinted capsule, green for good, orange to look at, grey otherwise. */
@Composable
internal fun ForgeBadgePill(text: String, tone: ForgeBadgeTone) {
    val colors = Forge.colors
    val (ink, wash) = when (tone) {
        ForgeBadgeTone.Good -> colors.charge to colors.charge.copy(alpha = 0.14f)
        ForgeBadgeTone.Attention -> colors.effort to colors.effort.copy(alpha = 0.14f)
        ForgeBadgeTone.Neutral -> colors.textSecondary to colors.inset
    }
    Text(text, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = ink, maxLines = 1,
         modifier = Modifier.background(wash, CircleShape).padding(horizontal = 10.dp, vertical = 3.dp))
}

/**
 * iOS `ForgeMetricTile`: the label, the figure with its unit, the week as a filled line with its weekday initials
 * under it, then a judgement badge. No line under a missing figure.
 */
@Composable
internal fun ForgeTrendTile(label: String, value: String?, unit: String, trend: List<Double>?, tint: Color,
                            modifier: Modifier = Modifier, badge: Pair<String, ForgeBadgeTone>? = null,
                            axisLabels: List<String>? = null, onClick: (() -> Unit)? = null) {
    val colors = Forge.colors
    ForgeCard(modifier.let { if (onClick != null) it.clickable(role = Role.Button, onClick = onClick) else it },
              contentPadding = 16.dp) {
        Column(Modifier.heightIn(min = 100.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(label, style = Forge.type.footnote.copy(fontWeight = FontWeight.Medium), color = colors.textSecondary,
                 maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(buildAnnotatedString {
                append(value ?: "–")
                if (value != null) withStyle(Forge.type.footnote.toSpanStyle().copy(color = colors.textSecondary)) {
                    append(" " + unit)
                }
            }, style = Forge.type.title1, color = colors.text, maxLines = 1)
            val line = trend?.takeIf { value != null && it.size > 1 }
            if (line != null) TrendArea(line, tint) else Spacer(Modifier.height(30.dp))
            if (line != null && axisLabels != null) Row(Modifier.fillMaxWidth().clearAndSetSemantics { }) {
                axisLabels.forEach { l ->
                    Text(l, style = Forge.type.caption, color = colors.textTertiary, textAlign = TextAlign.Center,
                         modifier = Modifier.weight(1f))
                }
            }
            badge?.let { (text, tone) -> ForgeBadgePill(text, tone) }
        }
    }
}

/** The filled trend line of [ForgeTrendTile]: the line in [tint] over a soft wash of it, the last point marked. */
@Composable
private fun TrendArea(values: List<Double>, tint: Color) {
    Canvas(Modifier.fillMaxWidth().height(30.dp).clearAndSetSemantics { }) {
        val lo = values.min(); val hi = values.max()
        val span = (hi - lo).takeIf { it > 0 } ?: 1.0
        val pad = 3.dp.toPx()
        val w = size.width - 2 * pad; val h = size.height - 2 * pad
        val step = w / (values.size - 1)
        fun at(i: Int, v: Double) = Offset(pad + i * step, pad + h - ((v - lo) / span).toFloat() * h)
        val line = Path()
        values.forEachIndexed { i, v -> val p = at(i, v); if (i == 0) line.moveTo(p.x, p.y) else line.lineTo(p.x, p.y) }
        val area = Path().apply {
            addPath(line); lineTo(at(values.lastIndex, values.last()).x, size.height); lineTo(pad, size.height); close()
        }
        drawPath(area, Brush.verticalGradient(listOf(tint.copy(alpha = 0.28f), tint.copy(alpha = 0f))))
        drawPath(line, Brush.horizontalGradient(listOf(tint.copy(alpha = 0.55f), tint)),
                 style = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** iOS `ForgeDirection`: which way a figure moves its score, an arrow with "raises", "lowers" or "neutral". */
@Composable
internal fun ForgeDirection(delta: Int) {
    val colors = Forge.colors
    val (icon, word, tint) = when {
        delta > 0 -> Triple(androidx.compose.material.icons.Icons.Rounded.ArrowUpward, R.string.forge_dir_raises, colors.charge)
        delta < 0 -> Triple(androidx.compose.material.icons.Icons.Rounded.ArrowDownward, R.string.forge_dir_lowers, colors.effort)
        else -> Triple(androidx.compose.material.icons.Icons.Rounded.Remove, R.string.forge_dir_neutral, colors.textSecondary)
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        androidx.compose.material3.Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(12.dp))
        Text(stringResource(word), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = tint, maxLines = 1)
    }
}
